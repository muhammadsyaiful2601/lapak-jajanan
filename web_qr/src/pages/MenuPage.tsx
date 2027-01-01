import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  ArrowUpDown,
  CircleAlert,
  Clock,
  MapPin,
  Minus,
  Plus,
  RefreshCw,
  Search,
  SearchX,
  ShoppingBag,
  ShoppingBasket,
  Timer,
  Truck,
  X,
} from 'lucide-react'
import { MenuCard } from '../components/catalog/MenuCard'
import { MenuDetailSheet } from '../components/catalog/MenuDetailSheet'
import { MenuFallbackIcon } from '../components/catalog/MenuFallbackIcon'
import { useActiveLocation } from '../context/useActiveLocation'
import { useCart } from '../context/useCart'
import { toCatalogMenu, type CatalogMenu } from '../data/catalogMenu'
import { getLocationStatus } from '../lib/location-status'
import { formatRupiah, isSupabaseConfigured, supabase } from '../lib/supabase'
import type { CartItem, Category, Menu, Topping } from '../types'

type SortMode = 'populer' | 'murah' | 'nama'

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
  const {
    location: activeLocation,
    label: locationLabel,
    now,
  } = useActiveLocation()
  const {
    items,
    subtotal,
    totalQuantity,
    addItem,
    changeQuantity,
    removeItem,
    hasUnavailableItems,
    syncWithCatalog,
  } = useCart()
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
      if (menu.is_deleted) return false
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

  const locationStatus = activeLocation
    ? getLocationStatus(activeLocation, now)
    : 'offline'
  const storeStatusTone =
    locationStatus === 'offline'
      ? 'offline'
      : locationStatus.isOpen
        ? 'open'
        : 'closed'
  const storeStatusLabel =
    locationStatus === 'offline' ? 'Offline' : locationStatus.label
  const storeHours = activeLocation
    ? `${activeLocation.open_time.slice(0, 5).replace(':', '.')}–${activeLocation.close_time.slice(0, 5).replace(':', '.')} WIB`
    : 'Jam operasional mengikuti gerai'
  const storeAddress = activeLocation?.address || 'Alamat gerai belum tersedia'

  return (
    <div className="catalog-page">
      <section className="store-info-bar" aria-label="Informasi gerai aktif">
        <div className="store-info-main">
          <span className={`store-info-status ${storeStatusTone}`}>
            <span className="store-status-dot" aria-hidden="true" />
            {storeStatusLabel}
          </span>
          <span className="store-info-divider" aria-hidden="true" />
          <h1 className="store-info-name">{activeLocation?.name ?? locationLabel}</h1>
          <span className="store-info-separator" aria-hidden="true">•</span>
          <span className="store-info-item">
            <Clock size={14} strokeWidth={1.9} aria-hidden="true" />
            {storeHours}
          </span>
          <span className="store-info-separator" aria-hidden="true">•</span>
          <span className="store-info-item store-info-address">
            <MapPin size={14} strokeWidth={1.9} aria-hidden="true" />
            <span>{storeAddress}</span>
          </span>
        </div>
        <span className="store-info-mode">
          <Truck size={15} strokeWidth={1.9} aria-hidden="true" />
          <span>Delivery</span>
          <span className="mode-amp" aria-hidden="true">&amp;</span>
          <ShoppingBag size={15} strokeWidth={1.9} aria-hidden="true" />
          <span>Pickup</span>
        </span>
      </section>

      <div className="catalog-layout">
        <div className="catalog-main">
          <div className="catalog-toolbar">
            <div className="search-box">
              <Search className="search-icon" size={18} strokeWidth={2} aria-hidden="true" />
              <input
                aria-label="Cari menu"
                placeholder="Cari pentol, bakmie, minuman..."
                value={search}
                onChange={(event) => setSearch(event.target.value)}
              />
              {search && (
                <button type="button" onClick={() => setSearch('')} aria-label="Hapus pencarian">
                  <X size={15} strokeWidth={2.5} aria-hidden="true" />
                </button>
              )}
            </div>

            <label className="sort-pill">
              <ArrowUpDown className="sort-icon" size={17} strokeWidth={2.25} aria-hidden="true" />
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
              <span className="empty-state-icon" aria-hidden="true">
                <CircleAlert size={26} strokeWidth={1.8} />
              </span>
              <strong>Katalog gagal dimuat</strong>
              <p>{loadError}</p>
              <button type="button" className="text-button" onClick={() => window.location.reload()}>
                <RefreshCw size={14} strokeWidth={2.5} aria-hidden="true" />
                Muat ulang halaman
              </button>
            </div>
          )}

          {loading && (
            <div className="menu-list">
              {[0, 1, 2, 3, 4, 5].map((index) => (
                <div key={index} className="menu-row skeleton" aria-hidden="true">
                  <span className="menu-skeleton-media" />
                  <span className="menu-skeleton-body">
                    <i />
                    <i />
                    <i />
                  </span>
                </div>
              ))}
            </div>
          )}

          {!loading && visibleMenus.length === 0 && (
            <div className="empty-state">
              <span className="empty-state-icon" aria-hidden="true">
                <SearchX size={26} strokeWidth={1.8} />
              </span>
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
                <RefreshCw size={14} strokeWidth={2.5} aria-hidden="true" />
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
        </div>

        <aside className="catalog-cart-panel" aria-label="Keranjang dan ringkasan pesanan">
          <div className="catalog-cart-head">
            <div>
              <span className="catalog-cart-eyebrow">Pesanan Kamu</span>
              <h2>Keranjang</h2>
            </div>
            <span className="catalog-cart-count">{totalQuantity} item</span>
          </div>

          {items.length === 0 ? (
            <div className="catalog-cart-empty">
              <span className="cart-empty-icon" aria-hidden="true">
                <ShoppingBasket size={26} strokeWidth={1.75} />
              </span>
              <strong>Keranjang masih kosong</strong>
              <p>Pilih menu favoritmu untuk mulai memesan.</p>
            </div>
          ) : (
            <>
              <ul className="catalog-cart-list">
                {items.map((item) => {
                  const options = [
                    item.variantId === 'jumbo'
                      ? item.variantLabel ?? 'Jumbo'
                      : null,
                    ...(item.toppings && item.toppings.length > 0
                      ? item.toppings.map((topping) => topping.name)
                      : item.toppingNames ?? []),
                    item.note ? `Catatan: ${item.note}` : null,
                  ]
                    .filter(Boolean)
                    .join(' • ')

                  return (
                    <li
                      key={item.key}
                      className={
                        item.isUnavailable
                          ? 'catalog-cart-item unavailable'
                          : 'catalog-cart-item'
                      }
                    >
                      <div
                        className={`catalog-cart-thumb${
                          item.menu?.image_url ? '' : ' fallback'
                        }`}
                      >
                        {item.menu?.image_url ? (
                          <img src={item.menu.image_url} alt={item.menu.name} />
                        ) : (
                          <MenuFallbackIcon name={item.name} />
                        )}
                      </div>
                      <div className="catalog-cart-item-info">
                        <div className="catalog-cart-item-top">
                          <strong>{item.name}</strong>
                          <button
                            type="button"
                            className="catalog-cart-remove"
                            onClick={() => removeItem(item.key)}
                            aria-label={`Hapus ${item.name}`}
                          >
                            <X size={14} strokeWidth={2.5} aria-hidden="true" />
                          </button>
                        </div>
                        {options && <small>{options}</small>}
                        {item.isUnavailable && (
                          <small className="catalog-cart-warn">
                            {item.unavailableReason ?? 'Item sedang tidak tersedia.'}
                          </small>
                        )}
                        <div className="catalog-cart-item-foot">
                          <span className="catalog-cart-item-price">
                            {formatRupiah(item.unitPrice * item.quantity)}
                          </span>
                          <div className="catalog-cart-stepper">
                            <button
                              type="button"
                              onClick={() => changeQuantity(item.key, -1)}
                              aria-label={`Kurangi jumlah ${item.name}`}
                            >
                              <Minus size={13} strokeWidth={2.5} aria-hidden="true" />
                            </button>
                            <span>{item.quantity}</span>
                            <button
                              type="button"
                              onClick={() => changeQuantity(item.key, 1)}
                              aria-label={`Tambah jumlah ${item.name}`}
                            >
                              <Plus size={13} strokeWidth={2.5} aria-hidden="true" />
                            </button>
                          </div>
                        </div>
                      </div>
                    </li>
                  )
                })}
              </ul>

              <div className="catalog-cart-summary">
                <div className="catalog-cart-row">
                  <span>Subtotal</span>
                  <span>{formatRupiah(subtotal)}</span>
                </div>
                <div className="catalog-cart-row total">
                  <span>Estimasi Total</span>
                  <strong>{formatRupiah(subtotal)}</strong>
                </div>
                <small className="catalog-cart-hint">Ongkir dihitung di halaman checkout.</small>
                {hasUnavailableItems && (
                  <p className="catalog-cart-alert" role="alert">
                    Ada item yang sedang habis. Perbarui keranjang sebelum checkout.
                  </p>
                )}
                <Link to="/checkout" className="catalog-cart-checkout">
                  Lanjut ke Checkout <span aria-hidden="true">→</span>
                </Link>
                <Link to="/cart" className="catalog-cart-view">
                  Lihat keranjang &amp; ubah pesanan
                </Link>
              </div>
            </>
          )}

          <div className="catalog-cart-eta">
            <Timer size={15} strokeWidth={2.25} aria-hidden="true" />
            <span>Estimasi penyajian 15–20 menit</span>
          </div>
        </aside>
      </div>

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
