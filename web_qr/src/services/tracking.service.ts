import { extractEdgeFunctionError, isSupabaseConfigured, supabase } from '../lib/supabase'
import type { TrackOrderResult } from '../types'

interface TrackOrderResponse extends Partial<TrackOrderResult> {
  error?: string
}

const DEMO_TRACKING_RESULT: TrackOrderResult = {
  order: {
    ticket_code: '#KD-5082',
    order_type: 'DELIVERY',
    customer_name: 'Rizky Ramadhan',
    delivery_address: 'Jl. Senopati No. 45',
    shipping_fee: 10000,
    payment_method: 'QRIS',
    payment_status: 'PAID',
    order_status: 'DIANTAR',
    subtotal_amount: 53000,
    pb1_amount: 5300,
    total_amount: 68300,
    created_at: new Date().toISOString(),
    confirmed_at: null,
    processed_at: null,
    delivered_at: null,
    completed_at: null,
  },
  items: [
    { menu_name: 'Bakmi Spesial Komplit', quantity: 1, unit_price: 28000, subtotal: 28000 },
    { menu_name: 'Dimsum Mentai', quantity: 1, unit_price: 20000, subtotal: 20000 },
    { menu_name: 'Es Teh Manis', quantity: 1, unit_price: 5000, subtotal: 5000 },
  ],
  driver: {
    name: 'Budi Santoso',
    vehicle_plate: 'AB 4120 SNF',
    whatsapp_number: '6281388992345',
  },
}

export async function fetchTrackedOrder(
  ticketCode: string,
  customerWhatsapp: string,
): Promise<TrackOrderResult> {
  if (!isSupabaseConfigured || !supabase) {
    return {
      ...DEMO_TRACKING_RESULT,
      order: {
        ...DEMO_TRACKING_RESULT.order,
        ticket_code: ticketCode.trim() || '#KD-5082',
      },
    }
  }

  const { data, error } = await supabase.functions.invoke<TrackOrderResponse>(
    'track-order',
    {
      body: {
        ticketCode: ticketCode.trim(),
        customerWhatsapp: customerWhatsapp.trim(),
      },
    },
  )

  if (error) {
    throw new Error(
      await extractEdgeFunctionError(
        error,
        'Pesanan tidak ditemukan atau nomor WhatsApp tidak sesuai.',
      ),
    )
  }

  if (!data?.order) {
    throw new Error(
      data?.error || 'Pesanan tidak ditemukan atau nomor WhatsApp tidak sesuai.',
    )
  }

  return {
    order: data.order,
    items: data.items ?? [],
    driver: data.driver ?? null,
  }
}
