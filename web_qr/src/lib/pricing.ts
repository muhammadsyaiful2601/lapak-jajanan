import type { CartTopping, VariantId } from '../types'

/** PB1 (Pajak Barang dan Jasa Restoran) yang ditampilkan di keranjang & checkout. */
export const PB1_RATE = 0.1

export interface MenuVariantOption {
  id: VariantId
  label: string
  extra: number
}

export const MENU_VARIANTS: readonly MenuVariantOption[] = [
  { id: 'reguler', label: 'Reguler', extra: 0 },
  { id: 'jumbo', label: 'Jumbo', extra: 5000 },
] as const

export function getVariantOption(variantId?: VariantId): MenuVariantOption {
  return MENU_VARIANTS.find((variant) => variant.id === variantId) ?? MENU_VARIANTS[0]
}

/** Konversi nilai ke bilangan bulat rupiah non-negatif untuk mencegah floating-point drift. */
export function toMoneyInt(value: number): number {
  if (!Number.isFinite(value) || value < 0) return 0
  return Math.round(value)
}

export function formatRupiah(value: number): string {
  return `Rp${toMoneyInt(value).toLocaleString('id-ID')}`
}

export function calculateUnitPrice(
  basePrice: number,
  variantExtra = 0,
  toppings: readonly Pick<CartTopping, 'price'>[] = [],
): number {
  const base = toMoneyInt(Number(basePrice))
  const extra = toMoneyInt(Number(variantExtra))
  const toppingTotal = toppings.reduce(
    (sum, topping) => sum + toMoneyInt(Number(topping.price)),
    0,
  )
  return base + extra + toppingTotal
}

export function calculateItemSubtotal(unitPrice: number, quantity: number): number {
  const safeQty = Number.isInteger(quantity) && quantity > 0 ? quantity : 0
  return toMoneyInt(unitPrice) * safeQty
}

export function calculateCartSubtotal(
  items: readonly { unitPrice: number; quantity: number }[],
): number {
  return items.reduce(
    (sum, item) => sum + calculateItemSubtotal(item.unitPrice, item.quantity),
    0,
  )
}

export function calculatePb1(subtotal: number): number {
  return Math.round(toMoneyInt(subtotal) * PB1_RATE)
}

export function calculateGrandTotal(subtotal: number, shippingFee = 0): number {
  const safeSubtotal = toMoneyInt(subtotal)
  const safeShipping = toMoneyInt(shippingFee)
  return safeSubtotal + calculatePb1(safeSubtotal) + safeShipping
}
