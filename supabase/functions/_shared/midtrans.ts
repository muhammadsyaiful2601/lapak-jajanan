/**
 * Integrasi Midtrans Core API — QRIS (Sandbox/Production).
 *
 * Alur:
 *   1. `createQrisCharge` memanggil POST /v2/charge dengan payment_type=qris.
 *   2. QR dirender dari `qr_string` (EMVCo) atau `actions.generate-qr-code`.
 *   3. `qris-webhook` memverifikasi signature SHA-512 lalu menandai order PAID.
 *
 * Mode demo: set secret PAYMENT_MOCK_MODE=true untuk mencoba alur tanpa
 * akun Midtrans. QR yang dihasilkan hanya untuk UAT dan tidak bisa dibayar.
 */

export interface MidtransItemDetail {
  id: string
  name: string
  price: number
  quantity: number
}

export interface QrisChargeInput {
  orderId: string
  grossAmount: number
  customerName: string
  customerPhone?: string | null
  items: MidtransItemDetail[]
  expiryMinutes: number
}

export interface QrisChargeResult {
  provider: 'MIDTRANS' | 'MOCK'
  transactionId: string | null
  gatewayStatus: string
  qrString: string | null
  qrUrl: string | null
  expiresAt: string
  raw: unknown
}

export interface MidtransNotification {
  order_id: string
  status_code: string
  gross_amount: string
  signature_key: string
  transaction_status: string
  fraud_status?: string
  transaction_id?: string
  payment_type?: string
  transaction_time?: string
  status_message?: string
  [key: string]: unknown
}

export type PaymentStatus = 'PENDING' | 'PAID' | 'EXPIRED' | 'FAILED' | 'REFUNDED'

export function isMockMode(): boolean {
  return (Deno.env.get('PAYMENT_MOCK_MODE') ?? '').toLowerCase() === 'true'
}

export function expiryMinutes(): number {
  const parsed = Number(Deno.env.get('QRIS_EXPIRY_MINUTES') ?? '15')
  if (!Number.isFinite(parsed) || parsed < 1) return 15
  return Math.min(Math.floor(parsed), 24 * 60)
}

function serverKey(): string {
  const key = Deno.env.get('MIDTRANS_SERVER_KEY')
  if (!key) {
    throw new Error(
      'MIDTRANS_SERVER_KEY belum diset. Isi lewat `supabase secrets set`, atau aktifkan PAYMENT_MOCK_MODE=true untuk demo.',
    )
  }
  return key
}

function chargeUrl(): string {
  const production = (Deno.env.get('MIDTRANS_IS_PRODUCTION') ?? '').toLowerCase() === 'true'
  return production
    ? 'https://api.midtrans.com/v2/charge'
    : 'https://api.sandbox.midtrans.com/v2/charge'
}

function basicAuth(key: string): string {
  return `Basic ${btoa(`${key}:`)}`
}

/**
 * Midtrans mengirim `expiry_time` dalam WIB tanpa zona waktu.
 * Tambahkan +07:00 agar countdown tidak meleset beberapa jam.
 */
function parseExpiry(value: unknown, fallbackMinutes: number): string {
  if (typeof value === 'string' && value.trim()) {
    const raw = value.trim().replace(' ', 'T')
    const hasZone = /(Z|[+-]\d{2}:?\d{2})$/i.test(raw)
    const parsed = Date.parse(hasZone ? raw : `${raw}+07:00`)
    if (Number.isFinite(parsed)) return new Date(parsed).toISOString()
  }
  return new Date(Date.now() + fallbackMinutes * 60_000).toISOString()
}

/** QR demo deterministik; bukan QRIS EMVCo yang valid. */
function mockCharge(input: QrisChargeInput): QrisChargeResult {
  const expiresAt = new Date(Date.now() + input.expiryMinutes * 60_000).toISOString()
  const qrString = [
    'LAPAK-JAJANAN-DEMO-QRIS',
    input.orderId,
    String(input.grossAmount),
    expiresAt,
  ].join('|')

  return {
    provider: 'MOCK',
    transactionId: `MOCK-${input.orderId}`.slice(0, 80),
    gatewayStatus: 'pending',
    qrString,
    qrUrl: null,
    expiresAt,
    raw: {
      provider: 'MOCK',
      note: 'Mode demo aktif (PAYMENT_MOCK_MODE=true). QR tidak dapat dibayar.',
      order_id: input.orderId,
      gross_amount: input.grossAmount,
    },
  }
}

