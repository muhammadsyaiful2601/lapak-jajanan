# M4 Slot 1 — Integrasi Payment Gateway QRIS (Checkout Web & Webhook Lunas)

**Status:** Selesai diimplementasikan
**Penanggung jawab:** syaifull (Slot 1, Minggu 4)
**Gateway:** Midtrans Core API — QRIS (Sandbox/Production) + mode demo untuk UAT

---

## 1. Ringkasan

Pelanggan memilih **QRIS Instant** di halaman checkout. Pesanan dibuat oleh Edge
Function (bukan langsung dari browser), lalu gateway mengembalikan QRIS dinamis
yang dirender di halaman `/pay/:ticketCode`. Saat pelanggan membayar, Midtrans
mengirim **HTTP Notification** ke `qris-webhook`; signature SHA-512 diverifikasi
dan status pesanan otomatis berubah menjadi **`PAID`** tanpa intervensi admin.

Fitur yang disertakan:

- QRIS dinamis nominal sesuai total pesanan (menu + topping + ongkir + PB1).
- Halaman pembayaran dengan countdown, polling status tiap 5 detik, dan tombol
  cek status manual.
- Webhook Midtrans dengan verifikasi signature, pengecekan nominal, idempotensi,
  dan penanganan `settlement`, `capture`, `pending`, `expire`, `cancel`, `deny`,
  `failure`, `refund`.
- Harga **dihitung ulang di server** dari tabel `menus`, `menu_toppings`, dan
  `shipping_rates` sehingga total tidak bisa dimanipulasi dari browser.
- Mode demo (`PAYMENT_MOCK_MODE=true`) + tombol simulasi pembayaran untuk UAT
  tanpa akun Midtrans.

---

## 2. Alur

```text
CheckoutPage (/checkout)
  └─ pilih QRIS → createOnlineOrder()
       └─ Edge Function create-online-order
            ├─ validasi payload & hitung ulang harga
            ├─ INSERT orders + order_items (service role)
            ├─ POST https://api.sandbox.midtrans.com/v2/charge (qris)
            └─ simpan qr_string / qr_url / payment_expires_at
  └─ navigate /pay/TKT-xxxxx
       ├─ render QR dari qr_string (qrcode.react)
       ├─ polling payment-status tiap 5 detik
       └─ PAYMENT_MOCK_MODE=true → tombol simulate-qris-payment

Pelanggan scan & bayar
  └─ Midtrans → POST qris-webhook
       ├─ verifikasi SHA512(order_id + status_code + gross_amount + serverKey)
       ├─ cocokkan gateway_order_id & total_amount
       └─ UPDATE orders: payment_status=PAID, paid_at, gateway_transaction_id
            └─ halaman /pay otomatis berubah "Lunas"
```

Pesanan **CASH** juga dibuat lewat Edge Function yang sama agar konsisten dengan
kebijakan RLS (`orders` tidak diekspos ke anon). Pada CASH, Edge Function berhenti
setelah menyimpan order tanpa memanggil Midtrans.

---

## 3. File yang ditambahkan / diubah

### Database

| File | Perubahan |
| :--- | :--- |
| `database/database_schema.sql` | Kolom gateway pada `orders`, perluasan `payment_status`, index gateway |
| `database/payment_gateway.sql` | Migrasi idempoten untuk project Supabase yang sudah berjalan |

Kolom baru pada `orders`:

| Kolom | Fungsi |
| :--- | :--- |
| `payment_gateway` | `MIDTRANS` atau `MOCK` |
| `gateway_order_id` | `order_id` yang dikirim ke Midtrans (kunci webhook) |
| `gateway_transaction_id` | `transaction_id` dari Midtrans |
| `gateway_status` | Status mentah gateway (`settlement`, `expire`, dll.) |
| `qr_string` | Payload QRIS EMVCo untuk dirender menjadi QR |
| `qr_url` | URL gambar QR dari gateway (fallback) |
| `payment_expires_at` | Batas waktu pembayaran |
| `paid_at` | Waktu lunas |
| `gateway_payload` | Payload notifikasi/respons untuk audit |

`payment_status` kini mendukung `PENDING`, `PAID`, `EXPIRED`, `FAILED`, `REFUNDED`.

### Supabase Edge Functions

