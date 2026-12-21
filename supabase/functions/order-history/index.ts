import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'
import {
  maskCustomerName,
  maskDeliveryAddress,
  maskWhatsapp,
} from '../_shared/pii.ts'
import { enforceRateLimit } from '../_shared/rateLimit.ts'

/**
 * GET/POST /functions/v1/order-history
 *
 * Mencari riwayat pesanan dengan mewajibkan kecocokan pasangan
 * `whatsapp` + `ticket_code` untuk mencegah IDOR, menyamarkan PII,
 * dan membatasi jumlah hasil.
 */

interface HistoryPayload {
  whatsapp?: unknown
  ticket_code?: unknown
}

interface HistoryOrderRow {
  id: string
  ticket_code: string
  tracking_token: string
  order_type: 'DELIVERY' | 'PICKUP'
  order_source: 'WEB_QR' | 'POS_WALKIN'
  customer_name: string
  customer_whatsapp: string | null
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
  created_at: string
  paid_at: string | null
  rejected_at: string | null
  rejection_reason: string | null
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

const TICKET_RE = /^[A-Za-z0-9-]{6,20}$/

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
    return json({ error: 'Gunakan metode GET atau POST.' }, 405, req)
  }

  try {
    const db = adminClient()
    const rateLimited = await enforceRateLimit(db, req, {
      endpoint: 'order-history',
      maxRequests: 10,
      windowSeconds: 60,
    })
    if (rateLimited) return rateLimited

    let rawWhatsapp = ''
    let rawTicketCode = ''
    if (req.method === 'GET') {
      const params = new URL(req.url).searchParams
      rawWhatsapp = (params.get('whatsapp') ?? '').trim()
      rawTicketCode = (params.get('ticket_code') ?? '').trim()
    } else {
      const body = (await req.json().catch(() => ({}))) as HistoryPayload
      rawWhatsapp = typeof body.whatsapp === 'string' ? body.whatsapp.trim() : ''
      rawTicketCode =
        typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    }

    const digits = rawWhatsapp.replace(/\D/g, '')
    if (digits.length < 9 || digits.length > 15) {
      return json(
        { error: 'Masukkan nomor WhatsApp yang valid (9–15 digit).' },
        400,
        req,
      )
    }

    const ticketCode = rawTicketCode.toUpperCase()
    if (!TICKET_RE.test(ticketCode)) {
      return json(
        { error: 'Masukkan kode tiket pesanan yang valid (mis. TKT-101).' },
        400,
        req,
      )
    }

    const candidates = buildWhatsappCandidates(rawWhatsapp)

    // Wajibkan pasangan whatsapp + ticket_code cocok sebelum menampilkan riwayat.
    const { data: verifiedOrder, error: verifyError } = await db
      .from('orders')
      .select('id')
      .in('customer_whatsapp', candidates)
      .ilike('ticket_code', ticketCode)
      .maybeSingle()

    if (verifyError) throw verifyError
    if (!verifiedOrder) {
      return json(
        {
          error:
            'Pesanan dengan kombinasi nomor WhatsApp dan kode tiket tersebut tidak ditemukan.',
        },
        404,
        req,
      )
    }

    const { data, error } = await db
      .from('orders')
      .select(
        [
          'id',
          'ticket_code',
          'tracking_token',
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
          'rejected_at',
          'rejection_reason',
          'locations(name)',
          'ojek_drivers(name, vehicle_plate)',
        ].join(', '),
      )
      .in('customer_whatsapp', candidates)
      .order('created_at', { ascending: false })
      .limit(10)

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
        tracking_token: row.tracking_token,
        order_type: row.order_type,
        order_source: row.order_source,
        customer_name: maskCustomerName(row.customer_name),
        customer_whatsapp: maskWhatsapp(row.customer_whatsapp),
        delivery_address: maskDeliveryAddress(row.delivery_address),
        shipping_fee: Number(row.shipping_fee),
        payment_method: row.payment_method,
        payment_status: row.payment_status,
        order_status: row.order_status,
        subtotal_amount: Number(row.subtotal_amount),
        pb1_amount: Number(row.pb1_amount),
        total_amount: Number(row.total_amount),
        created_at: row.created_at,
        paid_at: row.paid_at,
        rejected_at: row.rejected_at,
        rejection_reason: row.rejection_reason,
        location_name: location?.name ?? null,
        ojek: ojek
          ? {
              name: ojek.name,
              vehicle_plate: ojek.vehicle_plate,
            }
          : null,
      }
    })

    return json({ orders, items_by_order: itemsByOrder }, 200, req)
  } catch (caught) {
    console.error('order-history error', errorMessage(caught))
    return json({ error: 'Gagal memuat riwayat pesanan.' }, 500, req)
  }
})
