import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

const PB1_RATE = 0.1
const VARIANT_EXTRA: Record<string, number> = {
  reguler: 0,
  jumbo: 5000,
}
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

interface RequestItem {
  menuId?: unknown
  variantId?: unknown
  toppingIds?: unknown
  quantity?: unknown
  note?: unknown
}

interface RequestBody {
  idempotencyKey?: unknown
  ticketCode?: unknown
  locationId?: unknown
  orderType?: unknown
  paymentMethod?: unknown
  customerName?: unknown
  customerWhatsapp?: unknown
  deliveryAddress?: unknown
  deliveryDetail?: unknown
  deliveryLat?: unknown
  deliveryLng?: unknown
  shippingRateId?: unknown
  items?: unknown
}

function jsonResponse(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  })
}

function toMoneyInt(value: number): number {
  if (!Number.isFinite(value) || value < 0) return 0
  return Math.round(value)
}

function isValidCoordinate(lat: unknown, lng: unknown): boolean {
  if (lat === null && lng === null) return true
  if (typeof lat !== 'number' || typeof lng !== 'number') return false
  return (
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180
  )
}

async function computeSha256Hex(payload: unknown): Promise<string> {
  const bytes = new TextEncoder().encode(JSON.stringify(payload))
  const digest = await crypto.subtle.digest('SHA-256', bytes)
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('')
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

  let body: RequestBody
  try {
    body = (await req.json()) as RequestBody
  } catch {
    return jsonResponse({ error: 'Format JSON tidak valid.' }, 400)
  }

  const idempotencyKey =
    typeof body.idempotencyKey === 'string' ? body.idempotencyKey.trim() : ''
  if (idempotencyKey.length < 8 || idempotencyKey.length > 128) {
    return jsonResponse({ error: 'Idempotency key tidak valid.' }, 400)
  }

  const locationSelector = typeof body.locationId === 'string' ? body.locationId.trim() : ''
  const orderType = body.orderType === 'DELIVERY' || body.orderType === 'PICKUP'
    ? body.orderType
    : null
  const paymentMethod = body.paymentMethod === 'CASH' || body.paymentMethod === 'QRIS'
    ? body.paymentMethod
    : null
  const customerName = typeof body.customerName === 'string' ? body.customerName.trim() : ''
  const customerWhatsapp = typeof body.customerWhatsapp === 'string' ? body.customerWhatsapp.trim() : ''
  const deliveryAddress = typeof body.deliveryAddress === 'string' ? body.deliveryAddress.trim() : ''
  const deliveryDetail = typeof body.deliveryDetail === 'string' ? body.deliveryDetail.trim() : ''
  const shippingRateId = typeof body.shippingRateId === 'string' ? body.shippingRateId.trim() : ''
  const ticketCode =
    typeof body.ticketCode === 'string' && body.ticketCode.trim()
      ? body.ticketCode.trim().slice(0, 20)
      : `TKT-${crypto.randomUUID().replaceAll('-', '').slice(0, 12).toUpperCase()}`

  if (!locationSelector) {
    return jsonResponse({ error: 'Lokasi gerai wajib dipilih.' }, 400)
  }
  if (!orderType) {
    return jsonResponse({ error: 'Metode pemenuhan tidak valid.' }, 400)
  }
  if (!paymentMethod) {
    return jsonResponse({ error: 'Metode pembayaran tidak valid.' }, 400)
  }
  if (!customerName || customerName.length > 100) {
    return jsonResponse({ error: 'Nama penerima wajib diisi (maksimal 100 karakter).' }, 400)
  }

  const waDigits = customerWhatsapp.replace(/\D/g, '')
  if (waDigits.length < 9 || waDigits.length > 15) {
    return jsonResponse({ error: 'Nomor WhatsApp harus 9–15 digit.' }, 400)
  }

  if (orderType === 'DELIVERY' && !deliveryAddress) {
    return jsonResponse({ error: 'Alamat pengantaran wajib diisi.' }, 400)
  }

  const deliveryLat =
    orderType === 'DELIVERY' && typeof body.deliveryLat === 'number'
      ? body.deliveryLat
      : null
  const deliveryLng =
    orderType === 'DELIVERY' && typeof body.deliveryLng === 'number'
      ? body.deliveryLng
      : null

  if (!isValidCoordinate(deliveryLat, deliveryLng)) {
    return jsonResponse({ error: 'Koordinat lokasi tidak valid.' }, 400)
  }

  if (!Array.isArray(body.items) || body.items.length === 0) {
    return jsonResponse({ error: 'Keranjang pesanan tidak boleh kosong.' }, 400)
  }

  const rawItems = body.items as RequestItem[]
  const menuIds = new Set<string>()
  const toppingIds = new Set<string>()

  for (const item of rawItems) {
    if (typeof item.menuId !== 'string' || !UUID_PATTERN.test(item.menuId)) {
      return jsonResponse({ error: 'Identitas menu tidak valid.' }, 400)
    }
    const qty = Number(item.quantity)
    if (!Number.isInteger(qty) || qty <= 0 || qty > 100) {
      return jsonResponse({ error: 'Kuantitas item harus berupa bilangan bulat 1–100.' }, 400)
    }
    menuIds.add(item.menuId)

    if (Array.isArray(item.toppingIds)) {
      for (const tId of item.toppingIds) {
        if (typeof tId !== 'string' || !UUID_PATTERN.test(tId)) {
          return jsonResponse({ error: 'Identitas topping tidak valid.' }, 400)
        }
        toppingIds.add(tId)
      }
    }
  }

  const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  })

  // 1. Validasi lokasi gerai
  const locColumn = UUID_PATTERN.test(locationSelector) ? 'id' : 'slug'
  const { data: locationRow, error: locError } = await supabaseAdmin
    .from('locations')
    .select('id, is_open')
    .eq(locColumn, locationSelector)
    .maybeSingle()

  if (locError || !locationRow) {
    return jsonResponse({ error: 'Lokasi gerai tidak ditemukan.' }, 400)
  }
  if (!locationRow.is_open) {
    return jsonResponse({ error: 'Gerai sedang tutup saat ini.' }, 400)
  }

  // 2. Validasi ongkir untuk DELIVERY
  let shippingFee = 0
  if (orderType === 'DELIVERY') {
    if (!UUID_PATTERN.test(shippingRateId)) {
      return jsonResponse({ error: 'Zona ongkos kirim wajib dipilih.' }, 400)
    }
    const { data: rateRow, error: rateError } = await supabaseAdmin
      .from('shipping_rates')
      .select('id, fee, is_active')
      .eq('id', shippingRateId)
      .maybeSingle()

    if (rateError || !rateRow || !rateRow.is_active) {
      return jsonResponse({ error: 'Zona ongkos kirim tidak tersedia atau nonaktif.' }, 400)
    }
    shippingFee = toMoneyInt(Number(rateRow.fee))
  }

  // 3. Validasi menu dan topping terbaru dari database
  const { data: menuRows, error: menuError } = await supabaseAdmin
    .from('menus')
    .select('id, name, price, is_available')
    .in('id', [...menuIds])

  if (menuError) {
    return jsonResponse({ error: 'Gagal memvalidasi menu.' }, 500)
  }

  const menuMap = new Map((menuRows ?? []).map((row) => [row.id as string, row]))

  const toppingMap = new Map<
    string,
    { id: string; menu_id: string; topping_name: string; extra_price: number; is_available: boolean }
  >()
  if (toppingIds.size > 0) {
    const { data: toppingRows, error: toppingError } = await supabaseAdmin
      .from('menu_toppings')
      .select('id, menu_id, topping_name, extra_price, is_available')
      .in('id', [...toppingIds])

    if (toppingError) {
      return jsonResponse({ error: 'Gagal memvalidasi topping.' }, 500)
    }

    for (const row of toppingRows ?? []) {
      toppingMap.set(row.id as string, {
        id: row.id as string,
        menu_id: row.menu_id as string,
        topping_name: row.topping_name as string,
        extra_price: Number(row.extra_price),
        is_available: Boolean(row.is_available),
      })
    }
  }

  // 4. Hitung ulang harga & susun item pesanan
  let subtotalAmount = 0
  const validatedItems: Array<{
    menu_id: string
    menu_name: string
    selected_toppings: string[]
    quantity: number
    unit_price: number
    subtotal: number
    item_note: string | null
  }> = []

  for (const item of rawItems) {
    const menu = menuMap.get(item.menuId as string)
    if (!menu || !menu.is_available) {
      return jsonResponse(
        { error: `Menu "${menu?.name ?? item.menuId}" sedang habis atau tidak tersedia.` },
        409,
      )
    }

    const variantId = item.variantId === 'jumbo' ? 'jumbo' : 'reguler'
    const variantExtra = VARIANT_EXTRA[variantId] ?? 0
    const chosenToppingIds = Array.isArray(item.toppingIds)
      ? [...new Set(item.toppingIds as string[])]
      : []

    let toppingTotal = 0
    const selectedToppingNames: string[] = []

    for (const tId of chosenToppingIds) {
      const topping = toppingMap.get(tId)
      if (!topping || topping.menu_id !== menu.id || !topping.is_available) {
        return jsonResponse(
          {
            error: `Topping "${topping?.topping_name ?? tId}" pada menu "${menu.name}" sedang habis.`,
          },
          409,
        )
      }
      toppingTotal += toMoneyInt(topping.extra_price)
      selectedToppingNames.push(topping.topping_name)
    }

    const quantity = Number(item.quantity)
    const unitPrice = toMoneyInt(Number(menu.price)) + variantExtra + toppingTotal
    const lineSubtotal = unitPrice * quantity
    subtotalAmount += lineSubtotal

    validatedItems.push({
      menu_id: menu.id as string,
      menu_name: variantExtra > 0 ? `${menu.name} (Jumbo)` : (menu.name as string),
      selected_toppings: selectedToppingNames,
      quantity,
      unit_price: unitPrice,
      subtotal: lineSubtotal,
      item_note: typeof item.note === 'string' && item.note.trim() ? item.note.trim().slice(0, 140) : null,
    })
  }

  const pb1Amount = Math.round(subtotalAmount * PB1_RATE)
  const totalAmount = subtotalAmount + pb1Amount + shippingFee
  const combinedAddress =
    orderType === 'DELIVERY'
      ? deliveryDetail
        ? `${deliveryAddress} (${deliveryDetail})`
        : deliveryAddress
      : null

  const requestFingerprint = await computeSha256Hex({
    locationId: locationRow.id,
    orderType,
    paymentMethod,
    customerName,
    waDigits,
    combinedAddress,
    deliveryLat,
    deliveryLng,
    shippingRateId: orderType === 'DELIVERY' ? shippingRateId : null,
    items: rawItems.map((item) => ({
      menuId: item.menuId,
      variantId: item.variantId === 'jumbo' ? 'jumbo' : 'reguler',
      toppingIds: Array.isArray(item.toppingIds) ? [...new Set(item.toppingIds)].sort() : [],
      quantity: Number(item.quantity),
      note: typeof item.note === 'string' ? item.note.trim() : '',
    })),
  })

  // 5. Simpan secara atomik & idempoten via RPC create_order_idempotent
  const { data: createdRows, error: rpcError } = await supabaseAdmin.rpc(
    'create_order_idempotent',
    {
      p_idempotency_key: idempotencyKey,
      p_request_fingerprint: requestFingerprint,
      p_ticket_code: ticketCode,
      p_location_id: locationRow.id,
      p_order_source: 'WEB_QR',
      p_order_type: orderType,
      p_customer_name: customerName,
      p_customer_whatsapp: customerWhatsapp,
      p_delivery_address: combinedAddress,
      p_delivery_lat: deliveryLat,
      p_delivery_lng: deliveryLng,
      p_shipping_fee: shippingFee,
      p_payment_method: paymentMethod,
      p_subtotal_amount: subtotalAmount,
      p_pb1_amount: pb1Amount,
      p_total_amount: totalAmount,
      p_items: validatedItems,
    },
  )

  if (rpcError) {
    console.error('create_order_idempotent failed:', rpcError)
    if (rpcError.message?.includes('IDEMPOTENCY_CONFLICT')) {
      return jsonResponse(
        { error: 'Idempotency key sudah digunakan untuk pesanan yang berbeda.' },
        409,
      )
    }
    if (rpcError.code === '23505') {
      return jsonResponse(
        { error: 'Pesanan dengan kode tiket ini sudah tercatat.' },
        409,
      )
    }
    return jsonResponse(
      { error: 'Gagal menyimpan pesanan. Silakan coba lagi.' },
      500,
    )
  }

  if (!Array.isArray(createdRows) || createdRows.length === 0) {
    return jsonResponse(
      { error: 'Gagal menyimpan pesanan. Silakan coba lagi.' },
      500,
    )
  }

  const orderRow = createdRows[0] as { idempotent_replay?: boolean }
  const status = orderRow.idempotent_replay ? 200 : 201
  return jsonResponse(
    { order: orderRow, idempotentReplay: Boolean(orderRow.idempotent_replay) },
    status,
  )
})
