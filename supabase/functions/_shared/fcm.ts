import type { SupabaseClient } from 'npm:@supabase/supabase-js@2'

/**
 * Pengiriman push notification lewat FCM HTTP v1 API (OAuth2 service account).
 *
 * Kredensial diambil dari Supabase Secret `FIREBASE_SERVICE_ACCOUNT_JSON`.
 * Seluruh fungsi di sini bersifat best-effort: kegagalan FCM tidak boleh
 * menggagalkan penyimpanan pesanan pelanggan di `create-online-order`.
 */

const OAUTH_TOKEN_URL = 'https://oauth2.googleapis.com/token'
const FCM_SEND_URL =
  'https://fcm.googleapis.com/v1/projects/{projectId}/messages:send'
const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging'

interface ServiceAccount {
  project_id: string
  client_email: string
  private_key: string
}

interface AccessTokenCache {
  token: string
  expiresAt: number
}

interface PushTokenRow {
  fcm_token: string
  platform: string
  route: string | null
}

export interface NewOrderPushInput {
  db: SupabaseClient
  orderId: string
  ticketCode: string
  customerName: string
  totalAmount: number
}

let cachedToken: AccessTokenCache | null = null

function parseServiceAccount(): ServiceAccount | null {
  const raw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')
  if (!raw) return null
  try {
    const parsed = JSON.parse(raw) as Partial<ServiceAccount>
    if (!parsed.project_id || !parsed.client_email || !parsed.private_key) {
      throw new Error('Kredensial service account tidak lengkap.')
    }
    return {
      project_id: parsed.project_id,
      client_email: parsed.client_email,
      // Secret sering menyimpan \\n literal pada private_key PEM.
      private_key: parsed.private_key.replace(/\\n/g, '\n'),
    }
  } catch (error) {
    console.error('fcm: FIREBASE_SERVICE_ACCOUNT_JSON tidak valid', error)
    return null
  }
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === 'string' ? new TextEncoder().encode(input) : input
  let binary = ''
  for (const byte of bytes) binary += String.fromCharCode(byte)
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}

async function createJwtAssertion(
  account: ServiceAccount,
  nowSeconds: number,
): Promise<string> {
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))
  const payload = base64UrlEncode(
    JSON.stringify({
      iss: account.client_email,
      scope: FCM_SCOPE,
      aud: OAUTH_TOKEN_URL,
      iat: nowSeconds,
      exp: nowSeconds + 3600,
    }),
  )
  const signingInput = `${header}.${payload}`

  const key = await crypto.subtle.importKey(
    'pkcs8',
    new TextEncoder().encode(account.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput),
  )
  return `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`
}

async function getAccessToken(account: ServiceAccount): Promise<string> {
  const now = Date.now()
  if (cachedToken && cachedToken.expiresAt > now + 60_000) {
    return cachedToken.token
  }

  const assertion = await createJwtAssertion(account, Math.floor(now / 1000))
  const body = new URLSearchParams({
    grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
    assertion,
  })
  const response = await fetch(OAUTH_TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: body.toString(),
  })
  if (!response.ok) {
    throw new Error(
      `OAuth Google gagal (${response.status}): ${await response.text()}`,
    )
  }

  const data = (await response.json()) as {
    access_token?: string
    expires_in?: number
  }
  if (!data.access_token) {
    throw new Error('Respons OAuth Google tidak memuat access_token.')
  }
  cachedToken = {
    token: data.access_token,
    expiresAt: now + (data.expires_in ?? 3600) * 1000,
  }
  return data.access_token
}

function formatRupiah(value: number): string {
  return new Intl.NumberFormat('id-ID', {
    maximumFractionDigits: 0,
  }).format(Math.round(value))
}

async function sendToToken(
  url: string,
  accessToken: string,
  row: PushTokenRow,
  input: NewOrderPushInput,
  body: string,
): Promise<void> {
  const route = row.route && row.route.startsWith('/')
    ? row.route
    : '/admin/orders'

  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json; charset=UTF-8',
    },
    body: JSON.stringify({
      message: {
        token: row.fcm_token,
        notification: {
          title: 'Pesanan Baru Masuk!',
          body,
        },
        data: {
          order_id: input.orderId,
          route,
          ticket_code: input.ticketCode,
          customer_name: input.customerName,
          total_amount: String(Math.round(input.totalAmount)),
        },
        android: {
          priority: 'HIGH',
          notification: {
            // Sama dengan channel Importance.max di NotificationService Flutter.
            channel_id: 'orders_channel',
            notification_priority: 'PRIORITY_MAX',
            visibility: 'PUBLIC',
            default_sound: true,
            default_vibrate_timings: true,
          },
        },
        apns: {
          payload: {
            aps: {
              sound: 'default',
              badge: 1,
              'thread-id': 'orders',
            },
          },
        },
      },
    }),
  })

  if (response.ok) return

  const detail = await response.text()
  // Token kedaluwarsa / perangkat tidak terdaftar lagi: bersihkan dari DB.
  if (response.status === 404 || response.status === 410) {
    await input.db
      .from('device_tokens')
      .delete()
      .eq('fcm_token', row.fcm_token)
  }
  throw new Error(`FCM ${response.status}: ${detail}`)
}

/**
 * Kirim notifikasi pesanan baru ke seluruh admin/kasir/owner yang memiliki
 * token FCM terdaftar. Tidak melempar error ke pemanggil.
 */
export async function sendNewOrderPush(
  input: NewOrderPushInput,
): Promise<void> {
  try {
    if (!Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')) {
      console.warn(
        'fcm: FIREBASE_SERVICE_ACCOUNT_JSON belum disetel; push notification dilewati.',
      )
      return
    }

    const { data, error } = await input.db.rpc('get_order_push_tokens')
    if (error) throw error
    const rows = (data ?? []) as PushTokenRow[]
    if (rows.length === 0) return

    const serviceAccount = parseServiceAccount()
    if (!serviceAccount) return

    const accessToken = await getAccessToken(serviceAccount)
    const url = FCM_SEND_URL.replace('{projectId}', serviceAccount.project_id)
    const body =
      `${input.ticketCode} • ${input.customerName} • ` +
      `Rp ${formatRupiah(input.totalAmount)}`

    const results = await Promise.allSettled(
      rows.map((row) => sendToToken(url, accessToken, row, input, body)),
    )
    for (const result of results) {
      if (result.status === 'rejected') {
        console.error('fcm: gagal mengirim ke satu perangkat', result.reason)
      }
    }
  } catch (error) {
    console.error('fcm: gagal mengirim push notification pesanan baru', error)
  }
}
