import type { SupabaseClient } from '@supabase/supabase-js'

export const TICKET_PREFIX = 'TKT'
export const FIRST_TICKET_NUMBER = 101

const TICKET_PATTERN = /^TKT-(\d+)$/i

/** `101` → `TKT-101`. */
export function formatTicketCode(sequence: number): string {
  return `${TICKET_PREFIX}-${sequence}`
}

export function parseTicketSequence(code: string | null | undefined): number | null {
  if (!code) return null
  const match = TICKET_PATTERN.exec(code.trim())
  if (!match) return null
  const value = Number.parseInt(match[1], 10)
  return Number.isFinite(value) ? value : null
}

/** Hitung kode berikutnya dari daftar kode yang sudah ada (mulai TKT-101). */
export function nextTicketCodeFrom(codes: Array<string | null | undefined>): string {
  let highest = FIRST_TICKET_NUMBER - 1
  for (const code of codes) {
    const sequence = parseTicketSequence(code)
    if (sequence !== null && sequence > highest) highest = sequence
  }
  return formatTicketCode(highest + 1)
}

/**
 * Buat kode tiket berikutnya dari Supabase.
 *
 * Memakai RPC `next_ticket_code()` bila sudah dipasang
 * (`database/rpc_ticket_code.sql`); jika belum, fallback membaca tabel
 * `orders`. Tanpa Supabase (mode preview) hasilnya `TKT-101`.
 */
export async function generateTicketCode(
  client: SupabaseClient | null,
): Promise<string> {
  if (!client) return nextTicketCodeFrom([])

  try {
    const { data, error } = await client.rpc('next_ticket_code')
    if (!error && typeof data === 'string' && parseTicketSequence(data) !== null) {
      return data
    }
  } catch {
    // RPC belum tersedia — lanjut ke fallback.
  }

  const { data, error } = await client
    .from('orders')
    .select('ticket_code')
    .like('ticket_code', `${TICKET_PREFIX}-%`)
    .order('created_at', { ascending: false })
    .limit(500)

  if (error) return nextTicketCodeFrom([])
  return nextTicketCodeFrom((data ?? []).map((row) => row.ticket_code as string | null))
}

/** Deteksi bentrok `ticket_code UNIQUE` dari PostgreSQL/Supabase. */
export function isTicketCodeConflict(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false
  const candidate = error as { code?: string; message?: string }
  return (
    candidate.code === '23505' ||
    (candidate.message ?? '').toLowerCase().includes('ticket_code')
  )
}
