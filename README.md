# Lapak Jajanan — Sistem Pemesanan & Kasir Hybrid

Monorepo PBL untuk **Lapak Jajanan**: pemesanan pelanggan lewat web QR, kasir walk-in, dan dashboard admin/owner Flutter, dengan **Supabase** sebagai backend.

Dokumen utama: [`docs/product_requirements_document_prd_lengkap_lapak_jajanan.md`](docs/product_requirements_document_prd_lengkap_lapak_jajanan.md) (PRD final, baseline pengembangan).

## Struktur repository

```text
Lapak jajanan/
├── docs/
│   ├── 01_panduan_setup.md        # Panduan instalasi & konfigurasi
│   ├── 02_checklist_minggu1.md    # Deliverable minggu 1
│   ├── 03_catatan_pekerjaan.md    # Catatan slicing UI web (belum di-push)
│   ├── product_requirements_document_prd_lengkap_lapak_jajanan.md  # PRD (minggu 1)
│   ├── Pembagian_Tugas_Minggu_3_4_5_Tim_Warung_Ceria.md  # Pembagian tugas tim
│   ├── pengerjaan minggu ke 2.md  # Catatan progres minggu 2
│   └── roadmap_mingguan_5_minggu_rolling_spin_lapak_jajanan.md  # Roadmap 5 minggu
├── database/
│   ├── README.md                  # Panduan setup database
│   ├── database_schema.sql        # Tabel, RLS, Realtime & fungsi database
│   └── seed_dev_accounts.ps1      # Seeder akun admin & owner
├── supabase/
│   ├── config.toml                # Konfigurasi Edge Function (verify_jwt)
│   └── functions/                 # create-online-order, qris-webhook, dll.
├── mobile_app/                    # Flutter: Admin, Kasir POS, Owner
└── web_qr/                        # React + Vite: katalog & pemesanan pelanggan
```

Pemetaan aktor ke modul:

| Aktor | Modul | Teknologi |
| :--- | :--- | :--- |
| Pelanggan | `web_qr/` | React + TypeScript + Vite + Supabase JS |
| Admin (kasir, pesanan, ojek) | `mobile_app/lib/features/admin/` | Flutter + Supabase Flutter |
| Owner (laporan & monitoring) | `mobile_app/lib/features/owner/` | Flutter + Supabase Flutter |

## Quick start

### 1. Backend (Supabase)
1. Buat project di https://supabase.com/dashboard.
2. Jalankan `database/database_schema.sql` di **SQL Editor**. File tunggal ini
   adalah skrip reset penuh yang sudah mencakup seluruh skema dan migrasi
   (tabel, RLS, storage bucket/policy, Realtime, pg_cron, dan fungsi kode
   tiket). Jalankan ulang hanya jika ingin mereset data aplikasi.
3. Untuk data contoh dan akun development admin/owner, ikuti
   `database/README.md` (jalankan `database/seed_dev.sql` secara terpisah;
   jangan dijalankan di produksi).
4. Salin `Project URL` dan `publishable key` (project lama bisa memakai `anon key`).
5. Deploy Edge Function checkout & webhook QRIS — lihat
   [`docs/10_m4_slot1_qris_gateway.md`](docs/10_m4_slot1_qris_gateway.md):
   ```bash
   npx supabase link --project-ref <project-ref>
   npx supabase secrets set MIDTRANS_SERVER_KEY=... MIDTRANS_IS_PRODUCTION=false
   npx supabase functions deploy create-online-order
   npx supabase functions deploy qris-webhook
   npx supabase functions deploy payment-status
   npx supabase functions deploy simulate-qris-payment
   ```
   Tanpa akun Midtrans, aktifkan `PAYMENT_MOCK_MODE=true` untuk uji alur QRIS
   dengan tombol simulasi pembayaran.

### 2. Web pelanggan
```bash
cd web_qr
npm install
cp .env.example .env   # isi VITE_SUPABASE_URL & VITE_SUPABASE_PUBLISHABLE_KEY
npm run dev
```

