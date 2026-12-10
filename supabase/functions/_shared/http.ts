/**
 * Helper HTTP + CORS untuk Edge Function Lapak Jajanan.
 * Origin frontend dapat dibatasi lewat secret APP_ORIGIN.
 */

export const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': Deno.env.get('APP_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  })
}

/** Mengembalikan response preflight bila request OPTIONS. */
export function preflight(req: Request): Response | null {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }
  return null
}

export function errorMessage(caught: unknown): string {
  if (caught instanceof Error) return caught.message
  if (typeof caught === 'string') return caught
  return 'Terjadi kesalahan yang tidak diketahui.'
}
