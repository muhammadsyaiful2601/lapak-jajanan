/** Model data yang selaras dengan skema Supabase di database/database_schema.sql. */

export type OrderStatus =
  | 'MENUNGGU_KONFIRMASI'
  | 'DIPROSES'
  | 'DIANTAR'
  | 'SELESAI'

export type OrderType = 'DELIVERY' | 'PICKUP'
export type PaymentMethod = 'CASH' | 'QRIS'
export type VariantId = 'reguler' | 'jumbo'

export interface Location {
  id: string
  slug: string
  name: string
  address: string | null
  open_time: string
  close_time: string
  is_open: boolean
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
}

export interface Order {
  id: string
  ticket_code: string
  order_type: OrderType
  order_source: 'WEB_QR' | 'POS_WALKIN'
  customer_name: string
  customer_whatsapp: string | null
  delivery_address: string | null
  delivery_lat?: number | null
  delivery_lng?: number | null
  shipping_fee: number
  payment_method: PaymentMethod
  payment_status: 'PENDING' | 'PAID'
  order_status: OrderStatus
  subtotal_amount: number
  pb1_amount?: number
  total_amount: number
  created_at: string
}

export type MenuTone = 'orange' | 'red' | 'green' | 'yellow' | 'brown'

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

export type DeliveryLocationStatus =
  | 'idle'
  | 'loading'
  | 'success'
  | 'permission_denied'
  | 'position_unavailable'
  | 'timeout'
  | 'unsupported'
  | 'error'

export interface DeliveryCoordinates {
  latitude: number
  longitude: number
  accuracy: number
  timestamp: number
}

export interface DeliveryLocationState {
  status: DeliveryLocationStatus
  coordinates: DeliveryCoordinates | null
  errorMessage: string | null
}

export interface CreateOrderItemPayload {
  menuId: string
  variantId: VariantId
  toppingIds: string[]
  quantity: number
  note: string
}

export interface CreateOrderPayload {
  idempotencyKey: string
  ticketCode: string
  locationId: string
  orderType: OrderType
  paymentMethod: PaymentMethod
  customerName: string
  customerWhatsapp: string
  deliveryAddress: string | null
  deliveryDetail: string | null
  deliveryLat: number | null
  deliveryLng: number | null
  shippingRateId: string | null
  items: CreateOrderItemPayload[]
}

export interface CreateOrderResult {
  id: string
  ticket_code: string
  subtotal_amount: number
  pb1_amount: number
  shipping_fee: number
  total_amount: number
  created_at: string
  idempotent_replay?: boolean
}

export interface TrackOrderItem {
  menu_name: string
  quantity: number
  unit_price: number
  subtotal: number
  selected_toppings?: string[]
  item_note?: string | null
}

export interface TrackOrderDriver {
  name: string
  vehicle_plate: string | null
  whatsapp_number: string
}

export interface TrackedOrder {
  ticket_code: string
  order_type: OrderType
  customer_name: string
  delivery_address: string | null
  shipping_fee: number
  payment_method: PaymentMethod
  payment_status: 'PENDING' | 'PAID'
  order_status: OrderStatus
  subtotal_amount: number
  pb1_amount: number
  total_amount: number
  created_at: string
  confirmed_at: string | null
  processed_at: string | null
  delivered_at: string | null
  completed_at: string | null
}

export interface TrackOrderResult {
  order: TrackedOrder
  items: TrackOrderItem[]
  driver: TrackOrderDriver | null
}

export interface OrderHistoryItem {
  menu_name: string
  quantity: number
  subtotal: number
}

export interface OrderHistoryEntry {
  ticket_code: string
  order_type: OrderType
  customer_name: string
  delivery_address: string | null
  shipping_fee: number
  payment_method: PaymentMethod
  payment_status: 'PENDING' | 'PAID'
  order_status: OrderStatus
  subtotal_amount: number
  pb1_amount: number
  total_amount: number
  created_at: string
  items: OrderHistoryItem[]
}

export interface OrderHistoryPagination {
  page: number
  pageSize: number
  total: number
  hasMore: boolean
}

export interface OrderHistoryResult {
  orders: OrderHistoryEntry[]
  pagination: OrderHistoryPagination
}