### 3. Aplikasi Flutter
```bash
cd mobile_app
flutter pub get
cp .env.example .env     # isi SUPABASE_URL & SUPABASE_PUBLISHABLE_KEY satu kali
flutter run
```

Cukup jalankan `flutter run` (atau tombol Run/Debug VS Code); aplikasi akan
membaca `.env` dan menyambungkan Supabase saat startup. Cek kesehatan lingkungan
dengan `flutter doctor`. Detail lengkap ada di
[`docs/01_panduan_setup.md`](docs/01_panduan_setup.md).

## Git & branch

Branch utama kelompok: **`pbl`**.

```bash
git status
git add .
git commit -m "setup: fondasi monorepo, PRD, schema Supabase, scaffold Flutter & web"
git push -u origin pbl
```

> `pbl` sudah dijadikan branch lokal saat setup. Jangan commit file `.env`, `local.properties`, `node_modules/`, atau `.dart_tool/`.
>
> Slicing UI web pelanggan (katalog, topping, keranjang) saat ini **belum di-commit dan belum di-push**. Rincian pekerjaan ada di [`docs/03_catatan_pekerjaan.md`](docs/03_catatan_pekerjaan.md).

## Status pengembangan

- [x] Minggu 1 — PRD final, struktur repo, skema database, scaffold Flutter & web
- [x] Minggu 2 — Katalog, topping, keranjang & checkout (web); kelola menu (admin)
- [x] Minggu 3 — Pesanan online, status realtime, dispatch ojek `wa.me`, kasir POS
- [x] M4 Slot 1 — Integrasi Payment Gateway QRIS (checkout web + webhook lunas)
- [x] Minggu 4 — Struk WhatsApp, laporan owner & monitoring performa
- [x] Minggu 5 — UAT, perbaikan, ekspor laporan & finalisasi laporan

> Semua fitur utama telah selesai diimplementasi. Tahap selanjutnya: **QA & QC**, pencarian bug, serta evaluasi fitur yang dirasa kurang untuk perbaikan sebelum rilis final.

## Kontributor

Terima kasih kepada seluruh anggota **TIM LAPAK JAJANAN** yang telah mengerjakan proyek ini:

| Kontributor | GitHub | Fokus kontribusi |
| :--- | :--- | :--- |
| Syaiful | [@muhammadsyaiful2601](https://github.com/muhammadsyaiful2601) | Integrasi repo, backend Supabase, Edge Functions, realtime, finalisasi |
| Tika | [@tikawulandari](https://github.com/tikawulandari) | POS kasir walk-in, QRIS, struk thermal |
| Rahma | [@Rahmatulfadillah](https://github.com/Rahmatulfadillah) | Riwayat transaksi, cetak struk PDF, laporan penjualan |
| Arum | [@Alyaaa034](https://github.com/Alyaaa034) | Admin master, manajemen menu & lokasi, logika web pelanggan |
| Widia | [@widia1606](https://github.com/widia1606) | Order tracking, operasi pesanan, kode tiket |
| Hafiz | [@Hafiz-120](https://github.com/Hafiz-120) | Dashboard owner, monitoring performa, checkout web |

### AI Assistants

Proyek ini juga dikembangkan dengan bantuan AI coding assistant:

| Assistant | Pengembang | Peran |
| :--- | :--- | :--- |
| **Codex** | OpenAI | Implementasi fitur, refactor, dan perbaikan bug |
| **Gemini** | Google | Analisis kode, dokumentasi, dan review implementasi |
| **Claude** | Anthropic | Implementasi fitur, review kode, dan penyusunan dokumentasi |
| **ChatGPT** | OpenAI | Diskusi desain, debugging, dan bantuan penulisan |

> Catatan: daftar kontributor manusia mengikuti riwayat commit pada branch `pbl`. Grafik *Contributors* di sidebar GitHub hanya menampilkan akun yang memiliki commit, sehingga AI assistant didokumentasikan di sini secara manual.
