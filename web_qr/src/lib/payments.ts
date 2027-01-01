import type { Order, PaymentStatus } from '../types'
import { supabase } from './supabase'

/**
 * Klien untuk Edge Function Payment Gateway QRIS & Pelacakan Pesanan.
 */

export class EdgeFunctionError extends Error {
  status?: number
  code?: string

  constructor(message: string, status?: number, code?: string) {
    super(message)
    this.name = 'EdgeFunctionError'
    this.status = status
    this.code = code
  }
}

export interface QrisItemInput {
  menu_id: string
  quantity: number
  note: string
  variant_id: 'reguler' | 'jumbo'
  topping_ids: string[]
}

export interface CreateOnlineOrderInput {
  ticket_code: string
  location_id: string
  order_type: 'DELIVERY' | 'PICKUP'
  payment_method: 'CASH' | 'QRIS'
  customer_name: string
  customer_whatsapp: string
  delivery_address: string | null
  delivery_lat: number | null
  delivery_lng: number | null
  items: QrisItemInput[]
}

export interface CreateOnlineOrderResult {
  order: {
    id: string
    ticket_code: string
    tracking_token?: string
    payment_method: 'CASH' | 'QRIS'
    payment_status: 'PENDING'
    subtotal_amount: number
    pb1_amount: number
    shipping_fee: number
    total_amount: number
  }
  payment: {
    provider: 'MIDTRANS' | 'MOCK'
    qr_string: string | null
    qr_url: string | null
    expires_at: string
    mock: boolean
  } | null
  payment_mode?: 'instant' | 'manual_qris' | 'cash'
  static_qris_url?: string | null
  qr_image_url?: string | null
}

export interface PaymentOrderStatus {
  ticket_code: string
  order_type: 'DELIVERY' | 'PICKUP'
  payment_method: 'CASH' | 'QRIS'
  payment_status: PaymentStatus
  order_status: string
  gateway_status: string | null
  gateway_transaction_id: string | null
  qr_string: string | null
  qr_url: string | null
  expires_at: string | null
  paid_at: string | null
  payment_proof_url: string | null
  subtotal_amount: number
  pb1_amount: number
  shipping_fee: number
  total_amount: number
  created_at: string
  mock: boolean
}

export interface PaymentStatusResult {
  order: PaymentOrderStatus
}

export interface TrackingOrderItem {
  menu_name: string
  selected_toppings: string[]
  quantity: number
  unit_price: number
  subtotal: number
  item_note: string | null
}

export interface TrackingOrder extends Omit<Order, 'customer_whatsapp'> {
  confirmed_at: string | null
  processed_at: string | null
  delivered_at: string | null
  completed_at: string | null
  rejected_at: string | null
  rejection_reason: string | null
  payment_proof_url: string | null
  location_name: string | null
  ojek: {
    name: string
    vehicle_plate: string | null
  } | null
}

export interface OrderTrackingResult {
  order: TrackingOrder
  items: TrackingOrderItem[]
}

export interface HistoryOrderItem {
  menu_name: string
  quantity: number
  subtotal: number
}

export interface HistoryOrder extends Order {
  tracking_token?: string
  location_name?: string | null
  ojek?: {
    name: string
    vehicle_plate: string | null
  } | null
}

export interface OrderHistoryResult {
  orders: HistoryOrder[]
  items_by_order: Record<string, HistoryOrderItem[]>
}

function requireClient() {
  if (!supabase) {
    throw new Error(
      'Supabase belum dikonfigurasi. Isi VITE_SUPABASE_URL & VITE_SUPABASE_PUBLISHABLE_KEY di .env.',
    )
  }
  return supabase
}

