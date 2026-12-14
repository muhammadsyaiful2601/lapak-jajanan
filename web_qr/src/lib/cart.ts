import { toCatalogMenu } from '../data/mockCatalog'
import {
  calculateUnitPrice,
  getVariantOption,
  toMoneyInt,
} from './pricing'
import type { CartItem, CartTopping, Menu, Topping, VariantId } from '../types'

export type CartAction =
  | { type: 'add'; item: CartItem }
  | { type: 'update'; previousKey: string; item: CartItem }
  | { type: 'remove'; key: string }
  | { type: 'quantity'; key: string; delta: number }
  | { type: 'note'; key: string; note: string }
  | { type: 'sync_catalog'; menus: Menu[]; toppings: Topping[] }
  | { type: 'replace'; items: CartItem[] }
  | { type: 'clear' }

function isValidVariantId(value: unknown): value is VariantId {
  return value === 'reguler' || value === 'jumbo'
}

function sanitizeToppings(raw: unknown): CartTopping[] {
  if (!Array.isArray(raw)) return []
  const result: CartTopping[] = []
  for (const entry of raw) {
    if (!entry || typeof entry !== 'object') continue
    const record = entry as Record<string, unknown>
    if (typeof record.id !== 'string' || typeof record.name !== 'string') continue
    result.push({
      id: record.id,
      name: record.name,
      price: toMoneyInt(Number(record.price ?? 0)),
    })
  }
  return result
}

export function sanitizeCartItem(raw: unknown): CartItem | null {
  if (!raw || typeof raw !== 'object') return null
  const record = raw as Record<string, unknown>

  if (
    typeof record.key !== 'string' ||
    !record.key.trim() ||
    typeof record.menuId !== 'string' ||
    !record.menuId.trim() ||
    typeof record.name !== 'string' ||
    !record.name.trim()
  ) {
    return null
  }

  const quantity = Number(record.quantity)
  if (!Number.isInteger(quantity) || quantity <= 0) {
    return null
  }

  const toppings = sanitizeToppings(record.toppings)
  const variantId: VariantId = isValidVariantId(record.variantId)
    ? record.variantId
    : record.name.endsWith(' (Jumbo)')
      ? 'jumbo'
      : 'reguler'
  const variant = getVariantOption(variantId)

  const menuRecord =
    record.menu && typeof record.menu === 'object'
      ? (record.menu as Record<string, unknown>)
      : null

  const basePrice = menuRecord
    ? toMoneyInt(Number(menuRecord.price ?? 0))
    : Math.max(
        0,
        toMoneyInt(Number(record.unitPrice ?? 0)) -
          variant.extra -
          toppings.reduce((sum, item) => sum + item.price, 0),
      )

  const unitPrice = calculateUnitPrice(basePrice, variant.extra, toppings)

  return {
    key: record.key,
    menuId: record.menuId,
    name: record.name,
    unitPrice,
    toppingNames: toppings.length > 0
      ? toppings.map((t) => t.name)
      : Array.isArray(record.toppingNames)
        ? record.toppingNames.filter((n): n is string => typeof n === 'string')
        : [],
    quantity,
    note: typeof record.note === 'string' ? record.note : '',
    menu: menuRecord
      ? {
          id: typeof menuRecord.id === 'string' ? menuRecord.id : record.menuId,
          name: typeof menuRecord.name === 'string' ? menuRecord.name : record.name,
          description:
            typeof menuRecord.description === 'string' ? menuRecord.description : null,
          price: basePrice,
          image_url:
            typeof menuRecord.image_url === 'string' ? menuRecord.image_url : null,
          emoji: typeof menuRecord.emoji === 'string' ? menuRecord.emoji : '🍢',
          tone:
            menuRecord.tone === 'orange' ||
            menuRecord.tone === 'red' ||
            menuRecord.tone === 'green' ||
            menuRecord.tone === 'yellow' ||
            menuRecord.tone === 'brown'
              ? menuRecord.tone
              : 'orange',
          badge: typeof menuRecord.badge === 'string' ? menuRecord.badge : undefined,
          tag: typeof menuRecord.tag === 'string' ? menuRecord.tag : undefined,
        }
      : undefined,
    variantId,
    variantLabel: variant.label,
    variantExtra: variant.extra,
    toppings,
    isUnavailable: Boolean(record.isUnavailable),
    unavailableReason:
      typeof record.unavailableReason === 'string' ? record.unavailableReason : undefined,
  }
}

