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
  calculateCartSubtotal,
  calculateGrandTotal,
  calculateItemSubtotal,
  calculateUnitPrice,
  formatRupiah,
} from '../src/lib/pricing'
import { calculateShippingFeePerKm } from '../src/lib/distance'
import type { CartItem, Menu, Topping } from '../src/types'

describe('Pricing calculations', () => {
  it('computes unit price, item subtotal, and grand total with shipping only', () => {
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
    assert.equal(calculateGrandTotal(cartSubtotal, 7000), 62000)
    assert.equal(formatRupiah(62000), 'Rp62.000')
  })

  it('keeps large rupiah prices as-is without multiplying by 1000', () => {
    assert.equal(calculateItemSubtotal(180000, 1), 180000)
    assert.equal(calculateCartSubtotal([{ unitPrice: 180000, quantity: 1 }]), 180000)
    assert.equal(formatRupiah(180000), 'Rp180.000')
  })

  it('prevents negative or non-integer quantities and floating-point drift', () => {
    assert.equal(calculateItemSubtotal(10000, 0), 0)
    assert.equal(calculateItemSubtotal(10000, -3), 0)
    assert.equal(calculateGrandTotal(12345), 12345)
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

  it('keeps unavailable, deleted, or missing menu lines with checkout guidance', () => {
    const item = sampleItem()
    const unavailable = syncCartWithCatalog(
      [item],
      [
        {
          id: 'menu-1',
          category_id: 'cat-1',
          name: 'Bakmie Ayam',
          description: null,
          price: 15000,
          image_url: null,
          is_available: false,
        },
      ],
      [],
    )
    const missing = syncCartWithCatalog([item], [], [])
    const deleted = syncCartWithCatalog(
      [item],
      [
        {
          id: 'menu-1',
          category_id: 'cat-1',
          name: 'Bakmie Ayam',
          description: null,
          price: 15000,
          image_url: null,
          is_available: true,
          is_deleted: true,
        },
      ],
      [],
    )
    const expectedReason =
      'Menu ini tidak tersedia lagi, harap pilih menu lainnya.'

    assert.equal(unavailable[0].isUnavailable, true)
    assert.equal(unavailable[0].unavailableReason, expectedReason)
    assert.equal(missing[0].isUnavailable, true)
    assert.equal(missing[0].unavailableReason, expectedReason)
    assert.equal(deleted[0].isUnavailable, true)
    assert.equal(deleted[0].unavailableReason, expectedReason)
  })
})

describe('Per-kilometer delivery calculation', () => {
  const settings = {
    baseFee: 2000,
    feePerKm: 2000,
    distanceMultiplier: 1,
    maxKm: 10,
  }

  it('uses base fee for the first kilometer and rounds extra distance up', () => {
    const samePoint = calculateShippingFeePerKm({
      settings,
      storeLat: -6,
      storeLng: 106,
      customerLat: -6,
      customerLng: 106,
    })
    assert.equal(samePoint.shippingFee, 2000)

    const extraKm = calculateShippingFeePerKm({
      settings,
      storeLat: -6,
      storeLng: 106,
      customerLat: -6,
      customerLng: 106 + 1.2 / 111,
    })
    assert.ok(Math.abs(extraKm.distanceKm - 1.2) < 0.01)
    assert.equal(extraKm.shippingFee, 4000)
    assert.equal(extraKm.error, null)
  })

  it('rejects delivery beyond the maximum radius', () => {
    const result = calculateShippingFeePerKm({
      settings,
      storeLat: -6,
      storeLng: 106,
      customerLat: -6,
      customerLng: 106 + 11 / 111,
    })
    assert.equal(result.isWithinMaxKm, false)
    assert.equal(result.shippingFee, 0)
    assert.match(result.error ?? '', /melebihi batas/i)
  })
})

describe('Checkout & cart edge-case validation', () => {
  const baseCheckoutInput: CheckoutValidationInput = {
    isSupabaseConfigured: true,
    itemCount: 2,
    hasUnavailableItems: false,
    locationSelector: 'lokasi-utama',
    now: new Date('2027-01-01T03:00:00.000Z'),
    storeLocation: {
      id: 'loc-1',
      is_open: true,
      name: 'Gerai Utama',
      open_time: '08:00',
      close_time: '22:00',
    },
    storeLocationError: '',
    customerName: 'Budi',
    customerWhatsapp: '081234567890',
    orderType: 'DELIVERY',
    deliveryAddress: 'Jl. Merdeka No. 10',
    deliveryLandmark: 'Dekat masjid',
    deliverySettingsLoading: false,
    deliverySettingsError: '',
    allowClosedStore: false,
    deliveryCalc: {
      distanceKm: 2.2,
      shippingFee: 6000,
      isWithinMaxKm: true,
      error: null,
    },
  }

  function getValidationMessage(input: CheckoutValidationInput): string | null {
    const result = validateCheckoutInput(input)
    if (result.ok) return null
    return 'error' in result ? result.error : result.apology
  }

  it('rejects empty cart, unavailable items, closed store, invalid WhatsApp, and missing delivery fields', () => {
    assert.equal(getValidationMessage(baseCheckoutInput), null)

    assert.match(
      getValidationMessage({ ...baseCheckoutInput, itemCount: 0 }) ?? '',
      /kosong/i,
    )
    assert.equal(
      getValidationMessage({ ...baseCheckoutInput, hasUnavailableItems: true }),
      'Menu ini tidak tersedia lagi, harap pilih menu lainnya.',
    )
    assert.match(
      getValidationMessage({
        ...baseCheckoutInput,
        storeLocation: {
          id: 'loc-1',
          is_open: false,
          name: 'Gerai Utama',
          open_time: '08:00',
          close_time: '22:00',
        },
      }) ?? '',
      /tutup/i,
    )
    assert.match(
      getValidationMessage({ ...baseCheckoutInput, customerWhatsapp: '12345' }) ?? '',
      /WhatsApp/i,
    )
    assert.match(
      getValidationMessage({ ...baseCheckoutInput, deliveryAddress: '   ' }) ?? '',
      /Alamat/i,
    )
    assert.match(
      getValidationMessage({ ...baseCheckoutInput, deliveryLandmark: '   ' }) ?? '',
      /Patokan/i,
    )
    assert.match(
      getValidationMessage({
        ...baseCheckoutInput,
        deliveryLandmark: 'x'.repeat(500),
      }) ?? '',
      /maksimal 500 karakter/i,
    )
    assert.match(
      getValidationMessage({
        ...baseCheckoutInput,
        deliverySettingsLoading: true,
      }) ?? '',
      /Tunggu/i,
    )
    assert.match(
      getValidationMessage({
        ...baseCheckoutInput,
        deliverySettingsError: 'koneksi gagal',
      }) ?? '',
      /tidak tersedia/i,
    )
    assert.match(
      getValidationMessage({
        ...baseCheckoutInput,
        deliveryCalc: {
          distanceKm: 12,
          shippingFee: 0,
          isWithinMaxKm: false,
          error: 'Jarak 12.0 km melebihi batas pengantaran 10.0 km.',
        },
      }) ?? '',
      /melebihi batas/i,
    )
  })

  it('allows PICKUP without delivery address or shipping calculation', () => {
    assert.equal(
      getValidationMessage({
        ...baseCheckoutInput,
        orderType: 'PICKUP',
        deliveryAddress: '',
        deliveryLandmark: '',
        deliveryCalc: null,
      }),
      null,
    )
    assert.equal(isValidWhatsAppDigits('+62 812-3456-7890'), true)
    assert.equal(isValidWhatsAppDigits('0812'), false)
  })

  it('uses the operational-hours result for the preorder checkout prompt', () => {
    const input = {
      ...baseCheckoutInput,
      now: new Date('2027-01-01T08:15:00.000Z'),
      storeLocation: {
        ...baseCheckoutInput.storeLocation!,
        open_time: '12:00',
        close_time: '15:00',
      },
    }

    const result = validateCheckoutInput(input)
    assert.equal(result.ok, false)
    assert.equal('closedStore' in result && result.closedStore, true)
    assert.match('apology' in result ? result.apology : '', /Tutup • Mode PO/i)
    assert.deepEqual(
      validateCheckoutInput({ ...input, allowClosedStore: true }),
      { ok: true },
    )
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
})