export async function createQrisCharge(
  input: QrisChargeInput,
): Promise<QrisChargeResult> {
  if (isMockMode()) return mockCharge(input)

  const key = serverKey()
  const body = {
    payment_type: 'qris',
    transaction_details: {
      order_id: input.orderId,
      gross_amount: Math.round(input.grossAmount),
    },
    qris: { acquirer: 'gopay' },
    custom_expiry: {
      expiry_duration: input.expiryMinutes,
      unit: 'minute',
    },
    customer_details: {
      first_name: input.customerName.slice(0, 50),
      phone: input.customerPhone ?? undefined,
    },
    item_details: input.items.map((item) => ({
      id: item.id,
      price: Math.round(item.price),
      quantity: item.quantity,
      name: item.name.slice(0, 50),
    })),
  }

  const response = await fetch(chargeUrl(), {
    method: 'POST',
    headers: {
      Accept: 'application/json',
      'Content-Type': 'application/json',
      Authorization: basicAuth(key),
    },
    body: JSON.stringify(body),
  })

  const text = await response.text()
  let payload: Record<string, unknown>
  try {
    payload = JSON.parse(text) as Record<string, unknown>
  } catch {
    throw new Error(`Respons Midtrans tidak valid (HTTP ${response.status}).`)
  }

  const statusCode = String(payload.status_code ?? response.status)
  if (!response.ok || !statusCode.startsWith('2')) {
    const message =
      typeof payload.status_message === 'string'
        ? payload.status_message
        : `Midtrans menolak transaksi (HTTP ${response.status}).`
    throw new Error(message)
  }

  const actions = Array.isArray(payload.actions)
    ? (payload.actions as Array<{ name?: string; url?: string }>)
    : []
  const qrAction = actions.find((action) => action.name === 'generate-qr-code')

  const qrString =
    typeof payload.qr_string === 'string' && payload.qr_string.length > 0
      ? payload.qr_string
      : null
  const qrUrl =
    qrAction && typeof qrAction.url === 'string' && qrAction.url.length > 0
      ? qrAction.url
      : null

  if (!qrString && !qrUrl) {
    throw new Error('Midtrans tidak mengembalikan QRIS (qr_string/qr_url kosong).')
  }

  const expiresAt = parseExpiry(payload.expiry_time, input.expiryMinutes)

  return {
    provider: 'MIDTRANS',
    transactionId:
      typeof payload.transaction_id === 'string' ? payload.transaction_id : null,
    gatewayStatus:
      typeof payload.transaction_status === 'string'
        ? payload.transaction_status
        : 'pending',
    qrString,
    qrUrl,
    expiresAt,
    raw: payload,
  }
}

export function midtransServerKey(): string {
  return serverKey()
}

async function sha512Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-512',
    new TextEncoder().encode(value),
  )
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
}

function safeEqual(left: string, right: string): boolean {
  if (left.length !== right.length) return false
  let result = 0
  for (let index = 0; index < left.length; index += 1) {
    result |= left.charCodeAt(index) ^ right.charCodeAt(index)
  }
  return result === 0
}

/**
 * Signature Midtrans: SHA512(order_id + status_code + gross_amount + serverKey).
 * Dokumentasi: https://docs.midtrans.com/docs/https-notification-webhooks
 */
export async function verifyMidtransSignature(
  notification: MidtransNotification,
): Promise<boolean> {
  if (
    typeof notification.order_id !== 'string' ||
    typeof notification.status_code !== 'string' ||
    typeof notification.gross_amount !== 'string' ||
    typeof notification.signature_key !== 'string'
  ) {
    return false
  }

  const expected = await sha512Hex(
    `${notification.order_id}${notification.status_code}${notification.gross_amount}${serverKey()}`,
  )
  return safeEqual(expected.toLowerCase(), notification.signature_key.toLowerCase())
}

export function paymentStatusFromNotification(
  notification: MidtransNotification,
): PaymentStatus {
  const status = (notification.transaction_status ?? '').toLowerCase()
  const fraud = (notification.fraud_status ?? '').toLowerCase()

  switch (status) {
    case 'settlement':
      return 'PAID'
    case 'capture':
      return fraud === 'challenge' ? 'PENDING' : 'PAID'
    case 'pending':
      return 'PENDING'
    case 'expire':
      return 'EXPIRED'
    case 'cancel':
    case 'deny':
    case 'failure':
      return 'FAILED'
    case 'refund':
    case 'partial_refund':
      return 'REFUNDED'
    default:
      return 'PENDING'
  }
}
