/**
 * Helper HTTP + CORS untuk Edge Function Lapak Jajanan.
 * Origin frontend dibatasi lewat secret APP_ORIGIN (dapat berupa daftar
 * dipisahkan koma). Tidak pernah menggunakan wildcard '*'.
 */

const DEFAULT_LOCAL_ORIGINS = [
  'http://localhost:5173',
  'http://localhost:4173',
  'http://127.0.0.1:5173',
  'http://127.0.0.1:4173',
]

function normalizeOrigin(origin: string): string {
  return origin.trim().replace(/\/+$/, '')
}

export function allowedOrigins(): string[] {
  const configured = Deno.env.get('APP_ORIGIN') ?? ''
  const parsed = configured
    .split(',')
    .map(normalizeOrigin)
    .filter((item) => item.length > 0 && item !== '*')
  return parsed.length > 0 ? parsed : DEFAULT_LOCAL_ORIGINS
}

export function isOriginAllowed(origin: string | null): boolean {
  if (!origin) return true
  const normalized = normalizeOrigin(origin)
  return allowedOrigins().includes(normalized)
}

export function corsHeaders(req?: Request): Record<string, string> {
  const origins = allowedOrigins()
  const reqOrigin = req?.headers.get('origin') ?? null
  const matchedOrigin =
    reqOrigin && isOriginAllowed(reqOrigin)
      ? normalizeOrigin(reqOrigin)
      : origins[0]

  return {
    'Access-Control-Allow-Origin': matchedOrigin,
    'Access-Control-Allow-Headers':
      'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    Vary: 'Origin',
  }
}

export function json(
  body: unknown,
  status = 200,
  req?: Request,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders(req),
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...extraHeaders,
    },
  })
}

/**
 * Validasi CORS preflight & tolak origin tak dikenal pada method non-GET.
 * Panggil di awal setiap handler sebelum memproses request.
 */
export function preflight(req: Request): Response | null {
  const origin = req.headers.get('origin')
  if (req.method === 'OPTIONS') {
    if (origin && !isOriginAllowed(origin)) {
      return json({ error: 'Origin tidak diizinkan.' }, 403, req)
    }
    return new Response('ok', { headers: corsHeaders(req) })
  }

  if (req.method !== 'GET' && origin && !isOriginAllowed(origin)) {
    return json({ error: 'Origin tidak diizinkan.' }, 403, req)
  }

  return null
}

export function errorMessage(caught: unknown): string {
  if (caught instanceof Error) return caught.message
  if (typeof caught === 'string') return caught
  return 'Terjadi kesalahan yang tidak diketahui.'
}
