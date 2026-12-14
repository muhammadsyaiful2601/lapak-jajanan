import { useCallback, useEffect, useRef, useState } from 'react'
import { isValidWhatsAppDigits } from '../lib/checkout-validation'
import { isSupabaseConfigured } from '../lib/supabase'
import { fetchTrackedOrder } from '../services/tracking.service'
import type { TrackOrderResult } from '../types'

export function useOrderTracking(
  initialTicketCode: string,
  initialWhatsapp?: string,
) {
  const [ticketInput, setTicketInput] = useState(initialTicketCode)
  const [whatsappInput, setWhatsappInput] = useState(initialWhatsapp ?? '')
  const [result, setResult] = useState<TrackOrderResult | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [hasSearched, setHasSearched] = useState(false)
  const autoFetchedRef = useRef(false)

  const verifyAndTrack = useCallback(
    async (ticketOverride?: string, waOverride?: string) => {
      const code = (ticketOverride ?? ticketInput).trim()
      const wa = (waOverride ?? whatsappInput).trim()

      setError('')
      if (!code) {
        setError('Kode tiket wajib diisi.')
        return
      }
      if (isSupabaseConfigured && !isValidWhatsAppDigits(wa)) {
        setError('Masukkan nomor WhatsApp yang dipakai saat checkout (9–15 digit).')
        return
      }

      setLoading(true)
      setHasSearched(true)
      try {
        const tracked = await fetchTrackedOrder(code, wa)
        setResult(tracked)
      } catch (caught) {
        setResult(null)
        setError(
          caught instanceof Error
            ? caught.message
            : 'Pesanan tidak ditemukan atau nomor WhatsApp tidak sesuai.',
        )
      } finally {
        setLoading(false)
      }
    },
    [ticketInput, whatsappInput],
  )

  useEffect(() => {
    if (autoFetchedRef.current) return
    if (!isSupabaseConfigured || (initialTicketCode && initialWhatsapp)) {
      autoFetchedRef.current = true
      let active = true
      void fetchTrackedOrder(initialTicketCode, initialWhatsapp ?? '')
        .then((tracked) => {
          if (!active) return
          setError('')
          setHasSearched(true)
          setResult(tracked)
        })
        .catch((caught) => {
          if (!active) return
          setHasSearched(true)
          setResult(null)
          setError(
            caught instanceof Error
              ? caught.message
              : 'Pesanan tidak ditemukan atau nomor WhatsApp tidak sesuai.',
          )
        })
        .finally(() => {
          if (active) setLoading(false)
        })
      return () => {
        active = false
      }
    }
  }, [initialTicketCode, initialWhatsapp])

  const refresh = useCallback(() => {
    return verifyAndTrack()
  }, [verifyAndTrack])

  return {
    ticketInput,
    setTicketInput,
    whatsappInput,
    setWhatsappInput,
    result,
    loading,
    error,
    hasSearched,
    verifyAndTrack,
    refresh,
  }
}
