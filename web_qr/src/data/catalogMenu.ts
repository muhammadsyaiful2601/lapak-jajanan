import type { Menu, MenuTone } from '../types'

export interface CatalogMenu extends Menu {
  emoji: string
  tone: MenuTone
  badge?: string
  tag?: string
}

const TONE_BY_NAME: Record<string, CatalogMenu['tone']> = {
  pentol: 'red',
  mie: 'orange',
  keripik: 'yellow',
  pisang: 'yellow',
  es: 'brown',
}

export function toCatalogMenu(menu: Menu): CatalogMenu {
  const firstWord = menu.name.toLowerCase().split(' ')[0] ?? ''
  return {
    ...menu,
    emoji: 'ðŸ¢',
    tone: TONE_BY_NAME[firstWord] ?? 'orange',
    badge: menu.is_available ? undefined : 'Stok habis',
  }
}
