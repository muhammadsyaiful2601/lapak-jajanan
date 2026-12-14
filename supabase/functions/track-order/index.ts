import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

interface TrackOrderBody {
  ticketCode?: unknown
  customerWhatsapp?: unknown
}

function jsonResponse(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  })
}

function toCanonicalWaDigits(value: string): string {
  const digits = value.replace(/\D/g, '')
  if (digits.startsWith('62')) return `0${digits.slice(2)}`
  return digits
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

  let body: TrackOrderBody
  try {
    body = (await req.json()) as TrackOrderBody
  } catch {
    return jsonResponse({ error: 'Format JSON tidak valid.' }, 400)
  }

  const ticketCode =
    typeof body.ticketCode === 'string' ? body.ticketCode.trim().toUpperCase() : ''
  const customerWhatsapp =
    typeof body.customerWhatsapp === 'string' ? body.customerWhatsapp.trim() : ''

  if (!ticketCode || ticketCode.length > 20) {
    return jsonResponse({ error: 'Kode tiket wajib diisi.' }, 400)
  }

  const inputWaDigits = customerWhatsapp.replace(/\D/g, '')
  if (inputWaDigits.length < 9 || inputWaDigits.length > 15) {
    return jsonResponse({ error: 'Nomor WhatsApp harus 9–15 digit.' }, 400)
  }

  const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  })

  // Rate limit untuk mencegah enumerasi kode tiket.
  const identifier = `${getClientIp(req)}:${ticketCode}`
  const { data: allowed, error: rateError } = await supabaseAdmin.rpc('check_rate_limit', {
    p_scope: 'track_order',
    p_identifier: identifier,
    p_max_attempts: 20,
    p_window_seconds: 60,
  })

  if (rateError) {
    console.error('check_rate_limit failed:', rateError)
    return jsonResponse({ error: 'Layanan pelacakan sedang sibuk. Coba lagi nanti.' }, 500)
  }
  if (!allowed) {
    return jsonResponse(
      { error: 'Terlalu banyak percobaan. Silakan tunggu 1 menit sebelum mencoba lagi.' },
      429,
    )
  }

  const { data: order, error: orderError } = await supabaseAdmin
    .from('orders')
    .select(
      'id, ticket_code, order_type, customer_name, customer_whatsapp, delivery_address, shipping_fee, payment_method, payment_status, order_status, subtotal_amount, pb1_amount, total_amount, ojek_id, created_at, confirmed_at, processed_at, delivered_at, completed_at',
    )
    .eq('ticket_code', ticketCode)
    .maybeSingle()

  if (orderError) {
    console.error('track-order query failed:', orderError)
    return jsonResponse({ error: 'Gagal memuat status pesanan.' }, 500)
  }

  const storedWa = order?.customer_whatsapp
    ? toCanonicalWaDigits(order.customer_whatsapp as string)
    : ''
  const requestedWa = toCanonicalWaDigits(customerWhatsapp)

  if (!order || !storedWa || storedWa !== requestedWa) {
    return jsonResponse(
      { error: 'Pesanan tidak ditemukan atau nomor WhatsApp tidak sesuai.' },
      404,
    )
  }

  const { data: itemRows, error: itemsError } = await supabaseAdmin
    .from('order_items')
    .select('menu_name, quantity, unit_price, subtotal, selected_toppings, item_note')
    .eq('order_id', order.id)

  if (itemsError) {
    console.error('track-order items query failed:', itemsError)
    return jsonResponse({ error: 'Gagal memuat rincian pesanan.' }, 500)
  }

  let driver: { name: string; vehicle_plate: string | null; whatsapp_number: string } | null = null
  if (
    order.order_type === 'DELIVERY' &&
    order.ojek_id &&
    (order.order_status === 'DIANTAR' || order.order_status === 'SELESAI')
  ) {
    const { data: driverRow } = await supabaseAdmin
      .from('ojek_drivers')
      .select('name, vehicle_plate, whatsapp_number')
      .eq('id', order.ojek_id)
      .maybeSingle()

    if (driverRow) {
      driver = {
        name: driverRow.name as string,
        vehicle_plate: (driverRow.vehicle_plate as string | null) ?? null,
        whatsapp_number: driverRow.whatsapp_number as string,
      }
    }
  }

  return jsonResponse(
    {
      order: {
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
        confirmed_at: order.confirmed_at,
        processed_at: order.processed_at,
        delivered_at: order.delivered_at,
        completed_at: order.completed_at,
      },
      items: itemRows ?? [],
      driver,
    },
    200,
  )
})
