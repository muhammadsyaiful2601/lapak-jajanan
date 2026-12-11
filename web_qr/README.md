# web_qr — Pemesanan Pelanggan

Website pemesanan pelanggan Lapak Jajanan, diakses lewat QR code/link dengan parameter lokasi.

## Jalankan

```bash
npm install
cp .env.example .env
# isi VITE_SUPABASE_URL & VITE_SUPABASE_PUBLISHABLE_KEY
npm run dev
```

Konfigurasi Supabase wajib tersedia di `.env`. Tanpa konfigurasi, aplikasi menampilkan status bahwa data belum dimuat dan tidak memakai katalog contoh.

### Slicing UI Katalog, Topping & Keranjang (minggu 1)
- Hero katalog + deteksi lokasi dari QR (`?location=`), pencarian, dan tab kategori.
- Daftar kartu menu dengan badge, status stok, dan skeleton loading.
- Bottom sheet detail menu: pilihan ukuran, checkbox topping multi-pilih, catatan, stepper jumlah, dan tombol "+ ke keranjang" dengan kalkulasi harga real-time.
- Halaman keranjang: kartu item + kustomisasi, catatan pesanan, stepper qty, "Ubah Kustomisasi", ringkasan (subtotal, ongkir, PB1 10%), upsell, dan bar checkout lengket.
- Catatan: variasi ukuran masih **UI-only** (belum ada tabel di Supabase); topping memakai `menu_toppings`. PB1 10% dihitung di `src/lib/pricing.ts` dan ikut masuk `total_amount` saat checkout.

## Halaman & FR

| Rute | Fungsi | FR |
| :--- | :--- | :--- |
| `/?location=<id\|slug>` | Katalog, pencarian, filter, detail + topping | FR-P01–P04 |
| `/cart` | Keranjang, ubah kustomisasi, qty, catatan, ringkasan + PB1 | FR-P05 |
| `/checkout` | Delivery/Pickup, ongkir, Cash/QRIS, tiket | FR-P06–P07 |
| `/pay/:ticketCode` | Pembayaran QRIS: QR asli, countdown, polling status | FR-P07, FR-P11 |
| `/track/:ticketCode` | Pelacakan status pesanan | FR-P08–P09 |
| `/riwayat` | Riwayat berdasarkan WhatsApp | FR-P10 |

Checkout memanggil Supabase Edge Function `create-online-order` (CASH & QRIS)
agar harga dihitung ulang di server. QRIS memakai Midtrans Sandbox; halaman
`/pay` menampilkan `qr_string`, batas waktu, dan polling status. Webhook
`qris-webhook` menandai pesanan `PAID` secara otomatis. Mode demo tanpa akun
Midtrans diaktifkan lewat secret `PAYMENT_MOCK_MODE=true`. Panduan lengkap:
[`../docs/10_m4_slot1_qris_gateway.md`](../docs/10_m4_slot1_qris_gateway.md).

Checkout memerlukan `location` dari tautan QR (UUID atau slug seperti
`lokasi-utama`), nama, dan nomor WhatsApp valid. Untuk Delivery, pelanggan
mengisi alamat/patokan dan memilih zona ongkir aktif; koordinat GPS disimpan
bila izin lokasi diberikan.

## Teknologi

React 19 + TypeScript + Vite + `@supabase/supabase-js` + `react-router-dom` +
`zustand` + `qrcode.react` (render QRIS).
