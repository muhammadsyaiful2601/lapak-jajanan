import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'

/**
 * POST /functions/v1/github-release-hook
 *
 * Webhook GitHub untuk event `release` (action `published`). Setiap rilis APK
 * yang dipublikasikan otomatis dicatat ke tabel `app_versions` sehingga
 * pengecek pembaruan di aplikasi Flutter langsung melihat versi terbaru.
 *
 * Keamanan:
 *   - Signature `x-hub-signature-256` diverifikasi dengan HMAC SHA-256 memakai
 *     secret `GITHUB_WEBHOOK_SECRET`.
 *   - Hanya event `release` yang diproses.
 *   - Penulisan memakai service role key (hanya tersedia di server).
 *
 * `version_code` diambil dari penanda di body rilis:
 *   <!-- version_code: 2 -->
 * Workflow `release-mobile.yml` menambahkan penanda tersebut. Bila tidak ada,
 * nilai dihitung dari tag semver (v1.0.1 -> 10001).
 */

const SIGNATURE_HEADER = 'x-hub-signature-256'
const EVENT_HEADER = 'x-github-event'
const VERSION_CODE_MARKER = /<!--\s*version_code:\s*(\d+)\s*-->/i
const FORCE_UPDATE_MARKER = /<!--\s*force_update:\s*(true|false)\s*-->/i
const HTML_COMMENT = /<!--[\s\S]*?-->/g

interface GithubAsset {
  name?: string
  browser_download_url?: string
}

interface GithubRelease {
  tag_name?: string
  name?: string
  body?: string | null
  draft?: boolean
  prerelease?: boolean
  assets?: GithubAsset[]
}

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
}

/** Perbandingan waktu-konstan sederhana agar tidak bocor lewat timing. */
function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return diff === 0
}

async function verifySignature(
  secret: string,
  rawBody: string,
  header: string | null,
): Promise<boolean> {
  if (!header || !header.startsWith('sha256=')) return false
  const provided = header.slice('sha256='.length).trim().toLowerCase()
  if (!/^[0-9a-f]{64}$/.test(provided)) return false

  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const digest = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(rawBody),
  )
  return timingSafeEqual(toHex(digest), provided)
}

/** Semver fallback: v1.2.3 -> 10203. */
function versionCodeFromTag(tag: string): number {
  const match = /^v?(\d+)\.(\d+)\.(\d+)/.exec(tag.trim())
  if (!match) return 0
  const major = Number(match[1])
  const minor = Number(match[2])
  const patch = Number(match[3])
  if (![major, minor, patch].every(Number.isSafeInteger)) return 0
  return major * 10000 + minor * 100 + patch
}

function cleanReleaseNotes(body: string | null | undefined): string | null {
  if (!body) return null
  const cleaned = body.replace(HTML_COMMENT, '').trim()
  return cleaned.length > 0 ? cleaned : null
}

function findApkUrl(assets: GithubAsset[] | undefined): string | null {
  const apk = (assets ?? []).find((asset) =>
    asset.name?.toLowerCase().endsWith('.apk') &&
    typeof asset.browser_download_url === 'string' &&
    asset.browser_download_url.startsWith('https://')
  )
  return apk?.browser_download_url ?? null
}

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') {
    return json({ error: 'Gunakan metode POST.' }, 405, req)
  }

  const secret = Deno.env.get('GITHUB_WEBHOOK_SECRET')
  if (!secret) {
    return json(
      { error: 'GITHUB_WEBHOOK_SECRET belum diset pada Edge Function.' },
      500,
      req,
    )
  }

  const rawBody = await req.text()
  const valid = await verifySignature(
    secret,
    rawBody,
    req.headers.get(SIGNATURE_HEADER),
  )
  if (!valid) {
    return json({ error: 'Signature webhook tidak valid.' }, 401, req)
  }

  const event = req.headers.get(EVENT_HEADER)
  if (event !== 'release') {
    return json({ ignored: true, reason: `event ${event ?? 'unknown'}` }, 202, req)
  }

  try {
    const payload = JSON.parse(rawBody) as {
      action?: string
      release?: GithubRelease
    }

    if (payload.action !== 'published') {
      return json({ ignored: true, reason: `action ${payload.action}` }, 202, req)
    }

    const release = payload.release ?? {}
    if (release.draft || release.prerelease) {
      return json({ ignored: true, reason: 'draft/prerelease' }, 202, req)
    }

    const tag = (release.tag_name ?? '').trim()
    const apkUrl = findApkUrl(release.assets)
    if (!tag) {
      return json({ error: 'tag_name tidak ditemukan pada payload.' }, 422, req)
    }
    if (!apkUrl) {
      return json({ error: 'Aset .apk tidak ditemukan pada rilis.' }, 422, req)
    }

    const declaredCode = VERSION_CODE_MARKER.exec(release.body ?? '')
    const versionCode = declaredCode
      ? Number(declaredCode[1])
      : versionCodeFromTag(tag)
    if (!Number.isSafeInteger(versionCode) || versionCode <= 0) {
      return json(
        { error: `version_code tidak valid untuk tag ${tag}.` },
        422,
        req,
      )
    }

    const versionName = tag.replace(/^v/i, '')
    const forceMatch = FORCE_UPDATE_MARKER.exec(release.body ?? '')
    const forceUpdate = forceMatch ? forceMatch[1].toLowerCase() === 'true' : false

    const admin = adminClient()
    const { error } = await admin.from('app_versions').upsert(
      {
        platform: 'android',
        version_name: versionName,
        version_code: versionCode,
        release_notes: cleanReleaseNotes(release.body),
        apk_url: apkUrl,
        is_active: true,
        is_force_update: forceUpdate,
      },
      { onConflict: 'platform,version_code' },
    )

    if (error) {
      console.error('Gagal menyimpan app_versions:', error.message)
      return json({ error: error.message }, 500, req)
    }

    return json({
      ok: true,
      platform: 'android',
      version_name: versionName,
      version_code: versionCode,
      is_force_update: forceUpdate,
      apk_url: apkUrl,
    }, 200, req)
  } catch (caught) {
    console.error('github-release-hook gagal:', errorMessage(caught))
    return json({ error: errorMessage(caught) }, 400, req)
  }
})
