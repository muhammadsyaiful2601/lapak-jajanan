# Dokumentasi API Edge Function — Lapak Jajanan

Semua Edge Function di-host di Supabase dan dipanggil melalui:

```
POST https://<project-ref>.supabase.co/functions/v1/<nama-fungsi>
```

Base path semua fungsi: `/functions/v1/`.

CORS dikonfigurasi di `supabase/functions/_shared/http.ts`. Origin yang diizinkan default:
- `https://lapak-jajanan.vercel.app`
- `http://localhost:5173`
- `http://localhost:4173`
- `http://127.0.0.1:5173`
- `http://127.0.0.1:4173`

Origin tambahan bisa ditambahkan lewat secret `APP_ORIGIN` atau `ALLOWED_ORIGIN` (dipisahkan koma). Wildcard `*` tidak pernah diizinkan.

Setiap fungsi dikenai rate limit 10 request per menit per IP.

---

## 1. create-online-order

**Endpoint:** `POST /functions/v1/create-online-order`  
**Deskripsi:** Membuat pesanan online (CASH atau QRIS) dari web storefront. Simpan order + order_items secara atomik via RPC `create_online_order`. Untuk QRIS, membuat charge Midtrans (atau mode mock).

### Request Body

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `ticket_code` | string | Yes | 6–20 karakter alfanumerik/tanda hubung (contoh: `TKT-101`) |
| `location_id` | string | Yes | UUID lokasi atau slug gerai (QR link) |
| `order_type` | string | Yes | `DELIVERY` atau `PICKUP` |
| `payment_method` | string | Yes | `CASH` atau `QRIS` (default `QRIS`) |
| `customer_name` | string | Yes | Minimal 2 karakter |
| `customer_whatsapp` | string | Yes | 9–15 digit |
| `delivery_address` | string | Delivery only | Maksimal 500 karakter |
| `delivery_lat` | number | Delivery only | Koordinat latitudo pengantaran |
| `delivery_lng` | number | Delivery only | Koordinat longitudo pengantaran |
| `items` | array | Yes | Maksimal 50 item |

### Items Array

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `menu_id` | string (UUID) | Yes | ID menu yang valid dan tersedia |
| `quantity` | number | Yes | 1–99 |
| `variant_id` | string | No | `reguler` (default) atau `jumbo` (+5000) |
| `topping_ids` | array[string] | No | Maksimal 20 topping ID |
| `note` | string | No | Maksimal 140 karakter |

### Response Sukses (CASH)

```json
{
  "order": {
    "id": "uuid",
    "ticket_code": "TKT-101",
    "tracking_token": "hex-48-char",
    "payment_method": "CASH",
    "payment_status": "PENDING",
    "subtotal_amount": 50000,
    "pb1_amount": 0,
    "shipping_fee": 0,
    "total_amount": 50000
  },
  "payment": null
}
```

### Response Sukses (QRIS)

```json
{
  "order": {
    "id": "uuid",
    "ticket_code": "TKT-101",
    "tracking_token": "hex-48-char",
    "payment_method": "QRIS",
    "payment_status": "PENDING",
    "subtotal_amount": 50000,
    "pb1_amount": 0,
    "shipping_fee": 12000,
    "total_amount": 62000
  },
  "payment": {
    "provider": "MIDTRANS",
    "qr_string": "...",
    "qr_url": "https://...",
    "expires_at": "2026-12-27T13:00:00Z",
    "mock": false
  }
}
```

### Error Response

```json
{
  "error": "Pesan kesalahan dalam bahasa Indonesia",
  "detail": "Detail tambahan (opsional)",
  "code": "kode-error (opsional)"
}
```

Contoh error: `400 BadRequest`, `409` duplikasi ticket_code, `502` gagal membuat QRIS.

---

## 2. payment-status

**Endpoint:** `GET /functions/v1/payment-status?ticket_code=TKT-101`  
**Atau:** `POST /functions/v1/payment-status` dengan body `{ ticket_code }`  
**Deskripsi:** Mengambil status pembayaran untuk halaman polling. Tidak mengembalikan PII atau tracking_token.

