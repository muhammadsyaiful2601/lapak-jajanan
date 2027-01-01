import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'
import { enforceRateLimit } from '../_shared/rateLimit.ts'

/**
 * GET/POST /functions/v1/payment-status?ticket_code=TKT-...
 *
 * Dipakai halaman /pay/:ticketCode untuk polling status pembayaran.
 * Hanya mengembalikan data pembayaran yang tidak sensitif (tanpa PII/tracking_token).
 */

interface StatusPayload {
  ticket_code?: unknown
}

interface OrderPaymentRow {
  ticket_code: string
  order_type: 'DELIVERY' | 'PICKUP'
  payment_method: 'CASH' | 'QRIS'
  payment_status: 'PENDING' | 'PAID' | 'EXPIRED' | 'FAILED' | 'REFUNDED'
  order_status: string
  payment_gateway: string | null
  gateway_status: string | null
  gateway_transaction_id: string | null
  qr_string: string | null
  qr_url: string | null
  payment_expires_at: string | null
  paid_at: string | null
  payment_proof_url: string | null
  subtotal_amount: number
  pb1_amount: number
  shipping_fee: number
  total_amount: number
  created_at: string
}

const TICKET_RE = /^[A-Za-z0-9-]{6,20}$/

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'GET' && req.method !== 'POST') {
    return json({ error: 'Gunakan metode GET atau POST.' }, 405, req)
  }

  try {
    const db = adminClient()
    const rateLimited = await enforceRateLimit(db, req, {
      endpoint: 'payment-status',
      maxRequests: 10,
      windowSeconds: 60,
    })
    if (rateLimited) return rateLimited

    let ticketCode = ''
    if (req.method === 'GET') {
      ticketCode = (new URL(req.url).searchParams.get('ticket_code') ?? '').trim()
    } else {
      const body = (await req.json().catch(() => ({}))) as StatusPayload
      ticketCode =
        typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    }

    if (!TICKET_RE.test(ticketCode)) {
      return json({ error: 'ticket_code tidak valid.' }, 400, req)
    }

    const { data, error } = await db
      .from('orders')
      .select(
        [
          'ticket_code',
          'order_type',
          'payment_method',
           'payment_status',
           'order_status',
           'payment_gateway',
          'gateway_status',
          'gateway_transaction_id',
          'qr_string',
          'qr_url',
          'payment_expires_at',
          'paid_at',
          'payment_proof_url',
          'subtotal_amount',
          'pb1_amount',
          'shipping_fee',
          'total_amount',
          'created_at',
        ].join(', '),
      )
      .eq('ticket_code', ticketCode)
      .maybeSingle()

    if (error) throw error
    if (!data) return json({ error: 'Pesanan tidak ditemukan.' }, 404, req)

    const order = data as unknown as OrderPaymentRow
    let effectivePaymentStatus = order.payment_status
    let effectiveGatewayStatus = order.gateway_status

    if (
      order.payment_method === 'QRIS' &&
      order.payment_status === 'PENDING' &&
      order.payment_expires_at &&
      new Date(order.payment_expires_at).getTime() <= Date.now()
    ) {
      const { error: expireError } = await db
        .from('orders')
        .update({
          payment_status: 'EXPIRED',
          gateway_status:
            !order.gateway_status ||
            order.gateway_status === 'pending' ||
            order.gateway_status === 'creating'
              ? 'expire'
              : order.gateway_status,
        })
        .eq('ticket_code', order.ticket_code)
        .eq('payment_status', 'PENDING')

      if (!expireError) {
        effectivePaymentStatus = 'EXPIRED'
        effectiveGatewayStatus =
          !order.gateway_status ||
          order.gateway_status === 'pending' ||
          order.gateway_status === 'creating'
            ? 'expire'
            : order.gateway_status
      }
    }

    return json(
      {
        order: {
          ticket_code: order.ticket_code,
          order_type: order.order_type,
          payment_method: order.payment_method,
           payment_status: effectivePaymentStatus,
           order_status: order.order_status,
           gateway_status: effectiveGatewayStatus,
          gateway_transaction_id: order.gateway_transaction_id,
          qr_string: order.qr_string,
          qr_url: order.qr_url,
          payment_proof_url: order.payment_proof_url,
          expires_at: order.payment_expires_at,
          paid_at: order.paid_at,
          subtotal_amount: Number(order.subtotal_amount),
          pb1_amount: Number(order.pb1_amount),
          shipping_fee: Number(order.shipping_fee),
          total_amount: Number(order.total_amount),
          created_at: order.created_at,
          mock: order.payment_gateway === 'MOCK',
        },
      },
      200,
      req,
    )
  } catch (caught) {
    console.error('payment-status error', errorMessage(caught))
    return json({ error: 'Gagal mengambil status pembayaran.' }, 500, req)
  }
})
