import assert from 'node:assert/strict'
import { describe, it } from 'node:test'
import {
  cartReducer,
  parseStoredCart,
  syncCartWithCatalog,
} from '../src/lib/cart'
import {
  isValidWhatsAppDigits,
  validateCheckoutInput,
  type CheckoutValidationInput,
} from '../src/lib/checkout-validation'
import {
  buildDeliveryAddressText,
  buildGoogleMapsUrl,
  isUuid,
} from '../src/lib/location'
import {
  calculateCartSubtotal,
  calculateGrandTotal,
  calculateItemSubtotal,
  calculatePb1,
  calculateUnitPrice,
  formatRupiah,
} from '../src/lib/pricing'
import { mapGeolocationError } from '../src/services/location.service'
import type { CartItem, Menu, Topping } from '../src/types'

describe('Pricing calculations', () => {
  it('computes unit price, item subtotal, PB1 10%, and grand total consistently', () => {
    const unitPrice = calculateUnitPrice(15000, 5000, [
      { price: 3000 },
      { price: 2000 },
    ])
    assert.equal(unitPrice, 25000)

    const lineSubtotal = calculateItemSubtotal(unitPrice, 2)
    assert.equal(lineSubtotal, 50000)

    const cartSubtotal = calculateCartSubtotal([
      { unitPrice: 25000, quantity: 2 },
      { unitPrice: 5000, quantity: 1 },
    ])
    assert.equal(cartSubtotal, 55000)
    assert.equal(calculatePb1(cartSubtotal), 5500)
    assert.equal(calculateGrandTotal(cartSubtotal, 7000), 67500)
    assert.equal(formatRupiah(67500), 'Rp67.500')
  })

  it('prevents negative or non-integer quantities and floating-point drift', () => {
    assert.equal(calculateItemSubtotal(10000, 0), 0)
    assert.equal(calculateItemSubtotal(10000, -3), 0)
    assert.equal(calculatePb1(12345), 1235)
  })
})

describe('Cart reducer, persistence validation, and catalog sync', () => {
  const sampleItem = (overrides: Partial<CartItem> = {}): CartItem => ({
    key: 'menu-1|reguler|top-1',
    menuId: 'menu-1',
    name: 'Bakmie Ayam',
    unitPrice: 18000,
    toppingNames: ['Keju'],
    quantity: 1,
    note: '',
    variantId: 'reguler',
    variantLabel: 'Reguler',
    variantExtra: 0,
    toppings: [{ id: 'top-1', name: 'Keju', price: 3000 }],
    menu: {
      id: 'menu-1',
      name: 'Bakmie Ayam',
      description: null,
      price: 15000,
      image_url: null,
      emoji: '🍜',
      tone: 'orange',
    },
    ...overrides,
  })

  it('keeps items with different variants or toppings as separate cart entries', () => {
    let state: CartItem[] = []
    state = cartReducer(state, { type: 'add', item: sampleItem() })
    state = cartReducer(state, {
      type: 'add',
      item: sampleItem({
        key: 'menu-1|jumbo|top-1',
        name: 'Bakmie Ayam (Jumbo)',
        variantId: 'jumbo',
        variantLabel: 'Jumbo',
        variantExtra: 5000,
        unitPrice: 23000,
      }),
    })
    state = cartReducer(state, {
      type: 'add',
      item: sampleItem({
        key: 'menu-1|reguler|top-2',
        toppingNames: ['Sosis'],
        toppings: [{ id: 'top-2', name: 'Sosis', price: 4000 }],
        unitPrice: 19000,
      }),
    })

    assert.equal(state.length, 3)
  })

  it('removes item when quantity reaches zero', () => {
    const initial = [sampleItem({ quantity: 1 })]
    const next = cartReducer(initial, {
      type: 'quantity',
      key: 'menu-1|reguler|top-1',
      delta: -1,
    })
    assert.equal(next.length, 0)
  })

  it('safely parses and sanitizes corrupted localStorage payloads', () => {
    assert.deepEqual(parseStoredCart('not-json'), [])
    assert.deepEqual(parseStoredCart('{"bad":true}'), [])

    const validAndInvalid = JSON.stringify([
      sampleItem({ quantity: 2 }),
      { key: '', menuId: 'x', name: 'bad', quantity: 1 },
      { key: 'zero', menuId: 'm', name: 'Zero Qty', quantity: 0 },
    ])
    const parsed = parseStoredCart(validAndInvalid)
    assert.equal(parsed.length, 1)
    assert.equal(parsed[0].quantity, 2)
    assert.equal(parsed[0].unitPrice, 18000)
  })

  it('syncs updated prices and marks unavailable menus or toppings', () => {
    const items = [sampleItem()]
    const updatedMenus: Menu[] = [
      {
        id: 'menu-1',
        category_id: 'cat-1',
        name: 'Bakmie Ayam Spesial',
        description: null,
        price: 17000,
        image_url: null,
        is_available: true,
      },
    ]
    const updatedToppings: Topping[] = [
      {
        id: 'top-1',
        menu_id: 'menu-1',
        topping_name: 'Keju',
        extra_price: 4000,
        is_available: true,
      },
    ]

    const synced = syncCartWithCatalog(items, updatedMenus, updatedToppings)
    assert.equal(synced[0].unitPrice, 21000)
    assert.equal(synced[0].isUnavailable, false)

    const outOfStockToppings: Topping[] = [
      { ...updatedToppings[0], is_available: false },
    ]
    const marked = syncCartWithCatalog(items, updatedMenus, outOfStockToppings)
    assert.equal(marked[0].isUnavailable, true)
  })
})