### Query / Body Parameter

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `ticket_code` | string | Yes | Kode tiket pesanan |

### Response Sukses

```json
{
  "order": {
    "ticket_code": "TKT-101",
    "order_type": "DELIVERY",
    "payment_method": "QRIS",
    "payment_status": "PAID",
    "payment_gateway": "MIDTRANS",
    "gateway_status": "settlement",
    "gateway_transaction_id": "trx-xxx",
    "qr_string": null,
    "qr_url": null,
    "payment_expires_at": null,
    "paid_at": "2026-12-27T12:45:00Z",
    "subtotal_amount": 50000,
    "pb1_amount": 0,
    "shipping_fee": 12000,
    "total_amount": 62000,
    "created_at": "2026-12-27T12:30:00Z"
  }
}
```

### Payment Status Values

`PENDING`, `PAID`, `EXPIRED`, `FAILED`, `REFUNDED`

---

## 3. order-tracking

**Endpoint:** `GET /functions/v1/order-tracking?tracking_token=...`  
**Atau:** `POST /functions/v1/order-tracking` dengan body `{ tracking_token }`  
**Deskripsi:** Detail pelacakan pesanan untuk halaman `/track/:trackingToken`. PII (nama lengkap, alamat) disamarkan.

### Query / Body Parameter

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `tracking_token` | string | Yes | Token acak 32–128 karakter |
| `ticket_code` | string | No | Tidak diizinkan untuk pelacakan (harus pakai tracking_token) |

### Response Sukses

```json
{
  "order": {
    "id": "uuid",
    "ticket_code": "TKT-101",
    "order_type": "DELIVERY",
    "order_source": "WEB_QR",
    "customer_name": "B***",                      // disamarkan
    "delivery_address": "Jl. ... Patokan: ...",   // disamarkan
    "shipping_fee": 12000,
    "payment_method": "QRIS",
    "payment_status": "PAID",
    "order_status": "DIPROSES",
    "subtotal_amount": 50000,
    "pb1_amount": 0,
    "total_amount": 62000,
    "gateway_transaction_id": "trx-xxx",
    "gateway_status": "settlement",
    "paid_at": "2026-12-27T12:45:00Z",
    "created_at": "2026-12-27T12:30:00Z",
    "confirmed_at": null,
    "processed_at": null,
    "delivered_at": null,
    "completed_at": null,
    "rejected_at": null,
    "rejection_reason": null,
    "location_name": "Gerai Pusat",
    "ojek": { "name": "Andi", "vehicle_plate": "B 1234 XYZ" } | null
  },
  "items": [
    {
      "menu_name": "Nasi Goreng",
      "selected_toppings": ["Telur", "Bakso"],
      "quantity": 2,
      "unit_price": 25000,
      "subtotal": 50000,
      "item_note": "Tidak pedas"
    }
  ]
}
```

### Order Status Values

`MENUNGGU_KONFIRMASI`, `DIPROSES`, `DIANTAR`, `SELESAI`, `DITOLAK`

---

## 4. order-history

**Endpoint:** `GET /functions/v1/order-history?whatsapp=...&ticket_code=...`  
**Atau:** `POST /functions/v1/order-history` dengan body `{ whatsapp, ticket_code }`  
**Deskripsi:** Riwayat pesanan pelanggan. Memerlukan kecocokan pasangan WhatsApp + ticket_code untuk mencegah IDOR. Maksimal 10 hasil.

### Query / Body Parameter

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `whatsapp` | string | Yes | Nomor WhatsApp (9–15 digit) |
| `ticket_code` | string | Yes | Kode tiket pesanan |

### Response Sukses

