import { createClient, type SupabaseClient } from '@supabase/supabase-js'

export { formatRupiah } from './pricing'

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined
const key = (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ||
  import.meta.env.VITE_SUPABASE_ANON_KEY) as string | undefined

export const isSupabaseConfigured = Boolean(url && key)

/** `null` saat env belum diisi — halaman tetap bisa dibuka untuk preview UI. */
export const supabase: SupabaseClient | null = isSupabaseConfigured
  ? createClient(url as string, key as string)
  : null

export async function extractEdgeFunctionError(
  error: unknown,
  fallback = 'Terjadi kesalahan pada server.',
): Promise<string> {
  if (error && typeof error === 'object' && 'context' in error) {
    const context = (error as { context?: unknown }).context
    if (context instanceof Response) {
      try {
        const body = (await context.clone().json()) as { error?: unknown }
        if (typeof body.error === 'string' && body.error.trim()) {
          return body.error.trim()
        }
      } catch {
        // Abaikan jika body bukan JSON valid.
      }
    }
  }
  if (error instanceof Error && error.message) {
    return error.message
  }
  return fallback
}
