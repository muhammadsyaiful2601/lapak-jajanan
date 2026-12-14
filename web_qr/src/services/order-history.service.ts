import { extractEdgeFunctionError, isSupabaseConfigured, supabase } from '../lib/supabase'
import type { OrderHistoryResult } from '../types'

interface OrderHistoryResponse extends Partial<OrderHistoryResult> {
  error?: string
}

const DEMO_HISTORY_RESULT: OrderHistoryResult = {
  orders: [
    {
      ticket_code: '#KD-5082',
      order_type: 'DELIVERY',
      customer_name: 'Rizky Ramadhan',
      delivery_address: 'Titik lokasi: -6.2241, 106.8095',
      shipping_fee: 10000,
      payment_method: 'QRIS',
      payment_status: 'PAID',
      order_status: 'DIANTAR',
      subtotal_amount: 53000,
      pb1_amount: 5300,
      total_amount: 68300,
      created_at: new Date().toISOString(),
      items: [
        { menu_name: 'Bakmi Spesial', quantity: 1, subtotal: 28000 },
        { menu_name: 'Dimsum Mentai', quantity: 1, subtotal: 20000 },
        { menu_name: 'Es Teh Manis', quantity: 1, subtotal: 5000 },
      ],
    },
    {
      ticket_code: '#KD-4912',
      order_type: 'PICKUP',
      customer_name: 'Rizky Ramadhan',
      delivery_address: null,
      shipping_fee: 0,
      payment_method: 'QRIS',
      payment_status: 'PAID',
      order_status: 'SELESAI',
      subtotal_amount: 32000,
      pb1_amount: 0,
      total_amount: 32000,
      created_at: new Date(Date.now() - 86400000).toISOString(),
      items: [{ menu_name: 'Bakmi Spesial', quantity: 1, subtotal: 32000 }],
    },
  ],
  pagination: {
    page: 1,
    pageSize: 10,
    total: 2,
    hasMore: false,
  },
}

export async function fetchOrderHistory(
  customerWhatsapp: string,
  page = 1,
  pageSize = 10,
): Promise<OrderHistoryResult> {
  if (!isSupabaseConfigured || !supabase) {
    return DEMO_HISTORY_RESULT
  }

  const { data, error } = await supabase.functions.invoke<OrderHistoryResponse>(
    'customer-order-history',
    {
      body: {
        customerWhatsapp: customerWhatsapp.trim(),
        page,
        pageSize,
      },
    },
  )

  if (error) {
    throw new Error(
      await extractEdgeFunctionError(error, 'Gagal memuat riwayat pesanan.'),
    )
  }

  if (!data?.orders || !data.pagination) {
    throw new Error(data?.error || 'Respon riwayat pesanan tidak valid.')
  }

  return {
    orders: data.orders,
    pagination: data.pagination,
  }
}