```json
{
  "orders": [
    {
      "id": "uuid",
      "ticket_code": "TKT-101",
      "tracking_token": "hex-48-char",
      "order_type": "DELIVERY",
      "order_source": "WEB_QR",
      "customer_name": "B***",
      "customer_whatsapp": "0812***",
      "delivery_address": "Jl. ...",
      "shipping_fee": 12000,
      "payment_method": "QRIS",
      "payment_status": "PAID",
      "order_status": "SELESAI",
      "subtotal_amount": 50000,
      "pb1_amount": 0,
      "total_amount": 62000,
      "created_at": "2026-12-27T12:30:00Z",
      "paid_at": "2026-12-27T12:45:00Z",
      "rejected_at": null,
      "rejection_reason": null,
      "location_name": "Gerai Pusat",
      "ojek": { "name": "Andi", "vehicle_plate": "B 1234 XYZ" } | null
    }
  ],
  "items_by_order": {
    "uuid-order-id": [
      { "menu_name": "Nasi Goreng", "quantity": 2, "subtotal": 50000 }
    ]
  }
}
```

---

## 5. qris-webhook

**Endpoint:** `POST /functions/v1/qris-webhook`  
**Deskripsi:** Endpoint HTTP Notification Midtrans. Dipanggil oleh Midtrans (tidak butuh JWT). Dilindungi signature SHA-512 dan pengecekan gross_amount terhadap total order.  
**Daftarkan di Dashboard Midtrans:** Settings → Payment → Notification URL  
`https://<project-ref>.supabase.co/functions/v1/qris-webhook`

### Request Body (Midtrans Notification)

Format standar Midtrans notification JSON. Field penting: `order_id`, `transaction_status`, `gross_amount`, `signature_key`.

### Response

- `200` — Berhasil diproses
- `400` — Payload tidak valid atau nominal tidak cocok
- `401` — Signature tidak valid
- `404` — Order tidak ditemukan

---

## 6. simulate-qris-payment

**Endpoint:** `POST /functions/v1/simulate-qris-payment` dengan body `{ ticket_code }`  
**Deskripsi:** Simulasi pembayaran QRIS untuk development. Hanya aktif saat `PAYMENT_MOCK_MODE=true` dan BUKAN produksi. Di luar lokal, wajib JWT admin (`app_metadata.role = 'admin'`).

### Request Body

| Field | Tipe | Wajib | Deskripsi |
|-------|------|-------|-----------|
| `ticket_code` | string | Yes | Kode tiket pesanan |

### Environment Variable yang Diperlukan

| Variable | Deskripsi | Default |
|----------|-----------|---------|
| `PAYMENT_MOCK_MODE` | Aktifkan mode mock pembayaran | `false` |
| `MIDTRANS_IS_PRODUCTION` | Midtrans production mode | `false` |
| `DENO_ENV` | Lingkungan runtime Deno | — |
| `SUPABASE_ENV` | Lingkungan Supabase | — |
| `SUPABASE_URL` | URL Supabase (untuk deteksi lokal) | — |

### Response Sukses

```json
{ "error": null }
```

### Error

- `403` — Produksi atau mode mock nonaktif
- `400` — Ticket code tidak valid
- `404` — Order tidak ditemukan atau tidak berstatus PENDING

---

## Environment Variable Global (Semua Fungsi)

| Variable | Deskripsi |
|----------|-----------|
| `APP_ORIGIN` | Origin frontend tambahan (dipisahkan koma) |
| `ALLOWED_ORIGIN` | Alias untuk `APP_ORIGIN` |
| `MIDTRANS_SERVER_KEY` | Server key Midtrans (untuk QRIS) |

---

## Catatan Implementasi

- Semua fungsi memakai `adminClient()` (service role key) — bypass RLS.
- Rate limit: 10 request / 60 detik per IP per endpoint.
- Semua respons JSON dengan header `Cache-Control: no-store`.
- Preflight `OPTIONS` ditangani oleh `preflight(req)` di `_shared/http.ts`.
- PII (nama pelanggan, WhatsApp, alamat) disamarkan di `order-tracking` dan `order-history` via `_shared/pii.ts`.
- Kolom `orders.shipping_rate_id` sudah dihapus dari skema kanonik (legacy, tidak dipakai untuk mode `per_km`).
