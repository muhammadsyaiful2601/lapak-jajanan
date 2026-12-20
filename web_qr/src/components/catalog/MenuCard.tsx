import { Plus } from 'lucide-react'
import type { CatalogMenu } from '../../data/catalogMenu'
import { formatRupiah } from '../../lib/supabase'
import { MenuFallbackIcon } from './MenuFallbackIcon'

interface MenuCardProps {
  menu: CatalogMenu
  onSelect: (menu: CatalogMenu) => void
}

export function MenuCard({ menu, onSelect }: MenuCardProps) {
  return (
    <article className={menu.is_available ? 'menu-row' : 'menu-row sold-out'}>
      <button
        type="button"
        className="menu-card-media"
        onClick={() => onSelect(menu)}
        disabled={!menu.is_available}
        aria-label={`Lihat detail ${menu.name}`}
      >
        <div
          className={`menu-photo${menu.image_url ? '' : ' fallback'} tone-${menu.tone}`}
        >
          {menu.image_url ? (
            <img className="menu-photo-img" src={menu.image_url} alt={menu.name} />
          ) : (
            <span className="menu-photo-fallback" aria-hidden="true">
              <MenuFallbackIcon name={menu.name} />
            </span>
          )}
          {menu.badge && (
            <span className={menu.is_available ? 'menu-badge' : 'menu-badge danger'}>
              {menu.badge}
            </span>
          )}
        </div>
      </button>

      <div className="menu-card-body">
        <button
          type="button"
          className="menu-card-info"
          onClick={() => onSelect(menu)}
          disabled={!menu.is_available}
          aria-label={`Lihat detail ${menu.name}`}
        >
          <h3 className="menu-name">{menu.name}</h3>
          <p className="menu-desc">{menu.description}</p>
        </button>

        <div className="menu-card-foot">
          <span className="menu-price">{formatRupiah(Number(menu.price))}</span>
          <button
            type="button"
            className="add-button"
            onClick={() => onSelect(menu)}
            disabled={!menu.is_available}
          >
            {menu.is_available && <Plus size={14} strokeWidth={2.25} aria-hidden="true" />}
            {menu.is_available ? 'Tambah' : 'Habis'}
          </button>
        </div>
      </div>
    </article>
  )
}
