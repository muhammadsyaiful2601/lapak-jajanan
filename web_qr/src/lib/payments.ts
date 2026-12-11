import type { Order, PaymentStatus } from '../types'
import { supabase } from './supabase'

/**
 * Klien untuk Edge Function Payment Gateway QRIS.
 * Lihat supabase/functions/* dan docs/10_m4_slot1_qris_gateway.md.
 */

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
  shipping_rate_id: string | null
  items: QrisItemInput[]
}

export interface CreateOnlineOrderResult {
  order: {
    id: string
    ticket_code: string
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
}

export interface PaymentOrderStatus {
  ticket_code: string
  order_type: 'DELIVERY' | 'PICKUP'
  payment_method: 'CASH' | 'QRIS'
  payment_status: PaymentStatus
  gateway_status: string | null
  gateway_transaction_id: string | null
  qr_string: string | null
  qr_url: string | null
  expires_at: string | null
  paid_at: string | null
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

/** Ambil pesan `{ error, detail }` dari FunctionsHttpError. */
async function functionErrorMessage(error: unknown): Promise<string> {
  const candidate = error as { message?: string; context?: Response; name?: string }
  const response = candidate?.context

  if (response && typeof response.clone === 'function') {
    try {
      const payload = (await response.clone().json()) as {
        error?: string
        detail?: string
      }
      if (payload?.error) {
        return payload.detail
          ? `${payload.error} (${payload.detail})`
          : payload.error
      }
    } catch {
      // Respons bukan JSON; pakai pesan default di bawah.
    }
  }

  if (
    candidate?.name === 'FunctionsFetchError' ||
    candidate?.name === 'FunctionsRelayError' ||
    candidate?.message?.includes('Failed to send a request')
  ) {
    return 'Tidak dapat menghubungi layanan pembayaran. Pastikan Edge Function sudah dideploy dan koneksi internet aktif.'
  }

  return candidate?.message ?? 'Edge Function gagal dipanggil.'
}

export async function createOnlineOrder(
  input: CreateOnlineOrderInput,
): Promise<CreateOnlineOrderResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('create-online-order', {
    body: input,
  })

  if (error) throw new Error(await functionErrorMessage(error))

  const payload = data as
    | (CreateOnlineOrderResult & { error?: string; detail?: string })
    | null

  if (!payload || payload.error) {
    throw new Error(payload?.error ?? 'Gagal membuat pesanan.')
  }
  if (!payload.order?.ticket_code) {
    throw new Error('Respons pembuatan pesanan tidak lengkap.')
  }
  if (input.payment_method === 'QRIS' && !payload.payment) {
    throw new Error('Respons QRIS tidak lengkap.')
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

  if (error) throw new Error(await functionErrorMessage(error))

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

  if (error) throw new Error(await functionErrorMessage(error))

  const payload = data as { error?: string } | null
  if (payload?.error) throw new Error(payload.error)
}

export async function fetchOrderTracking(
  ticketCode: string,
): Promise<OrderTrackingResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('order-tracking', {
    body: { ticket_code: ticketCode },
  })

  if (error) throw new Error(await functionErrorMessage(error))

  const payload = data as (OrderTrackingResult & { error?: string }) | null
  if (!payload || payload.error || !payload.order) {
    throw new Error(payload?.error ?? 'Data pelacakan pesanan tidak tersedia.')
  }

  return payload
}

export async function fetchOrderHistory(
  whatsapp: string,
): Promise<OrderHistoryResult> {
  const client = requireClient()
  const { data, error } = await client.functions.invoke('order-history', {
    body: { whatsapp },
  })

  if (error) throw new Error(await functionErrorMessage(error))

  const payload = data as (OrderHistoryResult & { error?: string }) | null
  if (!payload || payload.error || !Array.isArray(payload.orders)) {
    throw new Error(payload?.error ?? 'Riwayat pesanan gagal dimuat.')
  }

  return payload
}
