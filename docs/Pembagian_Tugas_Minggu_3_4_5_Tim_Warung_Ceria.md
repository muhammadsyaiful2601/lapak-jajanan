# Pembagian Tugas Acak — Tim Lapak Jajanan (PBL)

**Proyek:** Sistem Pemesanan & Kasir Hybrid — Lapak Jajanan  
**Cabang Git:** `pbl`  
**Tanggal dibuat:** 12/09/2026 (Minggu ke-3 berjalan)  
**Sisa waktu:** Minggu 3 → Minggu 5 (3 minggu tersisa)

> ⚠️ **Catatan:** Pembagian di bawah ini telah diacakkan. Nama anggota adalah nama asli tim. Silakan salin langsung ke grup WhatsApp tim.

## 👥 Daftar Anggota Tim (6 orang)

| No. | Nama Anggota | Peran Default |
|:---:|:---|:---|
| 1 | syaifull | Ketua Tim |
| 2 | tika | Anggota |
| 3 | arum | Anggota |
| 4 | hafiz | Anggota |
| 5 | rahma | Anggota |
| 6 | widia | Anggota |

> Ketua tim tetap diundang dalam spin tiap minggu dan bertanggung jawab merge ke `main` setiap akhir pekan.

## 🗓️ PEMBAGIAN MINGGU 3 — Transaksi End-to-End, Supabase Realtime & Dispatch Ojek `wa.me`

### Tekst Siap Copy-Paste ke Spin Wheel (Minggu 3)
```
Slot 1 (M3): Checkout Web Pelanggan (Delivery/Pickup + Ongkir, Input WA & Simpan Order)
Slot 2 (M3): Pelacakan Real-Time Pelanggan (Status Order, Info Ojek & Riwayat Pesanan)
Slot 3 (M3): Kelola Pesanan Online Admin (Konfirmasi, Diproses, Diantar, Selesai + Timestamp)
Slot 4 (M3): Penugasan Ojek Langganan via wa.me (Pilih Ojek Online + Kirim Link Maps)
Slot 5 (M3): Cetak Struk Kasir POS & Riwayat Transaksi Kasir
Slot 6 (M3): Analitik Owner (Laporan Cash vs QRIS, Delivery vs Pickup & Menu Terlaris)
```

### Hasil Pengacakan Minggu 3

| Slot | Nama Anggota | Tanggung Jawab Utama | Detail Tugas |
|:---:|:---|:---|:---|
| **Slot 1** | tika | Checkout Web Pelanggan | Form checkout (zona ongkir, input nomor WhatsApp, metode Cash/QRIS) dan penyimpanan transaksi ke Supabase (`web_qr/src/modules/order_tracking/`) |
| **Slot 2** | hafiz | Pelacakan Real-Time Pelanggan | Supabase Realtime untuk progres status (Konfirmasi → Diproses → Diantar → Selesai), info Ojek Langganan, dan halaman Riwayat Pesanan |
| **Slot 3** | arum | Kelola Pesanan Online Admin | Daftar pesanan masuk dari Web, tombol perubahan status berurutan, dan pencatatan timestamp (`confirmed_at`, `processed_at`, `delivered_at`, `completed_at`) |
| **Slot 4** | widia | Penugasan Ojek Langganan via `wa.me` | Pemilihan ojek Online pada pesanan Delivery + tombol kirim `https://wa.me/628xxx?text=...` dengan rincian pesanan, ongkir, dan Google Maps lokasi pelanggan |
| **Slot 5** | syaifull | Cetak Struk Kasir POS | Fitur Cetak Struk Transaksi (thermal/PDF) dan Riwayat Transaksi Kasir (`admin_pos_orders/`) |
| **Slot 6** | rahma | Analitik Owner | Laporan Metode Pembayaran (Cash vs QRIS), Laporan Jenis Pesanan (Delivery vs Pickup), dan Analisis Menu Terlaris (`owner_analytics/`) |
## 🗓️ PEMBAGIAN MINGGU 4 — Payment Gateway QRIS, Struk Otomatis WA & Analitik Lanjutan Owner

### Tekst Siap Copy-Paste ke Spin Wheel (Minggu 4)
```
Slot 1 (M4): Integrasi Payment Gateway QRIS (Checkout Web Pelanggan & Webhook Lunas)
Slot 2 (M4): Struk Otomatis WhatsApp (Edge Function WA API & Tampilan Struk Pelanggan)
Slot 3 (M4): Pembayaran QRIS pada Kasir POS & Sinkronisasi Stok/Lokasi Real-Time
Slot 4 (M4): Monitoring Performa Operasional & Monitoring Biaya Pengantaran (Owner)
Slot 5 (M4): Fitur Ekspor Laporan Owner (PDF/CSV)
Slot 6 (M4): Sinkronisasi Stok & Status Lokasi Real-Time ke Web Pelanggan
```

### Hasil Pengacakan Minggu 4

