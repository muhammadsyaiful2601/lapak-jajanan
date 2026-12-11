import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'

/**
 * GET/POST /functions/v1/order-history
 *
 * Mencari riwayat pesanan berdasarkan nomor WhatsApp pelanggan melalui
 * service role agar tabel orders tetap tertutup untuk anon.
 */

interface HistoryPayload {
  whatsapp?: unknown
}

interface HistoryOrderRow {
  id: string
  ticket_code: string
  order_type: 'DELIVERY' | 'PICKUP'
  order_source: 'WEB_QR' | 'POS_WALKIN'
  customer_name: string
  customer_whatsapp: string | null
  delivery_address: string | null
  shipping_fee: number
  payment_method: 'CASH' | 'QRIS'
  payment_status: 'PENDING' | 'PAID' | 'EXPIRED' | 'FAILED' | 'REFUNDED'
  order_status: 'MENUNGGU_KONFIRMASI' | 'DIPROSES' | 'DIANTAR' | 'SELESAI'
  subtotal_amount: number
  pb1_amount: number
  total_amount: number
  created_at: string
  paid_at: string | null
  locations: { name: string } | Array<{ name: string }> | null
  ojek_drivers:
    | { name: string; vehicle_plate: string | null }
    | Array<{ name: string; vehicle_plate: string | null }>
    | null
}

interface HistoryItemRow {
  order_id: string
  menu_name: string
  quantity: number
  subtotal: number
}

function buildWhatsappCandidates(rawInput: string): string[] {
  const trimmed = rawInput.trim()
  const digits = trimmed.replace(/\D/g, '')
  const candidates = new Set<string>()
  if (trimmed) candidates.add(trimmed)
  if (digits) candidates.add(digits)

  if (digits.startsWith('0')) {
    const rest = digits.slice(1)
    if (rest) {
      candidates.add(`62${rest}`)
      candidates.add(`+62${rest}`)
    }
  } else if (digits.startsWith('62')) {
    const rest = digits.slice(2)
    candidates.add(`+${digits}`)
    if (rest) candidates.add(`0${rest}`)
  } else if (digits.startsWith('8')) {
    candidates.add(`0${digits}`)
    candidates.add(`62${digits}`)
    candidates.add(`+62${digits}`)
  }

  return Array.from(candidates)
}

function singleRelation<T>(value: T | T[] | null | undefined): T | null {
  if (!value) return null
  return Array.isArray(value) ? (value[0] ?? null) : value
}

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'GET' && req.method !== 'POST') {
    return json({ error: 'Gunakan metode GET atau POST.' }, 405)
  }

  try {
    let rawWhatsapp = ''
    if (req.method === 'GET') {
      rawWhatsapp = (new URL(req.url).searchParams.get('whatsapp') ?? '').trim()
    } else {
      const body = (await req.json().catch(() => ({}))) as HistoryPayload
      rawWhatsapp = typeof body.whatsapp === 'string' ? body.whatsapp.trim() : ''
    }

    const digits = rawWhatsapp.replace(/\D/g, '')
    if (digits.length < 9 || digits.length > 15) {
      return json(
        { error: 'Masukkan nomor WhatsApp yang valid (9–15 digit).' },
        400,
      )
    }

    const candidates = buildWhatsappCandidates(rawWhatsapp)
    const db = adminClient()
    const { data, error } = await db
      .from('orders')
      .select(
        [
          'id',
          'ticket_code',
          'order_type',
          'order_source',
          'customer_name',
          'customer_whatsapp',
          'delivery_address',
          'shipping_fee',
          'payment_method',
          'payment_status',
          'order_status',
          'subtotal_amount',
          'pb1_amount',
          'total_amount',
          'created_at',
          'paid_at',
          'locations(name)',
          'ojek_drivers(name, vehicle_plate)',
        ].join(', '),
      )
      .in('customer_whatsapp', candidates)
      .order('created_at', { ascending: false })
      .limit(30)

    if (error) throw error

    const rows = (data ?? []) as unknown as HistoryOrderRow[]
    const orderIds = rows.map((row) => row.id)

    const itemsByOrder: Record<
      string,
      Array<{ menu_name: string; quantity: number; subtotal: number }>
    > = {}

    if (orderIds.length > 0) {
      const { data: itemRows, error: itemsError } = await db
        .from('order_items')
        .select('order_id, menu_name, quantity, subtotal')
        .in('order_id', orderIds)

      if (itemsError) throw itemsError

      for (const item of (itemRows ?? []) as HistoryItemRow[]) {
        ;(itemsByOrder[item.order_id] ??= []).push({
          menu_name: item.menu_name,
          quantity: Number(item.quantity),
          subtotal: Number(item.subtotal),
        })
      }
    }

    const orders = rows.map((row) => {
      const location = singleRelation(row.locations)
      const ojek = singleRelation(row.ojek_drivers)
      return {
        id: row.id,
        ticket_code: row.ticket_code,
        order_type: row.order_type,
        order_source: row.order_source,
        customer_name: row.customer_name,
        customer_whatsapp: row.customer_whatsapp,
        delivery_address: row.delivery_address,
        shipping_fee: Number(row.shipping_fee),
        payment_method: row.payment_method,
        payment_status: row.payment_status,
        order_status: row.order_status,
        subtotal_amount: Number(row.subtotal_amount),
        pb1_amount: Number(row.pb1_amount),
        total_amount: Number(row.total_amount),
        created_at: row.created_at,
        paid_at: row.paid_at,
        location_name: location?.name ?? null,
        ojek: ojek
          ? {
              name: ojek.name,
              vehicle_plate: ojek.vehicle_plate,
            }
          : null,
      }
    })

    return json({ orders, items_by_order: itemsByOrder })
  } catch (caught) {
    console.error('order-history error', errorMessage(caught))
    return json({ error: 'Gagal memuat riwayat pesanan.' }, 500)
  }
})
