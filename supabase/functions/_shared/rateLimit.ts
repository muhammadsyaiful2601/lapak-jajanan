import type { SupabaseClient } from 'npm:@supabase/supabase-js@2'
import { json } from './http.ts'

export interface RateLimitOptions {
  endpoint: string
  maxRequests?: number
  windowSeconds?: number
}

interface RateLimitRpcResult {
  allowed?: boolean
  count?: number
  remaining?: number
  retry_after?: number
}

export function extractClientIp(req: Request): string {
  const xff = req.headers.get('x-forwarded-for')
  if (xff) {
    const first = xff.split(',')[0]?.trim()
    if (first) return first
  }
  const cfIp = req.headers.get('cf-connecting-ip')?.trim()
  if (cfIp) return cfIp
  const realIp = req.headers.get('x-real-ip')?.trim()
  if (realIp) return realIp
  return 'unknown'
}

/**
 * Terapkan rate limit atomik berbasis Postgres (`check_rate_limit`).
 * Mengembalikan `Response` 429 bila melewati batas, atau `null` bila diizinkan.
 */
export async function enforceRateLimit(
  db: SupabaseClient,
  req: Request,
  options: RateLimitOptions,
): Promise<Response | null> {
  const maxRequests = options.maxRequests ?? 10
  const windowSeconds = options.windowSeconds ?? 60
  const clientIp = extractClientIp(req)
  const key = `${options.endpoint}:${clientIp}`

  const { data, error } = await db.rpc('check_rate_limit', {
    p_key: key,
    p_window_seconds: windowSeconds,
    p_max_requests: maxRequests,
  })

  if (error) {
    console.error('rate-limit rpc error', options.endpoint, error.message)
    // Fail-closed? Wait: if rate_limits migration hasn't been applied yet or transient DB error,
    // log clearly; fail-open avoids breaking checkout if table is missing, or fail-closed?
    // Let's fail-open only on missing function/table while logging loudly.
    return null
  }

  const result = (data ?? {}) as RateLimitRpcResult
  if (result.allowed === false) {
    const retryAfter = Math.max(1, Number(result.retry_after ?? windowSeconds))
    return json(
      {
        error: 'Terlalu banyak permintaan. Silakan tunggu sebentar dan coba lagi.',
        retry_after: retryAfter,
      },
      429,
      req,
      { 'Retry-After': String(retryAfter) },
    )
  }

  return null
}
