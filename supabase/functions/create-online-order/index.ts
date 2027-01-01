import { adminClient } from '../_shared/supabase.ts'
import {
  createQrisCharge,
  expiryMinutes,
  isMockMode,
  type MidtransItemDetail,
} from '../_shared/midtrans.ts'
import { errorMessage, getCorsHeaders, json, preflight } from '../_shared/http.ts'
import { enforceRateLimit } from '../_shared/rateLimit.ts'
import { sendNewOrderPush } from '../_shared/fcm.ts'

/**
 * POST /functions/v1/create-online-order
 *
 * Membuat pesanan web pelanggan secara server-side (CASH maupun QRIS):
 *   1. Rate limit per IP + validasi payload & hitung ulang harga dari tabel menus/menu_toppings.
 *   2. Simpan orders + order_items secara atomik lewat RPC `create_online_order`.
 *   3. Khusus QRIS: minta QR ke Midtrans (atau mode demo), simpan qr_string.
 *
 * Response: { order: { ..., tracking_token }, payment: QrisPayment | null }.
 */

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const TICKET_RE = /^[A-Za-z0-9-]{6,20}$/
const VARIANTS: Record<string, number> = { reguler: 0, jumbo: 5000 }

interface RawItem {
  menu_id?: unknown
  quantity?: unknown
  note?: unknown
  variant_id?: unknown
  topping_ids?: unknown
}

interface CreateOrderPayload {
  ticket_code?: unknown
  location_id?: unknown
  order_type?: unknown
  payment_method?: unknown
  customer_name?: unknown
  customer_whatsapp?: unknown
  delivery_address?: unknown
  delivery_lat?: unknown
  delivery_lng?: unknown
  items?: unknown
}

interface MenuRow {
  id: string
  name: string
  price: number
  is_available: boolean
  is_deleted: boolean
}

interface ToppingRow {
  id: string
  menu_id: string
  topping_name: string
  extra_price: number
  is_available: boolean
}

interface StoreSettingsRow {
  id: number
  delivery_base_fee: number
  delivery_fee_per_km: number
  delivery_distance_multiplier: number
  delivery_max_km: number
  payment_gateway_enabled: boolean
  qr_image_url: string | null
}

interface LocationRow {
  id: string
  is_open: boolean
  open_time: string
  close_time: string
}

interface CreatedOrderRpcRow {
  id: string
  ticket_code: string
  tracking_token: string
}

class BadRequest extends Error {
  status: number
  code?: string

  constructor(message: string, status = 400, code?: string) {
    super(message)
    this.status = status
    this.code = code
  }
}

function text(value: unknown, maxLength: number): string {
  return typeof value === 'string' ? value.trim().slice(0, maxLength) : ''
}

function uuid(value: unknown, field: string): string {
  const parsed = text(value, 60)
  if (!UUID_RE.test(parsed)) throw new BadRequest(`${field} tidak valid.`)
  return parsed
}

function phoneDigits(value: string): string {
  return value.replace(/\D/g, '')
}

function toInt(value: unknown, field: string): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    throw new BadRequest(`${field} harus berupa angka.`)
  }
  return Math.round(value)
}

function parseClockToMinutes(clock: string): number | null {
  const match = /^(\d{1,2}):(\d{2})(?::\d{2}(?:\.\d+)?)?$/.exec(clock)
  if (!match) return null

  const hour = Number(match[1])
  const minute = Number(match[2])
  if (hour > 23 || minute > 59) return null
  return hour * 60 + minute
}

