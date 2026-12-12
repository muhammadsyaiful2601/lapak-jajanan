import { adminClient } from '../_shared/supabase.ts'
import {
  errorMessage,
  json,
  preflight,
} from '../_shared/http.ts'
import {
  midtransServerKey,
  paymentStatusFromNotification,
  verifyMidtransSignature,
  type MidtransNotification,
} from '../_shared/midtrans.ts'

/**
 * POST /functions/v1/qris-webhook
 *
 * Endpoint HTTP Notification Midtrans. Verifikasi signature SHA-512, lalu
 * mengubah `orders.payment_status` menjadi PAID saat settlement/capture.
 * Wajib didaftarkan di Dashboard Midtrans:
 *   Settings → Payment → Notification URL
 *   https://<project-ref>.supabase.co/functions/v1/qris-webhook
 *
 * Endpoint ini sengaja tanpa JWT (dipanggil Midtrans) tetapi dilindungi
 * signature_key + pengecekan gross_amount terhadap total order.
 */

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') return json({ error: 'Gunakan metode POST.' }, 405, req)

  try {
    const notification = (await req
      .json()
      .catch(() => null)) as MidtransNotification | null

    if (!notification || typeof notification.order_id !== 'string') {
      return json({ error: 'Payload notifikasi tidak valid.' }, 400, req)
    }

    // Pastikan server key tersedia sebelum verifikasi.
    midtransServerKey()

    const valid = await verifyMidtransSignature(notification)
    if (!valid) {
      console.warn('qris-webhook signature mismatch', {
        order_id: notification.order_id,
        status: notification.transaction_status,
      })
      return json({ error: 'Signature tidak valid.' }, 401, req)
    }

    const db = adminClient()
    const { data: order, error: orderError } = await db
      .from('orders')
      .select('id, total_amount, payment_status, paid_at')
      .eq('gateway_order_id', notification.order_id)
      .maybeSingle()

    if (orderError) throw orderError
    if (!order) {
      console.warn('qris-webhook order tidak ditemukan', notification.order_id)
      return json({ error: 'Order tidak ditemukan.' }, 404, req)
    }

    const grossAmount = Number(notification.gross_amount)
    const orderTotal = Number(order.total_amount)
    if (
      !Number.isFinite(grossAmount) ||
      Math.abs(grossAmount - orderTotal) > 0.01
    ) {
      console.warn('qris-webhook nominal tidak cocok', {
        order_id: notification.order_id,
        grossAmount,
        orderTotal,
      })
      return json({ error: 'Nominal pembayaran tidak cocok.' }, 400, req)
    }

    const incomingStatus = paymentStatusFromNotification(notification)
    // Jangan turunkan status yang sudah lunas, kecuali refund.
    const nextStatus =
      order.payment_status === 'PAID' && incomingStatus !== 'REFUNDED'
        ? 'PAID'
        : incomingStatus

    const fraud = notification.fraud_status
      ? `:${notification.fraud_status}`.slice(0, 15)
      : ''
    const gatewayStatus = `${notification.transaction_status ?? 'unknown'}${fraud}`.slice(
      0,
      30,
    )

    const { error: updateError } = await db
      .from('orders')
      .update({
        payment_status: nextStatus,
        gateway_status: gatewayStatus,
        gateway_transaction_id:
          notification.transaction_id ?? undefined,
        paid_at:
          nextStatus === 'PAID'
            ? order.paid_at ?? new Date().toISOString()
            : order.paid_at,
        gateway_payload: notification,
      })
      .eq('id', order.id)

    if (updateError) throw updateError

    console.log('qris-webhook processed', {
      order_id: notification.order_id,
      transaction_status: notification.transaction_status,
      payment_status: nextStatus,
    })

    // Midtrans hanya butuh HTTP 2xx untuk berhenti mengirim ulang.
    return json({ ok: true, payment_status: nextStatus }, 200, req)
  } catch (caught) {
    console.error('qris-webhook error', errorMessage(caught))
    // 500 agar Midtrans mencoba ulang bila gangguan sementara.
    return json({ error: 'Gagal memproses notifikasi.' }, 500, req)
  }
})
