import { createContext } from 'react'
import type { CartItem, Menu, Topping } from '../types'

export interface CartContextValue {
  items: CartItem[]
  subtotal: number
  totalQuantity: number
  hasUnavailableItems: boolean
  addItem: (item: CartItem) => void
  updateItem: (previousKey: string, item: CartItem) => void
  removeItem: (key: string) => void
  changeQuantity: (key: string, delta: number) => void
  setNote: (key: string, note: string) => void
  syncWithCatalog: (menus: readonly Menu[], toppings: readonly Topping[]) => void
  clear: () => void
}

export const CartContext = createContext<CartContextValue | null>(null)
