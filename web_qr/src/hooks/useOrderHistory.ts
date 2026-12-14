import { useCallback, useState } from 'react'
import { isValidWhatsAppDigits } from '../lib/checkout-validation'
import { isSupabaseConfigured } from '../lib/supabase'
import { fetchOrderHistory } from '../services/order-history.service'
import type { OrderHistoryEntry, OrderHistoryPagination } from '../types'

const DEFAULT_PAGE_SIZE = 10

export function useOrderHistory() {
  const [whatsapp, setWhatsapp] = useState('')
  const [orders, setOrders] = useState<OrderHistoryEntry[]>([])
  const [pagination, setPagination] = useState<OrderHistoryPagination>({
    page: 1,
    pageSize: DEFAULT_PAGE_SIZE,
    total: 0,
    hasMore: false,
  })
  const [searched, setSearched] = useState(false)
  const [loading, setLoading] = useState(false)
  const [loadingMore, setLoadingMore] = useState(false)
  const [error, setError] = useState('')

  const search = useCallback(
    async (waOverride?: string) => {
      const targetWa = (waOverride ?? whatsapp).trim()
      setError('')

      if (isSupabaseConfigured && !isValidWhatsAppDigits(targetWa)) {
        setError('Masukkan nomor WhatsApp yang valid (9–15 digit).')
        return
      }

      setLoading(true)
      setSearched(true)
      try {
        const res = await fetchOrderHistory(targetWa, 1, DEFAULT_PAGE_SIZE)
        setOrders(res.orders)
        setPagination(res.pagination)
      } catch (caught) {
        setOrders([])
        setError(
          caught instanceof Error
            ? caught.message
            : 'Gagal memuat riwayat pesanan.',
        )
      } finally {
        setLoading(false)
      }
    },
    [whatsapp],
  )

  const loadMore = useCallback(async () => {
    if (loadingMore || !pagination.hasMore) return
    setLoadingMore(true)
    setError('')
    try {
      const nextPage = pagination.page + 1
      const res = await fetchOrderHistory(whatsapp.trim(), nextPage, pagination.pageSize)
      setOrders((prev) => [...prev, ...res.orders])
      setPagination(res.pagination)
    } catch (caught) {
      setError(
        caught instanceof Error
          ? caught.message
          : 'Gagal memuat halaman riwayat berikutnya.',
      )
    } finally {
      setLoadingMore(false)
    }
  }, [loadingMore, pagination.hasMore, pagination.page, pagination.pageSize, whatsapp])

  return {
    whatsapp,
    setWhatsapp,
    orders,
    pagination,
    searched,
    loading,
    loadingMore,
    error,
    search,
    loadMore,
  }
}
