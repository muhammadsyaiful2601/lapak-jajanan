/**
 * Helper penyamaran PII (nama, nomor WhatsApp, dan alamat) untuk respons publik.
 */

export function maskCustomerName(name: string | null | undefined): string {
  const trimmed = (name ?? '').trim()
  if (!trimmed) return 'Pelanggan'
  const parts = trimmed.split(/\s+/).filter(Boolean)
  return parts
    .map((part) => {
      if (part.length <= 1) return '*'
      return `${part[0]}${'*'.repeat(Math.min(part.length - 1, 3))}`
    })
    .join(' ')
}

export function maskWhatsapp(value: string | null | undefined): string | null {
  const digits = (value ?? '').replace(/\D/g, '')
  if (!digits) return null
  if (digits.length <= 4) return '****'
  return `${digits.slice(0, 4)}****${digits.slice(-3)}`
}

/**
 * Menyamarkan alamat lengkap sehingga hanya menyisakan area/nama jalan utama
 * tanpa nomor rumah, blok, RT/RW, atau detail unit.
 */
export function maskDeliveryAddress(address: string | null | undefined): string | null {
  const raw = (address ?? '').trim()
  if (!raw) return null

  const cleaned = raw
    .replace(
      /\b(?:no\.?|nomor|blok|rt\.?|rw\.?|kav\.?|unit|lantai|lt\.?|gang|gg\.?)\s*[a-z0-9/-]+/gi,
      '',
    )
    .replace(/\b\d+[a-z]?\b/gi, '')
    .replace(/\s*,\s*,+/g, ',')
    .replace(/\s{2,}/g, ' ')
    .replace(/^[\s,.-]+|[\s,.-]+$/g, '')
    .trim()

  if (!cleaned) return 'Area pengantaran terverifikasi'
  const segments = cleaned
    .split(',')
    .map((segment) => segment.trim())
    .filter(Boolean)
  const summary = segments.slice(0, 2).join(', ')
  return summary.length > 60 ? `${summary.slice(0, 60)}...` : summary
}
