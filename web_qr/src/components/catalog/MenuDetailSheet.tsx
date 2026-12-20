import { useEffect, useState } from 'react'
import type { CatalogMenu } from '../../data/catalogMenu'
import { formatRupiah } from '../../lib/supabase'
import type { CartItem, Topping } from '../../types'
import { MenuFallbackIcon } from './MenuFallbackIcon'

const VARIANTS = [
  { id: 'reguler', label: 'Reguler', extra: 0 },
  { id: 'jumbo', label: 'Jumbo', extra: 5000 },
] as const

type VariantId = (typeof VARIANTS)[number]['id']

function HeartIcon({ filled }: { filled: boolean }) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill={filled ? 'currentColor' : 'none'}
      stroke="currentColor"
      strokeWidth="1.8"
      aria-hidden="true"
    >
      <path
        d="M12 20.4 4.6 13c-1.9-1.9-1.9-5 0-6.9 1.9-1.9 5-1.9 6.9 0l.5.5.5-.5c1.9-1.9 5-1.9 6.9 0 1.9 1.9 1.9 5 0 6.9L12 20.4Z"
        strokeLinejoin="round"
      />
    </svg>
  )
}

interface MenuDetailSheetProps {
  menu: CatalogMenu
  toppings: Topping[]
  /** Diisi saat pelanggan mengubah kustomisasi dari halaman keranjang. */
  initialItem?: CartItem
  onClose: () => void
  onAdd: (item: CartItem) => void
}

