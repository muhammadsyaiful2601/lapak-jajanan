/** Model data yang mirip dengan skema Supabase di database/database_schema.sql. */

export type OrderStatus =
  | 'MENUNGGU_KONFIRMASI'
  | 'DIPROSES'
  | 'DIANTAR'
  | 'SELESAI'
  | 'DITOLAK'

export type OrderType = 'DELIVERY' | 'PICKUP'
export type PaymentMethod = 'CASH' | 'QRIS'

export interface Location {
  id: string
  slug: string
  name: string
  address: string | null
  open_time: string
  close_time: string
  is_open: boolean
  latitude?: number | null
  longitude?: number | null
}

export interface Category {
  id: string
  name: string
  sort_order: number
}

export interface Menu {
  id: string
  category_id: string | null
  name: string
  description: string | null
  price: number
  image_url: string | null
  is_available: boolean
}

export interface Topping {
  id: string
  menu_id: string
  topping_name: string
  extra_price: number
  is_available: boolean
}

export interface ShippingRate {
  id: string
  zone_name: string
  fee: number
  is_active: boolean
  min_distance_km: number
  max_distance_km: number | null
}

export type PaymentStatus = 'PENDING' | 'PAID' | 'EXPIRED' | 'FAILED' | 'REFUNDED'

export interface OjekDriver {
  id: string
  name: string
  whatsapp_number: string
  vehicle_plate: string | null
  is_online: boolean
  is_busy: boolean
  created_at?: string
}

export interface OrderItem {
  id?: string
  order_id?: string
  menu_id?: string | null
  menu_name: string
  selected_toppings?: string[] | Array<{ name?: string; topping_name?: string }>
  quantity: number
  unit_price: number
  subtotal: number
  item_note?: string | null
}

export interface Order {
  id: string
  ticket_code: string
  location_id?: string | null
  ojek_id?: string | null
  order_type: 'DELIVERY' | 'PICKUP'
  order_source: 'WEB_QR' | 'POS_WALKIN'
  customer_name: string
  customer_whatsapp: string | null
  delivery_address: string | null
  delivery_lat?: number | null
  delivery_lng?: number | null
  shipping_fee: number
  payment_method: 'CASH' | 'QRIS'
  payment_status: PaymentStatus
  order_status: OrderStatus
  subtotal_amount: number
  pb1_amount?: number
  total_amount: number
  cash_received?: number
  cash_change?: number
  wa_receipt_sent?: boolean
  created_at: string
  /** Kolom Payment Gateway QRIS (lihat database/payment_gateway.sql). */
  payment_gateway?: 'MIDTRANS' | 'MOCK' | null
  gateway_order_id?: string | null
  gateway_transaction_id?: string | null
  gateway_status?: string | null
  qr_string?: string | null
  qr_url?: string | null
  payment_expires_at?: string | null
  paid_at?: string | null
  confirmed_at?: string | null
  processed_at?: string | null
  delivered_at?: string | null
  completed_at?: string | null
  rejected_at?: string | null
  rejection_reason?: string | null
  updated_at?: string | null
  /** Relasi opsional dari `select('*, ojek_drivers(*)')`. */
  ojek_drivers?: OjekDriver | OjekDriver[] | null
  /** Relasi opsional dari `select('*, order_items(*)')`. */
  order_items?: OrderItem[]
}

export type MenuTone = 'orange' | 'red' | 'green' | 'yellow' | 'brown'
export type VariantId = 'reguler' | 'jumbo'

/** Ringkasan menu yang disimpan di keranjang agar tampilan tidak perlu fetch ulang. */
export interface CartMenuSnapshot {
  id: string
  name: string
  description: string | null
  price: number
  image_url: string | null
  emoji: string
  tone: MenuTone
  badge?: string
  tag?: string
}

export interface CartTopping {
  id: string
  name: string
  price: number
}

export interface CartItem {
  key: string
  menuId: string
  name: string
  unitPrice: number
  toppingNames: string[]
  quantity: number
  note: string
  menu?: CartMenuSnapshot
  variantId?: VariantId
  variantLabel?: string
  variantExtra?: number
  toppings?: CartTopping[]
  /** Ditandai true bila sinkronisasi katalog mendeteksi menu/topping sudah habis. */
  isUnavailable?: boolean
  unavailableReason?: string
}