function isLocationOpen(location: LocationRow, now: Date): boolean {
  if (!location.is_open) return false

  const open = parseClockToMinutes(location.open_time)
  const close = parseClockToMinutes(location.close_time)
  if (open === null || close === null || open === close) return false

  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Jakarta',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(now)
  const hour = Number(parts.find((part) => part.type === 'hour')?.value)
  const minute = Number(parts.find((part) => part.type === 'minute')?.value)
  const current = hour * 60 + minute

  return close > open
    ? current >= open && current < close
    : current >= open || current < close
}

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') {
    return json({ error: 'Gunakan metode POST.' }, 405, req)
  }

  try {
    const db = adminClient()
    const rateLimited = await enforceRateLimit(db, req, {
      endpoint: 'create-online-order',
      maxRequests: 10,
      windowSeconds: 60,
    })
    if (rateLimited) return rateLimited

    const payload = (await req.json().catch(() => ({}))) as CreateOrderPayload

    // ---------- Validasi dasar (tanpa memotong ticket_code sebelum dicek) ----------
    const ticketCode =
      typeof payload.ticket_code === 'string' ? payload.ticket_code.trim() : ''
    if (!TICKET_RE.test(ticketCode)) {
      throw new BadRequest('ticket_code tidak valid (6–20 karakter alfanumerik/tanda hubung).')
    }

    const locationSelector = text(payload.location_id, 80)
    if (!locationSelector) throw new BadRequest('location_id wajib diisi.')

    const orderType = text(payload.order_type, 20).toUpperCase()
    if (orderType !== 'DELIVERY' && orderType !== 'PICKUP') {
      throw new BadRequest('order_type harus DELIVERY atau PICKUP.')
    }

    const paymentMethod = text(payload.payment_method, 10).toUpperCase() || 'QRIS'
    if (paymentMethod !== 'CASH' && paymentMethod !== 'QRIS') {
      throw new BadRequest('payment_method harus CASH atau QRIS.')
    }

    const customerName = text(payload.customer_name, 100)
    if (customerName.length < 2) {
      throw new BadRequest('Nama penerima wajib diisi (minimal 2 karakter).')
    }

    const customerWhatsapp = text(payload.customer_whatsapp, 25)
    const digits = phoneDigits(customerWhatsapp)
    if (digits.length < 9 || digits.length > 15) {
      throw new BadRequest('Nomor WhatsApp tidak valid (9–15 digit).')
    }

    const deliveryAddress = text(payload.delivery_address, 500)
    if (orderType === 'DELIVERY' && deliveryAddress.length < 5) {
      throw new BadRequest('Alamat / patokan pengantaran wajib diisi.')
    }

    const rawItems = Array.isArray(payload.items) ? (payload.items as RawItem[]) : []
    if (rawItems.length === 0) throw new BadRequest('Keranjang tidak boleh kosong.')
    if (rawItems.length > 50) throw new BadRequest('Maksimal 50 item per pesanan.')

    // ---------- Validasi lokasi (terima UUID atau slug QR) ----------
    let locationQuery = db
      .from('locations')
      .select('id, is_open, open_time, close_time')
    if (UUID_RE.test(locationSelector)) {
      locationQuery = locationQuery.eq('id', locationSelector)
    } else if (/^[a-z0-9-]{2,80}$/i.test(locationSelector)) {
      locationQuery = locationQuery.eq('slug', locationSelector)
    } else {
      throw new BadRequest('location_id tidak valid.')
    }

    const { data: location, error: locationError } =
      await locationQuery.maybeSingle()
    if (locationError) throw locationError
    if (!location) throw new BadRequest('Gerai tidak ditemukan.')
    const locationRow = location as LocationRow
    const locationId = String(locationRow.id)
    const isPreorder = !isLocationOpen(locationRow, new Date())

    // ---------- Validasi menu & topping ----------
    const normalizedItems = rawItems.map((item, index) => {
      const menuId = uuid(item.menu_id, `items[${index}].menu_id`)
      const quantity = toInt(item.quantity, `items[${index}].quantity`)
      if (quantity < 1 || quantity > 99) {
        throw new BadRequest(`Jumlah item ke-${index + 1} harus 1–99.`)
      }

      const variantId = text(item.variant_id, 10) || 'reguler'
      if (!(variantId in VARIANTS)) {
        throw new BadRequest(`Varian item ke-${index + 1} tidak dikenal.`)
      }

      const toppingIds = Array.isArray(item.topping_ids)
        ? item.topping_ids.map((id, toppingIndex) =>
            uuid(id, `items[${index}].topping_ids[${toppingIndex}]`),
          )
        : []
      if (toppingIds.length > 20) {
        throw new BadRequest(`Topping item ke-${index + 1} terlalu banyak.`)
      }

      return {
        menuId,
        quantity,
        variantId,
        toppingIds: Array.from(new Set(toppingIds)),
        note: text(item.note, 140),
      }
    })

    const menuIds = Array.from(new Set(normalizedItems.map((item) => item.menuId)))
    const { data: menuRows, error: menuError } = await db
      .from('menus')
      .select('id, name, price, is_available, is_deleted')
      .in('id', menuIds)
    if (menuError) throw menuError

    const menuMap = new Map<string, MenuRow>(
      ((menuRows ?? []) as MenuRow[]).map((menu) => [menu.id, menu]),
    )

    const { data: toppingRows, error: toppingError } = await db
      .from('menu_toppings')
      .select('id, menu_id, topping_name, extra_price, is_available')
      .in('menu_id', menuIds)
    if (toppingError) throw toppingError

    const toppingMap = new Map<string, ToppingRow>(
      ((toppingRows ?? []) as ToppingRow[]).map((topping) => [topping.id, topping]),
    )

    const orderItems: Array<{
      menu_id: string
      menu_name: string
      selected_toppings: string[]
      quantity: number
      unit_price: number
      subtotal: number
      item_note: string | null
    }> = []

    for (const item of normalizedItems) {
      const menu = menuMap.get(item.menuId)
      if (!menu || menu.is_deleted || !menu.is_available) {
        throw new BadRequest(
          'Menu ini tidak tersedia lagi, harap pilih menu lainnya.',
          409,
        )
      }

      const chosenToppings: ToppingRow[] = []
      for (const toppingId of item.toppingIds) {
        const topping = toppingMap.get(toppingId)
        if (!topping || topping.menu_id !== item.menuId) {
          throw new BadRequest(`Topping untuk menu "${menu.name}" tidak valid.`)
        }
        if (!topping.is_available) {
          throw new BadRequest(
            `Topping "${topping.topping_name}" sedang habis.`,
            409,
          )
        }
        chosenToppings.push(topping)
      }

      const variantExtra = VARIANTS[item.variantId] ?? 0
      const unitPrice =
        Math.round(Number(menu.price)) +
        variantExtra +
        chosenToppings.reduce(
          (sum, topping) => sum + Math.round(Number(topping.extra_price)),
          0,
        )

      orderItems.push({
        menu_id: item.menuId,
        menu_name: item.variantId === 'jumbo' ? `${menu.name} (Jumbo)` : menu.name,
        selected_toppings: chosenToppings.map((topping) => topping.topping_name),
        quantity: item.quantity,
        unit_price: unitPrice,
        subtotal: unitPrice * item.quantity,
        item_note: item.note || null,
      })
    }

    // ---------- Ongkir dihitung server (per kilometer dari store_settings) ----------
    function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
      const toRad = (deg: number) => (deg * Math.PI) / 180
      const earthRadiusKm = 6371
      const dLat = toRad(lat2 - lat1)
      const dLng = toRad(lng2 - lng1)
      const a =
        Math.sin(dLat / 2) ** 2 +
        Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2
      return 2 * earthRadiusKm * Math.asin(Math.sqrt(a))
    }

    let shippingFee = 0
    let shippingName = 'Ongkos Kirim'
    const rawLat = payload.delivery_lat
    const rawLng = payload.delivery_lng
    const deliveryLat =
      typeof rawLat === 'number' && Number.isFinite(rawLat) ? rawLat : null
    const deliveryLng =
      typeof rawLng === 'number' && Number.isFinite(rawLng) ? rawLng : null

    // ---------- Ambil pengaturan toko (ongkir + status payment gateway) ----------
    const { data: storeSettings, error: storeSettingsError } = await db
      .from('store_settings')
      .select('delivery_base_fee, delivery_fee_per_km, delivery_distance_multiplier, delivery_max_km, payment_gateway_enabled, qr_image_url')
      .eq('id', 1)
      .maybeSingle()
    if (storeSettingsError) throw storeSettingsError
    const ss = storeSettings as StoreSettingsRow | null
    if (!ss) throw new BadRequest('Pengaturan toko tidak ditemukan.')

    if (orderType === 'DELIVERY') {
      if (
        deliveryLat !== null &&
        (deliveryLat < -90 || deliveryLat > 90)
      ) {
        throw new BadRequest('delivery_lat tidak valid.')
      }
      if (
        deliveryLng !== null &&
        (deliveryLng < -180 || deliveryLng > 180)
      ) {
        throw new BadRequest('delivery_lng tidak valid.')
      }
      if (deliveryLat === null || deliveryLng === null) {
        throw new BadRequest('Koordinat pengantaran wajib diisi untuk dihitung ongkir.')
      }

       const { data: loc, error: locError } = await db
        .from('locations')
        .select('latitude, longitude')
        .eq('is_deleted', false)
        .not('latitude', 'is', null)
        .not('longitude', 'is', null)
        .order('created_at', { ascending: false })
        .limit(1)
        .maybeSingle()
      if (locError) throw locError
      if (!loc) throw new BadRequest('Koordinat lapak belum diatur admin.', 409)

      const storeLat = Number(loc.latitude)
      const storeLng = Number(loc.longitude)

      const distanceKm = haversineKm(storeLat, storeLng, deliveryLat, deliveryLng) * Number(ss.delivery_distance_multiplier)
      if (distanceKm > Number(ss.delivery_max_km)) {
        throw new BadRequest(
          `Jarak ${distanceKm.toFixed(1)} km melebihi batas pengantaran ${Number(ss.delivery_max_km).toFixed(1)} km.`,
          409,
        )
      }

      if (distanceKm <= 1.0) {
        shippingFee = Number(ss.delivery_base_fee)
      } else {
        shippingFee =
          Number(ss.delivery_base_fee) +
          (Math.ceil(distanceKm) - 1) * Number(ss.delivery_fee_per_km)
      }
      shippingName = `Ongkir ${distanceKm.toFixed(1)} km`
    }

    const subtotal = orderItems.reduce((sum, item) => sum + item.subtotal, 0)
    const total = subtotal + shippingFee
    if (total < 1) throw new BadRequest('Total pembayaran tidak valid.')

    // ---------- Simpan order + item secara atomik via RPC ----------
    const gatewayEnabled = ss.payment_gateway_enabled === true
    const isQris = paymentMethod === 'QRIS' && gatewayEnabled
    const gatewayOrderId = isQris
      ? `LJ-${ticketCode.replace(/[^A-Za-z0-9]/g, '')}-${Date.now()}`.slice(0, 50)
      : null

    const { data: createdOrderRaw, error: orderError } = await db.rpc(
      'create_online_order',
      {
        payload: {
          ticket_code: ticketCode,
          location_id: locationId,
          order_source: 'WEB_QR',
          order_type: orderType,
          customer_name: customerName,
          customer_whatsapp: customerWhatsapp,
          delivery_address: orderType === 'DELIVERY' ? deliveryAddress : null,
          delivery_lat: orderType === 'DELIVERY' ? deliveryLat : null,
          delivery_lng: orderType === 'DELIVERY' ? deliveryLng : null,
          distance_km: orderType === 'DELIVERY' ? Math.round(distanceKm * 100) / 100 : null,
          estimated_minutes:
              orderType === 'DELIVERY'
                  ? Math.max(10, Math.ceil(distanceKm * 5))
                  : null,
          shipping_fee: shippingFee,
          payment_method: paymentMethod,
           payment_status: 'PENDING',
           order_status: 'MENUNGGU_KONFIRMASI',
           is_preorder: isPreorder,
           subtotal_amount: subtotal,
          pb1_amount: 0,
          total_amount: total,
          payment_gateway: isQris ? (isMockMode() ? 'MOCK' : 'MIDTRANS') : null,
          gateway_order_id: gatewayOrderId,
          gateway_status: isQris ? 'creating' : null,
          items: orderItems,
        },
      },
    )

    if (orderError || !createdOrderRaw) {
      if (orderError?.code === '23505') {
        throw new BadRequest(
          'Kode pesanan sudah dipakai. Memuat kode baru dan coba lagi.',
          409,
          '23505',
        )
      }
      if (orderError?.code === '22001') {
        throw new BadRequest(
          'Data pesanan melebihi batas panjang karakter yang diizinkan.',
          400,
          '22001',
        )
      }
      throw orderError ?? new Error('Gagal menyimpan pesanan.')
    }

    const createdOrder = createdOrderRaw as CreatedOrderRpcRow

    // Push notification FCM ke admin/kasir (best-effort): kegagalan FCM tidak
    // boleh menggagalkan pesanan yang sudah tersimpan di `orders`.
    try {
      await sendNewOrderPush({
        db,
        orderId: createdOrder.id,
        ticketCode: createdOrder.ticket_code,
        customerName,
        totalAmount: total,
      })
    } catch (pushError) {
      console.error('create-online-order push failed', errorMessage(pushError))
    }

    // Pesanan tunai atau QRIS manual (gateway nonaktif) selesai di sini.
    if (!isQris) {
       return json(
          {
            order: {
              id: createdOrder.id,
              ticket_code: createdOrder.ticket_code,
              tracking_token: createdOrder.tracking_token,
              payment_method: paymentMethod,
               payment_status: 'PENDING',
               is_preorder: isPreorder,
               subtotal_amount: subtotal,
              pb1_amount: 0,
              shipping_fee: shippingFee,
              total_amount: total,
            },
            payment: null,
            payment_mode: paymentMethod === 'QRIS' ? 'manual_qris' : 'cash',
            static_qris_url: ss.qr_image_url ?? null,
            qr_image_url: ss.qr_image_url ?? null,
          },
          200,
          req,
        )
    }

    // ---------- Buat QRIS ----------
    if (!gatewayOrderId) throw new Error('gateway_order_id tidak terbentuk.')
    const midtransItems: MidtransItemDetail[] = [
      ...orderItems.map((item) => ({
        id: item.menu_id,
        name: item.menu_name,
        price: item.unit_price,
        quantity: item.quantity,
      })),
      ...(shippingFee > 0
        ? [{ id: 'SHIPPING', name: shippingName, price: shippingFee, quantity: 1 }]
        : []),
    ]

    let charge
    try {
      charge = await createQrisCharge({
        orderId: gatewayOrderId,
        grossAmount: total,
        customerName,
        customerPhone: customerWhatsapp,
        items: midtransItems,
        expiryMinutes: expiryMinutes(),
      })
    } catch (caught) {
      const message = errorMessage(caught)
      await db
        .from('orders')
        .update({
          payment_status: 'FAILED',
          gateway_status: 'charging_failed',
          gateway_payload: { error: message },
        })
        .eq('id', createdOrder.id)
      console.error('create-online-order charge failed', message)
      return json(
        {
          error: 'Gagal membuat kode QRIS. Silakan coba lagi.',
          detail: message,
        },
        502,
        req,
      )
    }

    const { error: updateError } = await db
      .from('orders')
      .update({
        payment_gateway: charge.provider,
        gateway_transaction_id: charge.transactionId,
        gateway_status: charge.gatewayStatus,
        qr_string: charge.qrString,
        qr_url: charge.qrUrl,
        payment_expires_at: charge.expiresAt,
        gateway_payload: charge.raw,
      })
      .eq('id', createdOrder.id)

    if (updateError) {
      console.error('create-online-order update failed', updateError.message)
      throw updateError
    }

    return json(
      {
        order: {
          id: createdOrder.id,
          ticket_code: createdOrder.ticket_code,
          tracking_token: createdOrder.tracking_token,
          payment_method: 'QRIS',
           payment_status: 'PENDING',
           is_preorder: isPreorder,
           subtotal_amount: subtotal,
          pb1_amount: 0,
          shipping_fee: shippingFee,
          total_amount: total,
        },
        payment: {
          provider: charge.provider,
          qr_string: charge.qrString,
          qr_url: charge.qrUrl,
          expires_at: charge.expiresAt,
          mock: charge.provider === 'MOCK',
        },
      },
      200,
      req,
    )
  } catch (caught) {
    if (caught instanceof BadRequest) {
      return json(
        { error: caught.message, ...(caught.code ? { code: caught.code } : {}) },
        caught.status,
        req,
      )
    }
    const pgError = caught as { code?: string } | null
    if (pgError?.code === '22001') {
      return json(
        { error: 'Data melebihi batas panjang karakter yang diizinkan.', code: '22001' },
        400,
        req,
      )
    }
    console.error('create-online-order error', errorMessage(caught))
    return json(
      { error: 'Terjadi kesalahan saat membuat pesanan.' },
      500,
      req,
    )
  }
})