export function MenuDetailSheet({
  menu,
  toppings,
  initialItem,
  onClose,
  onAdd,
}: MenuDetailSheetProps) {
  const [variantId, setVariantId] = useState<VariantId>(initialItem?.variantId ?? 'reguler')
  const [selectedToppings, setSelectedToppings] = useState<string[]>(
    () => initialItem?.toppings?.map((topping) => topping.id) ?? [],
  )
  const [quantity, setQuantity] = useState(initialItem?.quantity ?? 1)
  const [note, setNote] = useState(initialItem?.note ?? '')
  const [isFavorite, setIsFavorite] = useState(false)

  useEffect(() => {
    const handleKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    document.addEventListener('keydown', handleKey)

    return () => {
      document.body.style.overflow = previousOverflow
      document.removeEventListener('keydown', handleKey)
    }
  }, [onClose])

  // Semua topping menu ikut tampil; yang habis ditandai disabled (FR-P04).
  const menuToppings = toppings.filter((topping) => topping.menu_id === menu.id)
  const availableToppings = menuToppings.filter((topping) => topping.is_available)
  const variant = VARIANTS.find((item) => item.id === variantId) ?? VARIANTS[0]
  const activeToppings = selectedToppings.filter((id) =>
    availableToppings.some((topping) => topping.id === id),
  )
  const chosenToppings = availableToppings.filter((topping) =>
    activeToppings.includes(topping.id),
  )
  const unitPrice =
    Number(menu.price) +
    variant.extra +
    chosenToppings.reduce((sum, topping) => sum + Number(topping.extra_price), 0)

  function toggleTopping(topping: Topping) {
    // Topping habis tidak bisa dipilih.
    if (!topping.is_available) return
    const id = topping.id
    setSelectedToppings((current) =>
      current.includes(id) ? current.filter((item) => item !== id) : [...current, id],
    )
  }

  function handleAdd() {
    onAdd({
      key: `${menu.id}|${variantId}|${[...activeToppings].sort().join(',')}`,
      menuId: menu.id,
      name: variant.extra > 0 ? `${menu.name} (Jumbo)` : menu.name,
      unitPrice,
      toppingNames: chosenToppings.map((topping) => topping.topping_name),
      quantity,
      note: note.trim(),
      menu: {
        id: menu.id,
        name: menu.name,
        description: menu.description,
        price: Number(menu.price),
        image_url: menu.image_url,
        emoji: menu.emoji,
        tone: menu.tone,
        badge: menu.badge,
        tag: menu.tag,
      },
      variantId,
      variantLabel: variant.label,
      variantExtra: variant.extra,
      toppings: chosenToppings.map((topping) => ({
        id: topping.id,
        name: topping.topping_name,
        price: Number(topping.extra_price),
      })),
    })
  }

  return (
    <div className="sheet-backdrop" onClick={onClose}>
      <section
        className="detail-sheet"
        role="dialog"
        aria-modal="true"
        aria-label={`Detail ${menu.name}`}
        onClick={(event) => event.stopPropagation()}
      >
        <header className="detail-header">
          <div className="detail-header-left">
            <button type="button" className="detail-back" onClick={onClose} aria-label="Kembali">
              <span className="material-symbols-outlined" aria-hidden="true">arrow_back</span>
            </button>
            <h1>Detail Menu</h1>
          </div>
          <div className="detail-avatar" aria-hidden="true">
            <span className="material-symbols-outlined">person</span>
          </div>
        </header>

        <div className="detail-content">
          <div
            className={`detail-hero${menu.image_url ? '' : ' has-fallback'} tone-${menu.tone}`}
          >
            {menu.image_url ? (
              <img className="detail-hero-img" src={menu.image_url} alt={menu.name} />
            ) : (
              <span className="detail-hero-fallback" aria-hidden="true">
                <MenuFallbackIcon name={menu.name} />
              </span>
            )}
            <div className="detail-hero-scrim" aria-hidden="true" />
            <div className="detail-hero-actions">
              <span className={menu.is_available ? 'detail-hero-badge' : 'detail-hero-badge danger'}>
                <span className="material-symbols-outlined" aria-hidden="true">
                  {menu.is_available ? 'eco' : 'block'}
                </span>
                {menu.badge ?? 'Bahan Segar Alami'}
              </span>
              <button
                type="button"
                className="detail-favorite"
                onClick={() => setIsFavorite((current) => !current)}
                aria-label={isFavorite ? 'Hapus dari favorit' : 'Simpan favorit'}
                aria-pressed={isFavorite}
              >
                <HeartIcon filled={isFavorite} />
              </button>
            </div>
          </div>

          <div className="detail-title-card">
            <div className="detail-title-row">
              <h2>{menu.name}</h2>
              <div className="detail-price-block">
                <strong>{formatRupiah(Number(menu.price))}</strong>
                <small>Harga dasar</small>
              </div>
            </div>
            <p className="detail-desc">{menu.description}</p>
            <div className="detail-available">
              <span className="material-symbols-outlined" aria-hidden="true">storefront</span>
              <span>Tersedia di gerai aktif</span>
            </div>
          </div>

          <div className="detail-card">
            <div className="detail-card-head">
              <div className="detail-card-title">
                <span className="material-symbols-outlined" aria-hidden="true">ramen_dining</span>
                <h3>Ukuran Porsi</h3>
              </div>
              <span className="detail-pill">Wajib (Pilih 1)</span>
            </div>
            <p className="detail-card-sub">Pilih porsi yang paling pas untukmu.</p>
            <div className="variant-grid">
              {VARIANTS.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  className={variantId === item.id ? 'variant-chip selected' : 'variant-chip'}
                  onClick={() => setVariantId(item.id)}
                >
                  <span className="material-symbols-outlined" aria-hidden="true">
                    {item.id === 'jumbo' ? 'dinner_dining' : 'ramen_dining'}
                  </span>
                  <strong>{item.label}</strong>
                  <small>{item.extra > 0 ? `+${formatRupiah(item.extra)}` : 'Gratis'}</small>
                </button>
              ))}
            </div>
          </div>

          <div className="detail-card">
            <div className="detail-card-head">
              <div className="detail-card-title">
                <span className="material-symbols-outlined" aria-hidden="true">add_circle</span>
                <h3>Topping Tambahan</h3>
              </div>
              <span className="detail-pill optional">Opsional</span>
            </div>
            <p className="detail-card-sub">Tambah kenikmatan menu favoritmu.</p>

            {menuToppings.length === 0 && (
              <p className="detail-empty">Menu ini belum punya topping.</p>
            )}

            <div className="topping-list">
              {menuToppings.map((topping) => {
                const checked = activeToppings.includes(topping.id)
                const available = topping.is_available
                return (
                  <label
                    key={topping.id}
                    className={[
                      'topping-row',
                      checked ? 'checked' : '',
                      available ? '' : 'unavailable',
                    ]
                      .filter(Boolean)
                      .join(' ')}
                  >
                    <input
                      type="checkbox"
                      checked={checked}
                      disabled={!available}
                      onChange={() => toggleTopping(topping)}
                    />
                    <span className="topping-check" aria-hidden="true">
                      {checked ? '✓' : ''}
                    </span>
                    <span className="topping-name">{topping.topping_name}</span>
                    <span className="topping-price">
                      {!available ? (
                        <small className="sold-out">Habis</small>
                      ) : Number(topping.extra_price) > 0 ? (
                        `+${formatRupiah(Number(topping.extra_price))}`
                      ) : (
                        'Gratis'
                      )}
                    </span>
                  </label>
                )
              })}
            </div>
          </div>

          <div className="detail-card">
            <div className="detail-card-head">
              <div className="detail-card-title">
                <span className="material-symbols-outlined" aria-hidden="true">edit_note</span>
                <h3>Catatan Khusus</h3>
              </div>
              <span className="detail-pill optional">Opsional</span>
            </div>
            <p className="detail-card-sub">Sampaikan preferensi penyajian pada koki kami.</p>
            <textarea
              className="detail-note"
              rows={3}
              maxLength={140}
              placeholder="Contoh: kuah dipisah, daun bawang banyakin, minyak wijen sedikit..."
              value={note}
              onChange={(event) => setNote(event.target.value)}
            />
            <span className="detail-note-count">{note.length}/140</span>
          </div>
        </div>

        <div className="sheet-footer detail-action-bar">
          <div className="detail-qty">
            <button
              type="button"
              onClick={() => setQuantity(Math.max(1, quantity - 1))}
              aria-label="Kurangi jumlah"
              disabled={quantity <= 1}
            >
              <span className="material-symbols-outlined" aria-hidden="true">remove</span>
            </button>
            <span>{quantity}</span>
            <button
              type="button"
              onClick={() => setQuantity(quantity + 1)}
              aria-label="Tambah jumlah"
            >
              <span className="material-symbols-outlined" aria-hidden="true">add</span>
            </button>
          </div>
          <button type="button" className="add-to-cart" onClick={handleAdd}>
            <span className="add-to-cart-main">
              <span className="material-symbols-outlined" aria-hidden="true">shopping_bag</span>
              <span>{initialItem ? 'Simpan perubahan' : 'Tambah Pesanan'}</span>
            </span>
            <span className="add-to-cart-total">{formatRupiah(unitPrice * quantity)}</span>
          </button>
        </div>
      </section>
    </div>
  )
}
