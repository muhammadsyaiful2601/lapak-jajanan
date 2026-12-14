import { extractEdgeFunctionError, isSupabaseConfigured, supabase } from '../lib/supabase'
import type { CreateOrderPayload, CreateOrderResult } from '../types'

interface CreateOrderResponse {
  order?: CreateOrderResult
  error?: string
}

export async function submitOrder(
  payload: CreateOrderPayload,
): Promise<CreateOrderResult> {
  if (!isSupabaseConfigured || !supabase) {
    throw new Error('Supabase belum dikonfigurasi. Isi file .env terlebih dahulu.')
  }

  const { data, error } = await supabase.functions.invoke<CreateOrderResponse>(
    'create-order',
    {
      body: payload,
    },
  )

  if (error) {
    throw new Error(
      await extractEdgeFunctionError(error, 'Gagal mengirim pesanan ke server.'),
    )
  }

  if (!data?.order) {
    throw new Error(data?.error || 'Respon pembuatan pesanan tidak valid.')
  }

  return data.order
}