| Slot | Nama Anggota | Tanggung Jawab Utama | Detail Tugas |
|:---:|:---|:---|:---|
| **Slot 1** | syaifull | Integrasi Payment Gateway QRIS | Pembayaran QRIS (Sandbox) pada checkout Web Pelanggan + webhook verifikasi otomatis agar status jadi `PAID` |
| **Slot 2** | arum | Struk Otomatis WhatsApp | Supabase Edge Function untuk kirim Struk Otomatis via WhatsApp saat pesanan lunas, serta kartu struk digital di Web Pelanggan |
| **Slot 3** | hafiz | Pembayaran QRIS Kasir POS & Sinkronisasi | Opsi QRIS Payment Gateway pada modul POS Kasir Walk-In, sinkronisasi stok menu & jam operasional Lokasi Utama / Pasar Kuliner |
| **Slot 4** | tika | Monitoring Performa & Biaya Pengantaran | Monitoring performa operasional (rata-rata kecepatan proses, completion rate, performa antar lokasi, produktivitas ojek) dan Monitoring Biaya Pengantaran (rekap ongkir per ojek & zona) |
| **Slot 5** | rahma | Fitur Ekspor Laporan Owner | Fitur Ekspor Laporan (PDF & CSV/Excel) di aplikasi Owner (`owner_analytics/`) |
| **Slot 6** | widia | Sinkronisasi Stok & Status Lokasi | Sinkronisasi status stok menu (Tersedia/Habis) dan jam operasional Lokasi Utama / Pasar Kuliner secara real-time ke Web Pelanggan (`admin_master/`) |

## 🗓️ PEMBAGIAN MINGGU 5 — Pengujian Terpadu (UAT), Perbaikan Bug & Build Produksi

### Tekst Siap Copy-Paste ke Spin Wheel (Minggu 5)
```
Slot 1 (M5): Uji End-to-End & Bug Fixing Jalur Pelanggan (Web QR, GPS, QRIS & Struk WA)
Slot 2 (M5): Uji End-to-End & Bug Fixing Jalur Admin (Menu/Stok, Lokasi, POS & Ojek wa.me)
Slot 3 (M5): Uji End-to-End & Bug Fixing Jalur Owner (Akurasi Omzet, Performa & Ekspor)
Slot 4 (M5): Eksekusi Black-Box Testing & Perbaikan Bug Akhir
Slot 5 (M5): Perbaikan Bug Lintas Modul & Optimasi Performa Akhir
Slot 6 (M5): Final Build & Deployment Produksi (APK & Web QR)
```

### Hasil Pengacakan Minggu 5

| Slot | Nama Anggota | Tanggung Jawab Utama | Detail Tugas |
|:---:|:---|:---|:---|
| **Slot 1** | rahma | QA & Bug Fixing Jalur Pelanggan | Uji skenario pelanggan (QR/Link Lokasi Utama & Pasar Kuliner, topping, GPS Delivery, bayar Cash/QRIS, pelacakan status, struk WA otomatis) + perbaikan bug |
| **Slot 2** | arum | QA & Bug Fixing Jalur Admin | Simulasi transaksi ramai antara Web QR dan POS Kasir Walk-In, cetak struk kasir, dan verifikasi pesan `wa.me` ke ojek dengan koordinat Google Maps akurat |
| **Slot 3** | widia | QA & Bug Fixing Jalur Owner | Verifikasi akurasi total penjualan, pemisahan omzet produk vs biaya pengantaran, grafik perbandingan lokasi/metode bayar, dan hasil ekspor PDF/CSV |
| **Slot 4** | tika | Black-Box Testing & Perbaikan Bug | Tabel hasil pengujian sistem (Test Cases seluruh fitur Pelanggan, Admin, Owner) dan perbaikan bug akhir |
| **Slot 5** | syaifull | Perbaikan Bug Lintas Modul & Optimasi | Perbaikan bug lintas modul (Web QR, POS, Owner) dan optimasi performa aplikasi sebelum rilis |
| **Slot 6** | Bersama-sama | Final Build & Deployment Produksi | Penggabungan semua modul, build APK produksi dan deploy Web QR ke production, uji coba akhir end-to-end |

## 📜 Aturan Rolling Spin & Handoff (tiap akhir minggu)

1. Sebelum spin minggu berikutnya dilakukan, pemegang slot wajib `git push` ke branch masing-masing dan memastikan kode dapat berjalan tanpa error (build sukses).
2. Ketua tim melakukan `merge` ke `main` setiap akhir pekan agar pemegang slot berikutnya langsung melanjutkan dari kondisi kode terbaru.
3. Saat menggunakan AI Agent (Cursor, Windsurf, Copilot, Gemini, ChatGPT), arahkan AI untuk **hanya mengerjakan folder/file pada Slot yang didapat minggu tersebut** dan selalu mengacu pada skema tabel di `database/database_schema.sql`.
4. Jika ada anggota yang tidak bisa melanjutkan, lakukan re-spin hanya untuk slot yang kosong dengan persetujuan seluruh tim.

## 📁 Struktur Folder yang Direferensikan

```
pbl-lapak-jajanan/
├── database/
│   └── database_schema.sql
├── web_qr/                          # React + Vite (Pelanggan)
│   └── src/modules/
│       ├── order_catalog/           # Katalog, Detail, Topping, Keranjang, GPS/Ongkir & Checkout
│       └── order_tracking/          # Pelacakan Status, Info Pengantaran/Ojek, Riwayat & Struk WA
├── mobile_app/                      # Flutter (Admin & Owner)
│   └── lib/modules/
│       ├── admin_master/            # Dashboard Admin, CRUD Menu/Topping/Stok, Lokasi, Ongkir & Ojek
│       ├── admin_pos_orders/        # Kelola Pesanan Online, Dispatch Ojek wa.me & Kasir POS Walk-In
│       └── owner_analytics/         # Dashboard Keuangan, Laporan Lengkap, Performa, Ongkir & Ekspor
└── supabase/functions/              # Webhook Payment Gateway QRIS & Struk Otomatis WhatsApp
```

---

*Dibantu oleh AI Agent untuk Tim Lapak Jajanan. Silakan salin isi file ini dan kirim ke grup WhatsApp tim.*

