import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'
import { maskCustomerName, maskDeliveryAddress } from '../_shared/pii.ts'
import { enforceRateLimit } from '../_shared/rateLimit.ts'

/**
 * GET/POST /functions/v1/order-tracking?tracking_token=...
 *
 * Mengambil detail pesanan & item untuk halaman /track/:trackingToken.
 * Hanya menerima `tracking_token` acak (>=128-bit) dan menyamarkan PII
 * (nama lengkap dan alamat lengkap).
 */

interface TrackingPayload {
  tracking_token?: unknown
  ticket_code?: unknown
}

interface OrderTrackingRow {
  id: string
  ticket_code: string
  order_type: 'DELIVERY' | 'PICKUP'
  order_source: 'WEB_QR' | 'POS_WALKIN'
  customer_name: string
  delivery_address: string | null
  shipping_fee: number
  payment_method: 'CASH' | 'QRIS'
  payment_status: 'PENDING' | 'PAID' | 'EXPIRED' | 'FAILED' | 'REFUNDED'
  order_status:
    | 'MENUNGGU_KONFIRMASI'
    | 'DIPROSES'
    | 'DIANTAR'
    | 'SELESAI'
    | 'DITOLAK'
  subtotal_amount: number
  pb1_amount: number
  total_amount: number
  gateway_transaction_id: string | null
  gateway_status: string | null
  paid_at: string | null
  created_at: string
  confirmed_at: string | null
  processed_at: string | null
  delivered_at: string | null
  completed_at: string | null
  rejected_at?: string | null
  rejection_reason?: string | null
  payment_proof_url: string | null
  locations: { name: string } | Array<{ name: string }> | null
  ojek_drivers:
    | { name: string; vehicle_plate: string | null }
    | Array<{ name: string; vehicle_plate: string | null }>
    | null
}

interface OrderItemRow {
  menu_name: string
  selected_toppings: string[] | null
  quantity: number
  unit_price: number
  subtotal: number
  item_note: string | null
}

const TOKEN_RE = /^[A-Za-z0-9_-]{32,128}$/

function singleRelation<T>(value: T | T[] | null | undefined): T | null {
  if (!value) return null
  return Array.isArray(value) ? (value[0] ?? null) : value
}

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'GET' && req.method !== 'POST') {
    return json({ error: 'Gunakan metode GET atau POST.' }, 405, req)
  }

  try {
    const db = adminClient()
    const rateLimited = await enforceRateLimit(db, req, {
      endpoint: 'order-tracking',
      maxRequests: 10,
      windowSeconds: 60,
    })
    if (rateLimited) return rateLimited

    let trackingToken = ''
    let rawTicketCode = ''
    if (req.method === 'GET') {
      const params = new URL(req.url).searchParams
      trackingToken = (params.get('tracking_token') ?? '').trim()
      rawTicketCode = (params.get('ticket_code') ?? '').trim()
    } else {
      const body = (await req.json().catch(() => ({}))) as TrackingPayload
      trackingToken =
        typeof body.tracking_token === 'string'
          ? body.tracking_token.trim()
          : ''
      rawTicketCode =
        typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    }

    if (!trackingToken && rawTicketCode) {
      return json(
        {
          error:
            'Pelacakan dengan kode tiket tidak diizinkan. Gunakan tracking_token yang valid.',
        },
        400,
        req,
      )
    }

    if (!TOKEN_RE.test(trackingToken)) {
      return json({ error: 'tracking_token tidak valid.' }, 400, req)
    }

    const { data, error } = await db
      .from('orders')
      .select(
        [
          'id',
          'ticket_code',
          'order_type',
          'order_source',
          'customer_name',
          'delivery_address',
          'shipping_fee',
          'payment_method',
          'payment_status',
          'order_status',
          'subtotal_amount',
          'pb1_amount',
          'total_amount',
          'gateway_transaction_id',
          'gateway_status',
          'paid_at',
          'created_at',
          'confirmed_at',
          'processed_at',
          'delivered_at',
          'completed_at',
          'rejected_at',
          'rejection_reason',
          'payment_proof_url',
          'locations(name)',
          'ojek_drivers(name, vehicle_plate)',
        ].join(', '),
      )
      .eq('tracking_token', trackingToken)
      .maybeSingle()

    if (error) throw error
    if (!data) return json({ error: 'Pesanan tidak ditemukan.' }, 404, req)

    const row = data as unknown as OrderTrackingRow

    const { data: itemRows, error: itemsError } = await db
      .from('order_items')
      .select('menu_name, selected_toppings, quantity, unit_price, subtotal, item_note')
      .eq('order_id', row.id)

    if (itemsError) throw itemsError

    const location = singleRelation(row.locations)
    const ojek = singleRelation(row.ojek_drivers)

    return json(
      {
        order: {
          id: row.id,
          ticket_code: row.ticket_code,
          order_type: row.order_type,
          order_source: row.order_source,
          customer_name: maskCustomerName(row.customer_name),
          delivery_address: maskDeliveryAddress(row.delivery_address),
          shipping_fee: Number(row.shipping_fee),
          payment_method: row.payment_method,
          payment_status: row.payment_status,
          order_status: row.order_status,
          subtotal_amount: Number(row.subtotal_amount),
          pb1_amount: Number(row.pb1_amount),
          total_amount: Number(row.total_amount),
          gateway_transaction_id: row.gateway_transaction_id,
          gateway_status: row.gateway_status,
          paid_at: row.paid_at,
          created_at: row.created_at,
          confirmed_at: row.confirmed_at,
          processed_at: row.processed_at,
          delivered_at: row.delivered_at,
          completed_at: row.completed_at,
          rejected_at: row.rejected_at ?? null,
          rejection_reason: row.rejection_reason ?? null,
          payment_proof_url: row.payment_proof_url ?? null,
          location_name: location?.name ?? null,
          ojek: ojek
            ? {
                name: ojek.name,
                vehicle_plate: ojek.vehicle_plate,
              }
            : null,
        },
        items: ((itemRows ?? []) as OrderItemRow[]).map((item) => ({
          menu_name: item.menu_name,
          selected_toppings: Array.isArray(item.selected_toppings)
            ? item.selected_toppings
            : [],
          quantity: Number(item.quantity),
          unit_price: Number(item.unit_price),
          subtotal: Number(item.subtotal),
          item_note: item.item_note,
        })),
      },
      200,
      req,
    )
  } catch (caught) {
    console.error('order-tracking error', errorMessage(caught))
    return json({ error: 'Gagal memuat detail pelacakan pesanan.' }, 500, req)
  }
})
