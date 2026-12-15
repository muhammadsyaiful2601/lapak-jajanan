import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { MenuCard } from '../components/catalog/MenuCard'
import { MenuDetailSheet } from '../components/catalog/MenuDetailSheet'
import { useActiveLocation } from '../context/useActiveLocation'
import { useCart } from '../context/useCart'
import {
  toCatalogMenu,
  type CatalogMenu,
} from '../data/catalogMenu'
import { formatRupiah, isSupabaseConfigured, supabase } from '../lib/supabase'
import type { CartItem, Category, Menu, Topping } from '../types'

type SortMode = 'populer' | 'murah' | 'nama'

function SearchIcon() {
  return (
    <svg
      className="search-icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      aria-hidden="true"
    >
      <circle cx="11" cy="11" r="6.5" />
      <path d="m16 16 4 4" strokeLinecap="round" />
    </svg>
  )
}

function SortIcon() {
  return (
    <svg
      className="sort-icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      aria-hidden="true"
    >
      <path d="M8 4v16M8 20l-3-3M8 20l3-3" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M16 20V4M16 4l-3 3M16 4l3 3" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}

export function MenuPage() {
  const [menus, setMenus] = useState<CatalogMenu[]>([])
  const [categories, setCategories] = useState<Category[]>([])
  const [toppings, setToppings] = useState<Topping[]>([])
  const [search, setSearch] = useState('')
  const [categoryId, setCategoryId] = useState<string | null>(null)
  const [sortMode, setSortMode] = useState<SortMode>('populer')
  const [selected, setSelected] = useState<CatalogMenu | null>(null)
  const [loading, setLoading] = useState(isSupabaseConfigured)
  const [loadError, setLoadError] = useState('')
  const { location: activeLocation, label: locationLabel } = useActiveLocation()
  const { addItem, totalQuantity, subtotal, syncWithCatalog } = useCart()
  const connectedOnce = useRef(false)

  useEffect(() => {
    if (!supabase) return
    let active = true

    void Promise.all([
      supabase.from('menus').select('*').order('name'),
      supabase.from('categories').select('*').order('sort_order'),
      supabase.from('menu_toppings').select('*'),
    ]).then(([menuResult, categoryResult, toppingResult]) => {
      if (!active) return
      if (menuResult.error || categoryResult.error || toppingResult.error) {
        // Jangan tampilkan menu contoh: ID palsu akan gagal saat checkout.
        setLoadError(
          menuResult.error?.message ||
            categoryResult.error?.message ||
            toppingResult.error?.message ||
            'Katalog gagal dimuat.',
        )
        setMenus([])
        setCategories([])
        setToppings([])
      } else {
        setLoadError('')
        setMenus(((menuResult.data ?? []) as Menu[]).map(toCatalogMenu))
        setCategories((categoryResult.data ?? []) as Category[])
        setToppings((toppingResult.data ?? []) as Topping[])
      }
      setLoading(false)
    })

    return () => {
      active = false
    }
  }, [])

  useEffect(() => {
    if (!supabase) return
    const client = supabase
    let active = true

    const reloadAll = () => {
      void Promise.all([
        client.from('menus').select('*').order('name'),
        client.from('categories').select('*').order('sort_order'),
        client.from('menu_toppings').select('*'),
      ]).then(([menuResult, categoryResult, toppingResult]) => {
        if (!active) return
        if (!menuResult.error) {
          setMenus(((menuResult.data ?? []) as Menu[]).map(toCatalogMenu))
        }
        if (!categoryResult.error) {
          setCategories((categoryResult.data ?? []) as Category[])
        }
        if (!toppingResult.error) {
          setToppings((toppingResult.data ?? []) as Topping[])
        }
      })
    }

    const suffix =
      typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
        ? crypto.randomUUID()
        : `${Date.now()}-${Math.random().toString(36).slice(2)}`

    const menuChannel = client
      .channel(`customer-menu-stock-${suffix}`)
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'menus' },
        () => {
          void client
            .from('menus')
            .select('*')
            .order('name')
            .then(({ data, error }) => {
              if (!active || error) return
              setMenus(((data ?? []) as Menu[]).map(toCatalogMenu))
            })
        },
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'menu_toppings' },
        () => {
          void client
            .from('menu_toppings')
            .select('*')
            .then(({ data, error }) => {
              if (!active || error) return
              setToppings((data ?? []) as Topping[])
            })
        },
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'categories' },
        () => {
          void client
            .from('categories')
            .select('*')
            .order('sort_order')
            .then(({ data, error }) => {
              if (!active || error) return
              setCategories((data ?? []) as Category[])
            })
        },
      )
      .subscribe((status) => {
        if (status !== 'SUBSCRIBED') return
        if (!connectedOnce.current) {
          connectedOnce.current = true
          return
        }
        // Koneksi pulih setelah terputus: muat ulang katalog agar stok/harga
        // yang berubah saat offline tetap sinkron.
        reloadAll()
      })

    return () => {
      active = false
      void client.removeChannel(menuChannel)
    }
  }, [])

  // Sinkronkan isi keranjang dengan katalog terbaru agar harga & ketersediaan
  // item (menu/topping habis) selalu mengikuti data realtime.
  useEffect(() => {
    if (loading) return
    syncWithCatalog(menus, toppings)
  }, [loading, menus, toppings, syncWithCatalog])

  const closeDetail = useCallback(() => setSelected(null), [])

  const handleAdd = useCallback(
    (item: CartItem) => {
      addItem(item)
      setSelected(null)
    },
    [addItem],
  )

  const visibleMenus = menus
    .filter((menu) => {
      const matchSearch = menu.name.toLowerCase().includes(search.trim().toLowerCase())
      const matchCategory = !categoryId || menu.category_id === categoryId
      return matchSearch && matchCategory
    })
    .sort((a, b) => {
      if (sortMode === 'murah') return Number(a.price) - Number(b.price)
      if (sortMode === 'nama') return a.name.localeCompare(b.name)
      const aPopular = a.badge && a.badge !== 'Stok habis' ? 0 : 1
      const bPopular = b.badge && b.badge !== 'Stok habis' ? 0 : 1
      return aPopular - bPopular
    })

  return (
    <div className="catalog-page">
      <section className="store-banner">
        <div className="store-icon" aria-hidden="true">🏪</div>
        <div className="store-copy">
          <div className="store-title">
            <strong>Gerai Aktif Hari Ini: {locationLabel}</strong>
            <span
              className={
                activeLocation
                  ? activeLocation.is_open
                    ? 'status-pill'
                    : 'status-pill closed'
                  : 'status-pill offline'
              }
            >
              {activeLocation ? (activeLocation.is_open ? 'Buka' : 'Tutup') : 'Offline'}
            </span>
          </div>
          <p>
            {activeLocation
              ? `${activeLocation.open_time.slice(0, 5).replace(':', '.')}–${activeLocation.close_time.slice(0, 5).replace(':', '.')} WIB`
              : 'Jam operasional mengikuti gerai'}
            {' • Delivery & Pickup '}{activeLocation?.is_open === false ? 'ditutup' : 'dibuka'}
          </p>
          <small>
            {activeLocation?.address || 'Ditetapkan otomatis oleh sistem kasir admin'}
          </small>
        </div>
        <span className="speed-pill"><span aria-hidden="true">⚡</span> Cepat</span>
      </section>

      <div className="catalog-toolbar">
        <div className="search-box">
          <SearchIcon />
          <input
            aria-label="Cari menu"
            placeholder="Cari pentol, bakmie, minuman..."
            value={search}
            onChange={(event) => setSearch(event.target.value)}
          />
          {search && (
            <button type="button" onClick={() => setSearch('')} aria-label="Hapus pencarian">
              ×
            </button>
          )}
        </div>

        <label className="sort-pill">
          <SortIcon />
          <select
            aria-label="Urutkan menu"
            value={sortMode}
            onChange={(event) => setSortMode(event.target.value as SortMode)}
          >
            <option value="populer">Terpopuler</option>
            <option value="murah">Termurah</option>
            <option value="nama">Nama A–Z</option>
          </select>
        </label>
      </div>

      <div className="category-tabs" role="tablist" aria-label="Kategori menu">
        <button
          type="button"
          role="tab"
          aria-selected={categoryId === null}
          className={categoryId === null ? 'category-tab active' : 'category-tab'}
          onClick={() => setCategoryId(null)}
        >
          Semua
        </button>
        {categories.map((category) => (
          <button
            key={category.id}
            type="button"
            role="tab"
            aria-selected={categoryId === category.id}
            className={categoryId === category.id ? 'category-tab active' : 'category-tab'}
            onClick={() => setCategoryId(category.id)}
          >
            {category.name}
          </button>
        ))}
      </div>

      {loadError && (
        <div className="empty-state">
          <span aria-hidden="true">📡</span>
          <strong>Katalog gagal dimuat</strong>
          <p>{loadError}</p>
          <button type="button" className="text-button" onClick={() => window.location.reload()}>
            Muat ulang halaman
          </button>
        </div>
      )}

      {loading && (
        <div className="menu-list">
          {[0, 1, 2, 3].map((index) => (
            <div key={index} className="menu-row skeleton" aria-hidden="true" />
          ))}
        </div>
      )}

      {!loading && visibleMenus.length === 0 && (
        <div className="empty-state">
          <span aria-hidden="true">🥢</span>
          <strong>Menu tidak ditemukan</strong>
          <p>Coba kata kunci lain atau pilih kategori Semua.</p>
          <button
            type="button"
            className="text-button"
            onClick={() => {
              setSearch('')
              setCategoryId(null)
            }}
          >
            Reset filter
          </button>
        </div>
      )}

      {!loading && visibleMenus.length > 0 && (
        <div className="menu-list">
          {visibleMenus.map((menu) => (
            <MenuCard key={menu.id} menu={menu} onSelect={setSelected} />
          ))}
        </div>
      )}

      {selected && (
        <MenuDetailSheet
          menu={selected}
          toppings={toppings}
          onClose={closeDetail}
          onAdd={handleAdd}
        />
      )}

      {totalQuantity > 0 && (
        <div className="floating-cart">
          <div className="floating-cart-info">
            <small>{totalQuantity} Menu Terpilih</small>
            <strong>{formatRupiah(subtotal)}</strong>
          </div>
          <Link to="/cart" className="floating-cart-button">
            Lihat Keranjang <span aria-hidden="true">→</span>
          </Link>
        </div>
      )}
    </div>
  )
}
