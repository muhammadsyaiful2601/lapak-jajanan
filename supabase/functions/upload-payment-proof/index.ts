import { adminClient } from '../_shared/supabase.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'
import { enforceRateLimit } from '../_shared/rateLimit.ts'

interface Payload {
  ticket_code?: unknown
  proof_url?: unknown
}

const TICKET_RE = /^[A-Za-z0-9-]{6,20}$/

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') {
    return json({ error: 'Gunakan metode POST.' }, 405, req)
  }

  try {
    const db = adminClient()
    const rateLimited = await enforceRateLimit(db, req, {
      endpoint: 'upload-payment-proof',
      maxRequests: 5,
      windowSeconds: 60,
    })
    if (rateLimited) return rateLimited

    const body = (await req.json().catch(() => ({}))) as Payload
    const ticketCode =
      typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    const proofUrl =
      typeof body.proof_url === 'string' ? body.proof_url.trim() : ''

    if (!TICKET_RE.test(ticketCode)) {
      return json({ error: 'Kode pesanan tidak valid.' }, 400, req)
    }
    if (!proofUrl || !proofUrl.startsWith('http')) {
      return json({ error: 'URL bukti pembayaran tidak valid.' }, 400, req)
    }

    // Cari order berdasarkan ticket_code
    const { data: order, error: fetchError } = await db
      .from('orders')
      .select('id, payment_method, payment_status, payment_proof_url')
      .eq('ticket_code', ticketCode)
      .maybeSingle()

    if (fetchError) throw fetchError
    if (!order) {
      return json({ error: 'Pesanan tidak ditemukan.' }, 404, req)
    }

    // Validasi: hanya QRIS dan belum lunas
    if (order.payment_method !== 'QRIS') {
      return json(
        { error: 'Pesanan ini bukan metode QRIS.' },
        400,
        req,
      )
    }
    if (order.payment_status === 'PAID') {
      return json(
        { error: 'Pembayaran sudah lunas; tidak perlu bukti lagi.' },
        400,
        req,
      )
    }

    // Update hanya kolom payment_proof_url
    const { error: updateError } = await db
      .from('orders')
      .update({ payment_proof_url: proofUrl })
      .eq('id', order.id)

    if (updateError) throw updateError

    return json({ ok: true, payment_proof_url: proofUrl }, 200, req)
  } catch (caught) {
    if (caught instanceof Error && 'status' in caught) {
      // already a Response-like
    }
    console.error('upload-payment-proof error', errorMessage(caught))
    return json(
      { error: 'Gagal menyimpan bukti pembayaran.' },
      500,
      req,
    )
  }
})