export function parseStoredCart(raw: string | null): CartItem[] {
  if (!raw) return []
  try {
    const parsed: unknown = JSON.parse(raw)
    if (!Array.isArray(parsed)) return []
    return parsed
      .map(sanitizeCartItem)
      .filter((item): item is CartItem => item !== null)
  } catch {
    return []
  }
}

export function syncCartWithCatalog(
  items: CartItem[],
  menus: readonly Menu[],
  toppings: readonly Topping[],
): CartItem[] {
  if (menus.length === 0) return items

  const menuMap = new Map(menus.map((menu) => [menu.id, menu]))
  const toppingMap = new Map(toppings.map((topping) => [topping.id, topping]))

  return items.map((item) => {
    const latestMenu = menuMap.get(item.menuId)
    if (!latestMenu || !latestMenu.is_available) {
      return {
        ...item,
        isUnavailable: true,
        unavailableReason: !latestMenu
          ? 'Menu sudah tidak tersedia di katalog.'
          : 'Menu sedang habis.',
      }
    }

    const currentToppings = item.toppings ?? []
    let unavailableToppingName: string | null = null
    const updatedToppings: CartTopping[] = currentToppings.map((chosen) => {
      const latestTopping = toppingMap.get(chosen.id)
      if (!latestTopping || !latestTopping.is_available) {
        unavailableToppingName = chosen.name
        return chosen
      }
      return {
        id: latestTopping.id,
        name: latestTopping.topping_name,
        price: toMoneyInt(Number(latestTopping.extra_price)),
      }
    })

    if (unavailableToppingName) {
      return {
        ...item,
        isUnavailable: true,
        unavailableReason: `Topping "${unavailableToppingName}" sedang habis.`,
      }
    }

    const variant = getVariantOption(item.variantId)
    const catalogMenu = toCatalogMenu(latestMenu)
    const unitPrice = calculateUnitPrice(
      Number(latestMenu.price),
      variant.extra,
      updatedToppings,
    )

    return {
      ...item,
      name:
        variant.extra > 0
          ? `${latestMenu.name} (${variant.label})`
          : latestMenu.name,
      unitPrice,
      toppingNames: updatedToppings.map((t) => t.name),
      toppings: updatedToppings,
      variantId: variant.id,
      variantLabel: variant.label,
      variantExtra: variant.extra,
      menu: {
        id: catalogMenu.id,
        name: catalogMenu.name,
        description: catalogMenu.description,
        price: toMoneyInt(Number(latestMenu.price)),
        image_url: catalogMenu.image_url,
        emoji: catalogMenu.emoji,
        tone: catalogMenu.tone,
        badge: catalogMenu.badge,
        tag: catalogMenu.tag,
      },
      isUnavailable: false,
      unavailableReason: undefined,
    }
  })
}

export function cartReducer(state: CartItem[], action: CartAction): CartItem[] {
  switch (action.type) {
    case 'add': {
      const safeQty = Math.max(1, Math.floor(action.item.quantity))
      const normalizedItem: CartItem = { ...action.item, quantity: safeQty }
      const existing = state.find((item) => item.key === normalizedItem.key)
      if (existing) {
        return state.map((item) =>
          item.key === normalizedItem.key
            ? {
                ...normalizedItem,
                quantity: item.quantity + safeQty,
                note: normalizedItem.note || item.note,
              }
            : item,
        )
      }
      return [...state, normalizedItem]
    }
    case 'update': {
      const withoutOld = state.filter((item) => item.key !== action.previousKey)
      return cartReducer(withoutOld, { type: 'add', item: action.item })
    }
    case 'remove':
      return state.filter((item) => item.key !== action.key)
    case 'quantity':
      return state
        .map((item) =>
          item.key === action.key
            ? { ...item, quantity: item.quantity + action.delta }
            : item,
        )
        .filter((item) => item.quantity > 0)
    case 'note':
      return state.map((item) =>
        item.key === action.key ? { ...item, note: action.note } : item,
      )
    case 'sync_catalog':
      return syncCartWithCatalog(state, action.menus, action.toppings)
    case 'replace':
      return action.items
    case 'clear':
      return []
  }
}