| Function | Endpoint | Kegunaan |
| :--- | :--- | :--- |
| `create-online-order` | `POST /functions/v1/create-online-order` | Validasi + simpan order CASH/QRIS + buat QRIS |
| `qris-webhook` | `POST /functions/v1/qris-webhook` | Verifikasi notifikasi Midtrans & ubah status `PAID` |
| `payment-status` | `GET/POST /functions/v1/payment-status` | Polling status pembayaran halaman `/pay` |
| `simulate-qris-payment` | `POST /functions/v1/simulate-qris-payment` | Simulasi lunas (hanya mode demo) |
| `order-tracking` | `GET/POST /functions/v1/order-tracking` | Baca detail pesanan & item untuk `/track/:ticketCode` |
| `order-history` | `GET/POST /functions/v1/order-history` | Cari riwayat pesanan per nomor WhatsApp untuk `/riwayat` |
| `_shared/*` | — | CORS, Supabase admin client, Midtrans helper |

Konfigurasi `verify_jwt = false` untuk keempat function ada di
`supabase/config.toml`. Endpoint checkout memang anonim; keamanan dijaga oleh
validasi server, sedangkan webhook dijaga signature Midtrans.

### Web pelanggan

| File | Perubahan |
| :--- | :--- |
| `web_qr/src/lib/payments.ts` | Klien Edge Function + tipe request/response |
| `web_qr/src/pages/CheckoutPage.tsx` | Kirim order lewat function, panel QRIS, resolusi lokasi UUID/slug |
| `web_qr/src/pages/PaymentPage.tsx` | **Baru** — QR asli, countdown, polling, status lunas/kedaluwarsa |
| `web_qr/src/pages/TrackingPage.tsx` | Baca status lewat `order-tracking`, label `EXPIRED`/`FAILED`, tombol bayar QRIS |
| `web_qr/src/pages/HistoryPage.tsx` | Pencarian riwayat lewat `order-history` (tanpa expose `orders` ke anon) |
| `web_qr/src/App.tsx` | Route `/pay/:ticketCode` |
| `web_qr/src/types/index.ts` | `PaymentStatus` + kolom gateway pada `Order` |
| `web_qr/src/customer.css` | Style halaman pembayaran QRIS |
| `web_qr/package.json` | Dependency `qrcode.react` |

---

## 4. Setup Midtrans Sandbox