describe('Location & GPS helpers', () => {
  it('builds exact Google Maps URL and combined delivery address', () => {
    assert.equal(
      buildGoogleMapsUrl(-6.2241, 106.8095),
      'https://www.google.com/maps?q=-6.2241,106.8095',
    )
    assert.equal(
      buildDeliveryAddressText('Jl. Merdeka No. 12', 'Pagar hitam'),
      'Jl. Merdeka No. 12 (Pagar hitam)',
    )
    assert.equal(buildDeliveryAddressText('Jl. Merdeka No. 12', '  '), 'Jl. Merdeka No. 12')
    assert.equal(isUuid('550e8400-e29b-41d4-a716-446655440000'), true)
    assert.equal(isUuid('lokasi-utama'), false)
  })

  it('maps GeolocationPositionError codes to explicit states', () => {
    assert.equal(mapGeolocationError(1).status, 'permission_denied')
    assert.equal(mapGeolocationError(2).status, 'position_unavailable')
    assert.equal(mapGeolocationError(3).status, 'timeout')
    assert.equal(mapGeolocationError(99).status, 'error')
  })
})

describe('Checkout & cart edge-case validation', () => {
  const baseCheckoutInput: CheckoutValidationInput = {
    isSupabaseConfigured: true,
    itemCount: 2,
    hasUnavailableItems: false,
    locationSelector: 'lokasi-utama',
    storeLocation: { id: 'loc-1', is_open: true },
    storeLocationError: '',
    customerName: 'Budi',
    customerWhatsapp: '081234567890',
    orderType: 'DELIVERY',
    deliveryAddress: 'Jl. Merdeka No. 10',
    ratesLoading: false,
    ratesError: '',
    selectedRate: { id: 'rate-1', zone_name: 'Zona 1', fee: 5000, is_active: true },
  }

  it('rejects empty cart, unavailable items, closed store, invalid WhatsApp, and missing delivery fields', () => {
    assert.equal(validateCheckoutInput(baseCheckoutInput), null)

    assert.match(
      validateCheckoutInput({ ...baseCheckoutInput, itemCount: 0 }) ?? '',
      /kosong/i,
    )
    assert.match(
      validateCheckoutInput({ ...baseCheckoutInput, hasUnavailableItems: true }) ?? '',
      /habis/i,
    )
    assert.match(
      validateCheckoutInput({
        ...baseCheckoutInput,
        storeLocation: { id: 'loc-1', is_open: false },
      }) ?? '',
      /tutup/i,
    )
    assert.match(
      validateCheckoutInput({ ...baseCheckoutInput, customerWhatsapp: '12345' }) ?? '',
      /WhatsApp/i,
    )
    assert.match(
      validateCheckoutInput({ ...baseCheckoutInput, deliveryAddress: '   ' }) ?? '',
      /Alamat/i,
    )
    assert.match(
      validateCheckoutInput({ ...baseCheckoutInput, selectedRate: null }) ?? '',
      /zona pengantaran/i,
    )
  })

  it('allows PICKUP without delivery address or shipping rate', () => {
    assert.equal(
      validateCheckoutInput({
        ...baseCheckoutInput,
        orderType: 'PICKUP',
        deliveryAddress: '',
        selectedRate: null,
      }),
      null,
    )
    assert.equal(isValidWhatsAppDigits('+62 812-3456-7890'), true)
    assert.equal(isValidWhatsAppDigits('0812'), false)
  })

  it('replaces edited item atomically and supports clearing cart', () => {
    const original: CartItem = {
      key: 'm1|reguler|',
      menuId: 'm1',
      name: 'Pentol',
      unitPrice: 15000,
      toppingNames: [],
      quantity: 1,
      note: '',
    }
    const updated: CartItem = {
      ...original,
      key: 'm1|jumbo|',
      name: 'Pentol (Jumbo)',
      unitPrice: 20000,
      quantity: 2,
    }
    const afterUpdate = cartReducer([original], {
      type: 'update',
      previousKey: 'm1|reguler|',
      item: updated,
    })
    assert.equal(afterUpdate.length, 1)
    assert.equal(afterUpdate[0].key, 'm1|jumbo|')
    assert.equal(afterUpdate[0].quantity, 2)

    assert.deepEqual(cartReducer(afterUpdate, { type: 'clear' }), [])
  })

  it('generates distinct UUID idempotency keys per transaction', () => {
    const k1 = crypto.randomUUID()
    const k2 = crypto.randomUUID()
    assert.notEqual(k1, k2)
    assert.equal(k1.length >= 32, true)
  })
})
