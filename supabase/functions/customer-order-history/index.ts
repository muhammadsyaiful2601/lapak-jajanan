import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

interface OrderHistoryBody {
  customerWhatsapp?: unknown
  page?: unknown
  pageSize?: unknown
}

function jsonResponse(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  })
}

function buildWhatsappVariants(raw: string): string[] {
  const digits = raw.replace(/\D/g, '')
  const local = digits.startsWith('62') ? `0${digits.slice(2)}` : digits
  const intl = local.startsWith('0') ? `62${local.slice(1)}` : digits
  return [...new Set([raw.trim(), digits, local, intl, `+${intl}`].filter(Boolean))]
}

function getClientIp(req: Request): string {
  const forwarded = req.headers.get('x-forwarded-for')
  if (forwarded) return forwarded.split(',')[0]?.trim() || 'unknown'
  return req.headers.get('cf-connecting-ip') ?? 'unknown'
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS })
  }

  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Metode tidak diizinkan.' }, 405)
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse({ error: 'Konfigurasi server Supabase belum lengkap.' }, 500)
  }

  let body: OrderHistoryBody
  try {
    body = (await req.json()) as OrderHistoryBody
  } catch {
    return jsonResponse({ error: 'Format JSON tidak valid.' }, 400)
  }

  const customerWhatsapp =
    typeof body.customerWhatsapp === 'string' ? body.customerWhatsapp.trim() : ''
  const waDigits = customerWhatsapp.replace(/\D/g, '')
  if (waDigits.length < 9 || waDigits.length > 15) {
    return jsonResponse({ error: 'Nomor WhatsApp harus 9–15 digit.' }, 400)
  }

  const page = Number.isInteger(Number(body.page)) && Number(body.page) >= 1
    ? Number(body.page)
    : 1
  const rawPageSize = Number(body.pageSize ?? 10)
  const pageSize = Number.isInteger(rawPageSize)
    ? Math.min(20, Math.max(1, rawPageSize))
    : 10

  const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  })

  // Rate limit per IP untuk mencegah enumerasi nomor WhatsApp.
  const { data: allowed, error: rateError } = await supabaseAdmin.rpc('check_rate_limit', {
    p_scope: 'order_history',
    p_identifier: getClientIp(req),
    p_max_attempts: 20,
    p_window_seconds: 60,
  })

  if (rateError) {
    console.error('check_rate_limit failed:', rateError)
    return jsonResponse({ error: 'Layanan riwayat sedang sibuk. Coba lagi nanti.' }, 500)
  }
  if (!allowed) {
    return jsonResponse(
      { error: 'Terlalu banyak permintaan. Silakan tunggu 1 menit sebelum mencoba lagi.' },
      429,
    )
  }

  const variants = buildWhatsappVariants(customerWhatsapp)
  const from = (page - 1) * pageSize
  const to = from + pageSize - 1

  const { data: orderRows, error: ordersError, count } = await supabaseAdmin
    .from('orders')
    .select(
      'id, ticket_code, order_type, customer_name, delivery_address, shipping_fee, payment_method, payment_status, order_status, subtotal_amount, pb1_amount, total_amount, created_at',
      { count: 'exact' },
    )
    .in('customer_whatsapp', variants)
    .order('created_at', { ascending: false })
    .range(from, to)

  if (ordersError) {
    console.error('order-history query failed:', ordersError)
    return jsonResponse({ error: 'Gagal memuat riwayat pesanan.' }, 500)
  }

  const orders = orderRows ?? []
  const orderIds = orders.map((row) => row.id as string)
  const itemsByOrder: Record<
    string,
    Array<{ menu_name: string; quantity: number; subtotal: number }>
  > = {}

  if (orderIds.length > 0) {
    const { data: itemRows, error: itemsError } = await supabaseAdmin
      .from('order_items')
      .select('order_id, menu_name, quantity, subtotal')
      .in('order_id', orderIds)

    if (itemsError) {
      console.error('order-history items query failed:', itemsError)
      return jsonResponse({ error: 'Gagal memuat rincian item pesanan.' }, 500)
    }

    for (const row of itemRows ?? []) {
      const oid = row.order_id as string
      ;(itemsByOrder[oid] ??= []).push({
        menu_name: row.menu_name as string,
        quantity: Number(row.quantity),
        subtotal: Number(row.subtotal),
      })
    }
  }

  const total = count ?? 0
  return jsonResponse(
    {
      orders: orders.map((order) => ({
        ticket_code: order.ticket_code,
        order_type: order.order_type,
        customer_name: order.customer_name,
        delivery_address: order.delivery_address,
        shipping_fee: Number(order.shipping_fee),
        payment_method: order.payment_method,
        payment_status: order.payment_status,
        order_status: order.order_status,
        subtotal_amount: Number(order.subtotal_amount),
        pb1_amount: Number(order.pb1_amount ?? 0),
        total_amount: Number(order.total_amount),
        created_at: order.created_at,
        items: itemsByOrder[order.id as string] ?? [],
      })),
      pagination: {
        page,
        pageSize,
        total,
        hasMore: from + orders.length < total,
      },
    },
    200,
  )
})
