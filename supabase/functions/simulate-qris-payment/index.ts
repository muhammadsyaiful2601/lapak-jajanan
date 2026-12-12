import { adminClient } from '../_shared/supabase.ts'
import { isMockMode } from '../_shared/midtrans.ts'
import { errorMessage, json, preflight } from '../_shared/http.ts'
import { extractClientIp } from '../_shared/rateLimit.ts'

/**
 * POST /functions/v1/simulate-qris-payment  { ticket_code }
 *
 * Hanya aktif saat PAYMENT_MOCK_MODE=true dan BUKAN lingkungan produksi.
 * Di luar mode mock lokal, wajib menyertakan JWT admin (app_metadata.role = 'admin').
 * Hanya memproses order berstatus PENDING dan mencatat audit log.
 */

const TICKET_RE = /^[A-Za-z0-9-]{6,20}$/

function isProductionEnv(): boolean {
  const midtransProd =
    Deno.env.get('MIDTRANS_IS_PRODUCTION')?.trim().toLowerCase() === 'true'
  const denoEnv = Deno.env.get('DENO_ENV')?.trim().toLowerCase()
  const supabaseEnv = Deno.env.get('SUPABASE_ENV')?.trim().toLowerCase()
  return midtransProd || denoEnv === 'production' || supabaseEnv === 'production'
}

function isLocalSupabaseRuntime(): boolean {
  const url = (Deno.env.get('SUPABASE_URL') ?? '').trim().toLowerCase()
  const denoEnv = Deno.env.get('DENO_ENV')?.trim().toLowerCase()
  if (denoEnv === 'local' || denoEnv === 'development' || denoEnv === 'test') {
    return true
  }
  return (
    url.startsWith('http://127.0.0.1') ||
    url.startsWith('http://localhost') ||
    url.startsWith('http://kong') ||
    url.startsWith('http://host.docker.internal')
  )
}

Deno.serve(async (req) => {
  const options = preflight(req)
  if (options) return options
  if (req.method !== 'POST') {
    return json({ error: 'Gunakan metode POST.' }, 405, req)
  }

  if (isProductionEnv()) {
    return json(
      {
        error: 'Simulasi pembayaran dinonaktifkan pada lingkungan produksi.',
      },
      403,
      req,
    )
  }

  if (!isMockMode()) {
    return json(
      {
        error:
          'Simulasi pembayaran hanya tersedia saat PAYMENT_MOCK_MODE=true.',
      },
      403,
      req,
    )
  }

  try {
    const db = adminClient()
    const isLocal = isLocalSupabaseRuntime()
    const authHeader = req.headers.get('authorization') ?? ''
    const bearerToken = authHeader.toLowerCase().startsWith('bearer ')
      ? authHeader.slice(7).trim()
      : ''

    let actorId: string | null = null
    let actorEmail: string | null = null
    let actorRole: string | null = null

    if (!isLocal || bearerToken) {
      if (!bearerToken && !isLocal) {
        return json(
          { error: 'Autentikasi admin diperlukan untuk simulasi pembayaran.' },
          401,
          req,
        )
      }

      if (bearerToken) {
        const { data: userData, error: authError } = await db.auth.getUser(
          bearerToken,
        )
        if (authError || !userData?.user) {
          if (!isLocal) {
            return json({ error: 'Token sesi tidak valid.' }, 401, req)
          }
        } else {
          actorId = userData.user.id
          actorEmail = userData.user.email ?? null
          const appRole = userData.user.app_metadata?.role
          actorRole = typeof appRole === 'string' ? appRole : null
        }
      }

      if (!isLocal && actorRole !== 'admin') {
        return json(
          { error: 'Hanya akun admin yang dapat menjalankan simulasi pembayaran.' },
          403,
          req,
        )
      }
    }

    const body = (await req.json().catch(() => ({}))) as {
      ticket_code?: unknown
    }
    const ticketCode =
      typeof body.ticket_code === 'string' ? body.ticket_code.trim() : ''
    if (!TICKET_RE.test(ticketCode)) {
      return json({ error: 'ticket_code tidak valid.' }, 400, req)
    }

    const { data: order, error: orderError } = await db
      .from('orders')
      .select(
        'id, ticket_code, payment_method, payment_status, payment_expires_at, paid_at',
      )
      .eq('ticket_code', ticketCode)
      .maybeSingle()

    if (orderError) throw orderError
    if (!order) return json({ error: 'Pesanan tidak ditemukan.' }, 404, req)
    if (order.payment_method !== 'QRIS') {
      return json({ error: 'Pesanan ini bukan pembayaran QRIS.' }, 409, req)
    }
    if (order.payment_status !== 'PENDING') {
      return json(
        {
          error: `Hanya pesanan berstatus PENDING yang dapat disimulasikan (status saat ini: ${order.payment_status}).`,
        },
        409,
        req,
      )
    }
    if (
      order.payment_expires_at &&
      new Date(order.payment_expires_at).getTime() <= Date.now()
    ) {
      return json(
        { error: 'Kode QRIS sudah kedaluwarsa dan tidak dapat disimulasikan.' },
        409,
        req,
      )
    }

    const nowIso = new Date().toISOString()
    const { data: updatedRows, error: updateError } = await db
      .from('orders')
      .update({
        payment_status: 'PAID',
        gateway_status: 'settlement',
        gateway_transaction_id: `MOCK-${order.id}`.slice(0, 80),
        paid_at: order.paid_at ?? nowIso,
        gateway_payload: {
          provider: 'MOCK',
          simulated: true,
          simulated_at: nowIso,
          simulated_by: actorEmail ?? (isLocal ? 'local-mock' : 'admin'),
        },
      })
      .eq('id', order.id)
      .eq('payment_status', 'PENDING')
      .select('id')

    if (updateError) throw updateError
    if (!updatedRows || updatedRows.length === 0) {
      return json(
        { error: 'Status pembayaran berubah sebelum simulasi selesai.' },
        409,
        req,
      )
    }

    const { error: auditError } = await db.from('payment_audit_logs').insert({
      order_id: order.id,
      ticket_code: order.ticket_code,
      action: 'SIMULATE_QRIS_PAYMENT',
      actor_id: actorId,
      actor_email: actorEmail,
      actor_role: actorRole ?? (isLocal ? 'local_mock' : null),
      client_ip: extractClientIp(req),
      metadata: {
        is_local_mock: isLocal,
        previous_status: order.payment_status,
        simulated_at: nowIso,
      },
    })

    if (auditError) {
      console.error('payment_audit_logs insert error', auditError.message)
    }

    return json({ ok: true, payment_status: 'PAID' }, 200, req)
  } catch (caught) {
    console.error('simulate-qris-payment error', errorMessage(caught))
    return json({ error: 'Gagal mensimulasikan pembayaran.' }, 500, req)
  }
})