/** Ambil pesan `{ error, detail, code }` dari FunctionsHttpError. */
async function toEdgeFunctionError(error: unknown): Promise<EdgeFunctionError> {
  const candidate = error as { message?: string; context?: Response; name?: string }
  const response = candidate?.context

  if (response && typeof response.clone === 'function') {
    try {
      const payload = (await response.clone().json()) as {
        error?: string
        detail?: string
        code?: string
      }
      if (payload?.error) {
        const msg = payload.detail
          ? `${payload.error} (${payload.detail})`
          : payload.error
        return new EdgeFunctionError(msg, response.status, payload.code)
      }
    } catch {
      // Respons bukan JSON; pakai pesan default di bawah.
    }
    return new EdgeFunctionError(
      candidate?.message ?? 'Edge Function gagal dipanggil.',
      response.status,
    )
  }

  if (
    candidate?.name === 'FunctionsFetchError' ||
    candidate?.name === 'FunctionsRelayError' ||
    candidate?.message?.includes('Failed to send a request')
  ) {
    return new EdgeFunctionError(
      'Tidak dapat menghubungi layanan pembayaran. Pastikan Edge Function sudah dideploy dan koneksi internet aktif.',
    )
  }

  return new EdgeFunctionError(
    candidate?.message ?? 'Edge Function gagal dipanggil.',
  )
}

export async function createOnlineOrder(
  input: CreateOnlineOrderInput,
): Promise<CreateOnlineOrderResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('create-online-order', {
    body: input,
  })

  if (error) throw await toEdgeFunctionError(error)

  const payload = data as
    | (CreateOnlineOrderResult & { error?: string; detail?: string; code?: string })
    | null

  if (!payload || payload.error) {
    throw new EdgeFunctionError(
      payload?.error ?? 'Gagal membuat pesanan.',
      undefined,
      payload?.code,
    )
  }
  if (!payload.order?.ticket_code) {
    throw new Error(
      'Server tidak mengembalikan nomor tiket. Periksa halaman admin sebelum mencoba lagi agar tidak membuat pesanan ganda.',
    )
  }
  if (input.payment_method === 'QRIS' && !payload.payment && !payload.qr_image_url && !payload.static_qris_url) {
    throw new Error(
      'Pesanan tidak menerima detail QRIS. Periksa halaman admin sebelum mencoba lagi agar tidak membuat pesanan ganda.',
    )
  }

  return payload
}

export async function fetchPaymentStatus(
  ticketCode: string,
): Promise<PaymentOrderStatus> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('payment-status', {
    body: { ticket_code: ticketCode },
  })

  if (error) throw await toEdgeFunctionError(error)

  const payload = data as (PaymentStatusResult & { error?: string }) | null
  if (!payload || payload.error || !payload.order) {
    throw new Error(payload?.error ?? 'Status pembayaran tidak tersedia.')
  }

  return payload.order
}

/** Hanya berhasil bila PAYMENT_MOCK_MODE=true di Edge Function. */
export async function simulateQrisPayment(ticketCode: string): Promise<void> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('simulate-qris-payment', {
    body: { ticket_code: ticketCode },
  })

  if (error) throw await toEdgeFunctionError(error)

  const payload = data as { error?: string } | null
  if (payload?.error) throw new Error(payload.error)
}

export async function fetchOrderTracking(
  trackingToken: string,
): Promise<OrderTrackingResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('order-tracking', {
    body: { tracking_token: trackingToken },
  })

  if (error) throw await toEdgeFunctionError(error)

  const payload = data as (OrderTrackingResult & { error?: string }) | null
  if (!payload || payload.error || !payload.order) {
    throw new Error(payload?.error ?? 'Data pelacakan pesanan tidak tersedia.')
  }

  return payload
}

export async function fetchOrderHistory(
  whatsapp: string,
  ticketCode: string,
): Promise<OrderHistoryResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('order-history', {
    body: { whatsapp, ticket_code: ticketCode },
  })

  if (error) throw await toEdgeFunctionError(error)

  const payload = data as (OrderHistoryResult & { error?: string }) | null
  if (!payload || payload.error || !Array.isArray(payload.orders)) {
    throw new Error(payload?.error ?? 'Riwayat pesanan gagal dimuat.')
  }

  return payload
}