1. Daftar/login ke [Midtrans](https://dashboard.midtrans.com) dan pastikan berada
   di mode **Sandbox**.
2. Buka **Settings → Access Keys**, salin **Server Key** dan **Client Key**.
   Server Key **hanya** disimpan sebagai secret Edge Function.
3. Buka **Settings → Payment → Notification URL**, isi:
   ```text
   https://<project-ref>.supabase.co/functions/v1/qris-webhook
   ```
   Untuk development lokal gunakan URL tunnel (ngrok/cloudflared) yang mengarah
   ke `http://localhost:54321/functions/v1/qris-webhook`.
4. Aktifkan metode **QRIS** pada daftar payment channel Midtrans Sandbox.
5. Untuk pembayaran uji, gunakan [Midtrans Simulator](https://simulator.sandbox.midtrans.com/)
   atau aplikasi e-wallet sandbox yang disediakan Midtrans.

> Catatan: QRIS Midtrans membutuhkan akun yang sudah mengaktifkan QRIS. Bila
> belum tersedia, gunakan **mode demo** di bawah untuk menguji alur end-to-end.

---

## 5. Setup database

Untuk project baru, jalankan berurutan:

```text
database/database_schema.sql
database/rls_policies.sql
database/seed.sql
```

Untuk project yang **sudah berjalan**, jalankan ulang:

```sql
-- SQL Editor Supabase
-- 1) Skema terbaru (idempoten): memastikan kolom slug, payment gateway, index.
database/database_schema.sql
```

Jika skema project sudah mutakhir (mis. kolom `slug` sudah ada) dan hanya perlu
kolom pembayaran, gunakan migrasi fokus:

```sql
database/payment_gateway.sql
```

Kedua file aman dijalankan berulang (`ADD COLUMN IF NOT EXISTS`, `DROP CONSTRAINT
IF EXISTS`).

---

## 6. Deploy Edge Functions

```bash
# Dari root repository
npx supabase login
npx supabase link --project-ref <project-ref>

# Secret (jangan commit nilainya)
npx supabase secrets set \
  MIDTRANS_SERVER_KEY=SB-Mid-server-xxxxxxxx \
  MIDTRANS_IS_PRODUCTION=false \
  QRIS_EXPIRY_MINUTES=15 \
  APP_ORIGIN=http://localhost:5173

# Deploy
npx supabase functions deploy create-online-order
npx supabase functions deploy qris-webhook
npx supabase functions deploy payment-status
npx supabase functions deploy simulate-qris-payment
```

`SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` otomatis tersedia di runtime
Supabase, tidak perlu diset manual.

Jika CLI tidak membaca `supabase/config.toml`, tambahkan `--no-verify-jwt` pada
perintah deploy.

### Development lokal

```bash
npx supabase start
npx supabase functions serve --env-file supabase/functions/.env
```

Salin `supabase/functions/.env.example` menjadi `supabase/functions/.env` lalu
isi secret. File `.env` sudah di-ignore oleh Git.

---

## 7. Mode demo (tanpa akun Midtrans)

Aktifkan secret:

```bash
npx supabase secrets set PAYMENT_MOCK_MODE=true
```

Perilaku:

- `create-online-order` tidak memanggil Midtrans; `payment_gateway` diisi `MOCK`.
- QR yang tampil adalah payload demo (tidak bisa dibayar).
- Halaman `/pay` menampilkan badge mode demo dan tombol
  **“Simulasikan Pembayaran (Demo)”**.
- Tombol tersebut memanggil `simulate-qris-payment` yang hanya aktif saat
  `PAYMENT_MOCK_MODE=true` (selain itu HTTP 403).

Matikan kembali untuk uji gateway asli:

```bash
npx supabase secrets set PAYMENT_MOCK_MODE=false
```

---

## 8. Kontrak API

### `POST /functions/v1/create-online-order`

```json
{
  "ticket_code": "TKT-AB12CD34EF56",
  "location_id": "lokasi-utama",
  "order_type": "DELIVERY",
  "payment_method": "QRIS",
  "customer_name": "Rizky",
  "customer_whatsapp": "081234567890",
  "delivery_address": "Jl. Merdeka No. 12",
  "delivery_lat": -6.2,
  "delivery_lng": 106.8,
  "shipping_rate_id": "uuid-zona-ongkir",
  "items": [
    {
      "menu_id": "uuid-menu",
      "quantity": 2,
      "note": "kuah dipisah",
      "variant_id": "jumbo",
      "topping_ids": ["uuid-topping"]
    }
  ]
}
```

`location_id` menerima **UUID maupun slug** (`lokasi-utama`, `pasar-kuliner`).

Respons QRIS:

```json
{
  "order": {
    "id": "uuid",
    "ticket_code": "TKT-AB12CD34EF56",
    "payment_method": "QRIS",
    "payment_status": "PENDING",
    "subtotal_amount": 30000,
    "pb1_amount": 3000,
    "shipping_fee": 5000,
    "total_amount": 38000
  },
  "payment": {
    "provider": "MIDTRANS",
    "qr_string": "000201...",
    "qr_url": "https://...",
    "expires_at": "2026-12-10T14:00:00.000Z",
    "mock": false
  }
}
```

Respons CASH: `payment` bernilai `null`.

Error menggunakan `{ "error": "...", "detail": "..." }` dengan status 400/409/502.

### `POST /functions/v1/qris-webhook`

Menerima payload HTTP Notification Midtrans apa adanya. Hanya request dengan
signature valid dan nominal cocok yang diproses. Selalu balas HTTP 2xx agar
Midtrans berhenti mengirim ulang; 5xx hanya untuk gangguan sementara.

### `GET/POST /functions/v1/payment-status`

```text
GET /functions/v1/payment-status?ticket_code=TKT-AB12CD34EF56
```

Mengembalikan data pembayaran publik (tanpa data pribadi pelanggan). Kode tiket
berfungsi sebagai kunci akses.

---

## 9. Keamanan

- **Service role key** hanya dipakai di Edge Function, tidak pernah dikirim ke
  browser.
- **Harga dihitung ulang** di server; `unit_price` dari browser tidak dipercaya.
- **Webhook** memverifikasi `SHA512(order_id + status_code + gross_amount +
  serverKey)` memakai perbandingan constant-time.
- **Nominal** notifikasi dicocokkan dengan `orders.total_amount`.
- **Idempotensi**: notifikasi berulang tidak menurunkan status `PAID`; refund
  tetap diproses.
- **Tiket** 12 karakter acak menjadi kunci akses halaman pembayaran/status.
- **CORS** dapat dibatasi lewat secret `APP_ORIGIN` saat produksi.
- `create-online-order` memvalidasi menu tersedia, topping milik menu yang benar,
  zona ongkir aktif, dan lokasi ada.

---

## 10. Pengujian manual

### Mode demo

1. Jalankan web: `cd web_qr && npm run dev`.
2. Buka `http://localhost:5173/?location=lokasi-utama`.
3. Tambah menu + topping ke keranjang → checkout.
4. Isi nama & WhatsApp, pilih QRIS, klik **Buat Pesanan & Tampilkan QR**.
5. Halaman `/pay/TKT-...` menampilkan QR demo, countdown, dan tombol simulasi.
6. Klik **Simulasikan Pembayaran (Demo)** → status berubah **Lunas**.
7. Cek tabel `orders`: `payment_status=PAID`, `paid_at` terisi,
   `gateway_status=settlement`.
8. Klik **Lihat Status Pesanan** → halaman tracking menampilkan “Lunas QRIS”.

### Midtrans Sandbox

1. Set `PAYMENT_MOCK_MODE=false` dan isi `MIDTRANS_SERVER_KEY`.
2. Ulangi langkah checkout; QR asli dari Midtrans tampil.
3. Bayar melalui simulator/e-wallet sandbox.
4. Pastikan webhook masuk (Supabase → Edge Functions → Logs) dan pesanan menjadi
   `PAID` dalam beberapa detik.
5. Uji notifikasi ulang: status tetap `PAID` (idempotent).
6. Uji QR kedaluwarsa: setelah masa berlaku, status menjadi `EXPIRED`.

### Uji keamanan dasar

- Ubah nominal `total_amount` di database → notifikasi ditolak (HTTP 400).
- Kirim `signature_key` palsu → HTTP 401.
- Panggil `simulate-qris-payment` saat `PAYMENT_MOCK_MODE=false` → HTTP 403.

---

## 11. Troubleshooting

| Gejala | Penyebab & solusi |
| :--- | :--- |
| `Edge Function returned a non-2xx status code` | Lihat `npx supabase functions logs <nama>`; biasanya secret belum diset |
| `MIDTRANS_SERVER_KEY belum diset` | Jalankan `supabase secrets set MIDTRANS_SERVER_KEY=...` atau aktifkan mode demo |
| Webhook 401 | Server key production/sandbox tertukar atau `MIDTRANS_IS_PRODUCTION` salah |
| Webhook 404 | `gateway_order_id` tidak cocok; pastikan migrasi kolom sudah dijalankan |
| QR tidak muncul | `qr_string`/`qr_url` kosong; cek respons Midtrans di log function |
| CORS error | Set `APP_ORIGIN` ke origin frontend, atau biarkan default `*` untuk dev |
| Pesanan CASH gagal dibuat | Pastikan `create-online-order` sudah dideploy dan `database/payment_gateway.sql` dijalankan |
| QR kedaluwarsa tapi status masih PENDING | Webhook `expire` belum masuk; klik “Cek Status” atau cek Notification URL |

---

## 12. Checklist acceptance

- [x] Checkout QRIS membuat order + QR dinamis lewat Edge Function.
- [x] Halaman `/pay/:ticketCode` menampilkan QR, nominal, countdown, dan polling.
- [x] Webhook memverifikasi signature & menandai `payment_status=PAID`.
- [x] `paid_at`, `gateway_transaction_id`, `gateway_status` tersimpan.
- [x] Status `EXPIRED`/`FAILED` ditangani di web.
- [x] Mode demo + simulasi pembayaran untuk UAT.
- [x] Harga dihitung ulang di server (anti-manipulasi).
- [x] `npm run lint` dan `npm run build` lulus.
- [x] `deno check` untuk seluruh Edge Function lulus.

---

## 13. Catatan lanjutan (slot lain)

- **Slot 2 (Struk WA):** tambahkan pemanggilan WhatsApp API di `qris-webhook`
  setelah status `PAID`, atau lewat database webhook.
- **Slot 3 (POS QRIS):** gunakan ulang `create-online-order` dengan
  `order_source=POS_WALKIN` (perlu penyesuaian validasi) atau buat function
  terpisah yang memakai `_shared/midtrans.ts`.
- **Admin:** tampilkan `gateway_status`/`gateway_transaction_id` pada detail
  pesanan untuk rekonsiliasi.
