import type { SupabaseClient } from '@supabase/supabase-js'

export const TICKET_PREFIX = 'TKT'
export const FIRST_TICKET_NUMBER = 101

const TICKET_PATTERN = /^TKT-(\d+)$/i
const TOKEN_MAP_KEY = 'lapak-jajanan-tracking-tokens'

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
 * Buat kode tiket berikutnya dari Supabase melalui RPC `next_ticket_code()`.
 * Tanpa fallback query anon ke tabel `orders`. Mode tanpa Supabase (preview)
 * tetap mengembalikan `TKT-101`.
 */
export async function generateTicketCode(
  client: SupabaseClient | null,
): Promise<string> {
  if (!client) return nextTicketCodeFrom([])

  const { data, error } = await client.rpc('next_ticket_code')
  if (error) {
    throw new Error(
      error.message || 'Gagal menghasilkan kode tiket dari server.',
    )
  }
  if (typeof data !== 'string' || parseTicketSequence(data) === null) {
    throw new Error('Format kode tiket dari server tidak valid.')
  }
  return data
}

/** Deteksi bentrok `ticket_code UNIQUE` (PostgreSQL 23505 / HTTP 409). */
export function isTicketCodeConflict(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false
  const candidate = error as {
    code?: string
    status?: number
    message?: string
  }
  const msg = (candidate.message ?? '').toLowerCase()
  return (
    candidate.code === '23505' ||
    (candidate.status === 409 && msg.includes('kode pesanan')) ||
    msg.includes('ticket_code') ||
    msg.includes('kode pesanan sudah dipakai')
  )
}

export function buildTrackingPath(trackingToken: string): string {
  return `/track/${encodeURIComponent(trackingToken)}`
}

export function saveTrackingTokenForTicket(
  ticketCode: string,
  trackingToken: string,
): void {
  if (typeof sessionStorage === 'undefined' || !ticketCode || !trackingToken) {
    return
  }
  try {
    const raw = sessionStorage.getItem(TOKEN_MAP_KEY)
    const map = raw ? (JSON.parse(raw) as Record<string, string>) : {}
    map[ticketCode] = trackingToken
    sessionStorage.setItem(TOKEN_MAP_KEY, JSON.stringify(map))
  } catch {
    // Abaikan error penyimpanan sesi
  }
}

export function getTrackingTokenForTicket(ticketCode: string): string {
  if (typeof sessionStorage === 'undefined' || !ticketCode) return ''
  try {
    const raw = sessionStorage.getItem(TOKEN_MAP_KEY)
    if (!raw) return ''
    const map = JSON.parse(raw) as Record<string, string>
    return map[ticketCode] ?? ''
  } catch {
    return ''
  }
}
