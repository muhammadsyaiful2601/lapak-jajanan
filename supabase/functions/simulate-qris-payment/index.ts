import { adminClient } from '../_shared/supabase.ts'
import { isMockMode } from '../_shared/midtrans.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'

/**
 * POST /functions/v1/simulate-qris-payment  { ticket_code }
 *
 * Hanya aktif saat PAYMENT_MOCK_MODE=true. Dipakai tombol "Simulasikan
 * Pembayaran" di halaman /pay untuk UAT tanpa akun Midtrans.
 */

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') return json({ error: 'Gunakan metode POST.' }, 405)

  if (!isMockMode()) {
    return json(
      {
        error:
          'Simulasi pembayaran hanya tersedia saat PAYMENT_MOCK_MODE=true.',
      },
      403,
    )
  }

  try {
    const body = (await req.json().catch(() => ({}))) as {
      ticket_code?: unknown
    }
    const ticketCode =
      typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    if (!/^[A-Za-z0-9-]{6,30}$/.test(ticketCode)) {
      return json({ error: 'ticket_code tidak valid.' }, 400)
    }

    const db = adminClient()
    const { data: order, error: orderError } = await db
      .from('orders')
      .select('id, payment_method, payment_status, paid_at')
      .eq('ticket_code', ticketCode)
      .maybeSingle()

    if (orderError) throw orderError
    if (!order) return json({ error: 'Pesanan tidak ditemukan.' }, 404)
    if (order.payment_method !== 'QRIS') {
      return json({ error: 'Pesanan ini bukan pembayaran QRIS.' }, 409)
    }
    if (order.payment_status === 'PAID') {
      return json({ ok: true, payment_status: 'PAID' })
    }

    const { error: updateError } = await db
      .from('orders')
      .update({
        payment_status: 'PAID',
        gateway_status: 'settlement',
        gateway_transaction_id: `MOCK-${order.id}`.slice(0, 80),
        paid_at: order.paid_at ?? new Date().toISOString(),
        gateway_payload: {
          provider: 'MOCK',
          simulated: true,
          simulated_at: new Date().toISOString(),
        },
      })
      .eq('id', order.id)

    if (updateError) throw updateError

    return json({ ok: true, payment_status: 'PAID' })
  } catch (caught) {
    console.error('simulate-qris-payment error', errorMessage(caught))
    return json({ error: 'Gagal mensimulasikan pembayaran.' }, 500)
  }
})
