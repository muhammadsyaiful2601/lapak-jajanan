import { useCallback, useEffect, useMemo, useReducer, type ReactNode } from 'react'
import { cartReducer, parseStoredCart } from '../lib/cart'
import { calculateCartSubtotal } from '../lib/pricing'
import { CartContext, type CartContextValue } from './cart-context'
import type { CartItem, Menu, Topping } from '../types'

const STORAGE_KEY = 'lapak-jajanan-cart'

function loadCart(): CartItem[] {
  try {
    const saved = localStorage.getItem(STORAGE_KEY)
    const parsed = parseStoredCart(saved)
    if (saved && parsed.length === 0) {
      localStorage.removeItem(STORAGE_KEY)
    }
    return parsed
  } catch {
    localStorage.removeItem(STORAGE_KEY)
    return []
  }
}

export function CartProvider({ children }: { children: ReactNode }) {
  const [items, dispatch] = useReducer(cartReducer, undefined, loadCart)

  useEffect(() => {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(items))
    } catch {
      // Abaikan jika storage browser penuh atau dibatasi.
    }
  }, [items])

  const syncWithCatalog = useCallback(
    (menus: readonly Menu[], toppings: readonly Topping[]) => {
      dispatch({ type: 'sync_catalog', menus: [...menus], toppings: [...toppings] })
    },
    [],
  )

  const value = useMemo<CartContextValue>(() => {
    return {
      items,
      subtotal: calculateCartSubtotal(items),
      totalQuantity: items.reduce((sum, item) => sum + item.quantity, 0),
      hasUnavailableItems: items.some((item) => item.isUnavailable),
      addItem: (item) => dispatch({ type: 'add', item }),
      updateItem: (previousKey, item) =>
        dispatch({ type: 'update', previousKey, item }),
      removeItem: (key) => dispatch({ type: 'remove', key }),
      changeQuantity: (key, delta) => dispatch({ type: 'quantity', key, delta }),
      setNote: (key, note) => dispatch({ type: 'note', key, note }),
      syncWithCatalog,
      clear: () => dispatch({ type: 'clear' }),
    }
  }, [items, syncWithCatalog])

  return <CartContext.Provider value={value}>{children}</CartContext.Provider>
}
