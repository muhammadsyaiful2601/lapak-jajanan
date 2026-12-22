         # Panduan Setup Lapak Jajanan

Panduan ini untuk menyiapkan seluruh lingkungan kerja (Git, Supabase, Flutter, dan Web) sesuai PRD.

## 1. Prasyarat

| Tool | Versi terpasang di mesin ini | Fungsi |
| :--- | :--- | :--- |
| Git | 2.55 | Version control |
| Flutter | 3.50.1 (stable) | Aplikasi Admin & Owner |
| Dart | 3.14.0 | Bahasa Flutter |
| Node.js | 26.12.1 | Web QR (Vite) |
| npm | 11.20.0 | Package manager web |
| Chrome | 158 | Debug web & Flutter web |

Flutter sudah lolos `flutter doctor` untuk Android, Chrome, dan jaringan. Satu-satunya catatan: **Visual Studio belum terpasang**, jadi build Desktop Windows tidak tersedia (tidak dibutuhkan untuk PRD ini).

## 2. Git & GitHub

Remote: `https://github.com/muhammadsyaiful2601/lapak-jajanan.git`
Branch kerja: `pbl`.

```bash
git init
git add .
git commit -m "first commit: PRD dan fondasi proyek"
git branch -M pbl
git remote add origin https://github.com/muhammadsyaiful2601/lapak-jajanan.git
git push -u origin pbl
```

> Perintah awal `git branch -M main` + `git push ... pbl`tidak cocok. Karena remote masih kosong, branch lokal langsung dinamakan `pbl`.

## 3. Supabase (backend)

1. Buat project baru di https://supabase.com/dashboard (pilih region terdekat, mis. Singapore).
2. Buka **SQL Editor > New query**, lalu jalankan `database/database_schema.sql`. File tunggal ini adalah skrip reset penuh yang sudah memuat seluruh skema dan migrasi: 12 tabel, index, trigger, kebijakan RLS, grants, storage bucket/policy (`menu-images`, `notification-sounds`), Realtime, pg_cron, kolom QRIS/koordinat/soft-delete, serta fungsi `next_ticket_code()`, `check_rate_limit()`, `create_online_order()`, dan `expire_pending_qris_orders()`.
3. Buka **Project Settings → API**, salin `Project URL` dan `publishable key` (project lama bisa pakai `anon key`).
4. (Opsional, khusus development/UAT) Jalankan `database/seed_dev.sql` untuk data contoh dan akun dev, atau `database/seed_dev_accounts.ps1` untuk akun dengan password custom. Jangan jalankan seed dev di produksi.
5. Aktifkan **Authentication > Providers > Email**.

Catatan keamanan:
- Publishable/anon key boleh digunakan di klien; jangan pernah menaruh `service_role key` di aplikasi atau browser.
- Kebijakan RLS di `database_schema.sql` hanya membuka baca katalog publik. Tabel pesanan dan item pesanan tidak bisa diakses langsung oleh `anon`; endpoint Edge Function untuk checkout, tracking, dan riwayat pelanggan harus dibuat sebelum alur pesanan web diaktifkan dengan Supabase.
- Admin/Owner harus login melalui Supabase Auth. Policy memeriksa `app_metadata.role`; halaman pemilih demo di aplikasi Flutter bukan autentikasi dan tidak memberi akses database.
- RLS dan grants sama-sama membatasi Data API. `database_schema.sql` mengatur grants eksplisit; periksa juga **Integrations → Data API** di Dashboard project.
- Saat ini halaman pelanggan memakai Edge Function untuk membuat pesanan, melacak status, dan melihat riwayat. Aplikasi Flutter memakai Supabase Auth (email + kata sandi) dan menulis status pesanan langsung ke tabel `orders` sesuai RLS admin.

## 4. Web QR (`web_qr/`)

```bash
cd web_qr
npm install
cp .env.example .env
# isi VITE_SUPABASE_URL dan VITE_SUPABASE_PUBLISHABLE_KEY
npm run dev
```

Buka `http://localhost:5173/?location=<uuid-lokasi>` — parameter `location` dipakai untuk mendeteksi Lokasi Utama / Pasar Kuliner dari QR code (FR-P01). Tanpa `.env`, halaman tetap berjalan dalam mode preview.

Perintah lain:

```bash
npm run build     # build produksi ke web_qr/dist
npm run preview   # preview build produksi
npm run lint      # oxlint
```

## 5. Flutter (`mobile_app/`)

```bash
cd mobile_app
flutter pub get
flutter doctor

# Cara termudah: isi .env lalu jalankan script pembungkus.
cp .env.example .env     # satu kali: isi SUPABASE_URL & SUPABASE_PUBLISHABLE_KEY
flutter run              # Supabase dimuat otomatis saat startup

# Opsional: wrapper untuk memilih perangkat
./run.sh                  # Linux/macOS
.\run.ps1 -Device chrome  # Windows PowerShell

# Alternatif manual:
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```

Tanpa kredensial, aplikasi menampilkan pesan konfigurasi. Dengan `.env` atau
`--dart-define`, halaman `/login` menampilkan formulir email + kata sandi
Supabase Auth; akun kasir harus memiliki `app_metadata.role = admin` agar dapat
membaca dan mengubah pesanan.

Dependency utama yang sudah ditambahkan: `material_ui` (pengganti `flutter/material.dart` di Flutter 3.50), `supabase_flutter`, `go_router`, `flutter_riverpod`, `intl`, `url_launcher`, `shared_preferences`.

Struktur kode:

```text
mobile_app/lib/
├── main.dart              # entrypoint + inisialisasi Supabase
├── app.dart               # MaterialApp + router
├── core/
│   ├── config/app_config.dart   # baca --dart-define
│   ├── router/app_router.dart   # rute admin / owner / kasir
│   └── theme/app_theme.dart
└── features/
    ├── admin/             # dashboard, menu, pesanan, ojek, lokasi
    ├── pos/               # kasir walk-in
    ├── owner/             # laporan & monitoring
    └── shared/            # widget & model bersama
```

> Menu di Flutter ditampilkan dalam bentuk placeholder di minggu 1. Implementasi UI penuh mengikuti FR-A01 sampai FR-O10.

## 6. Troubleshooting

| Masalah | Solusi |
| :--- | :--- |
| `flutter doctor` complain Android license | `flutter doctor --android-licenses` |
| Web blank setelah build | Cek `.env` dan console browser, pastikan anon key benar |
| Koneksi Supabase tidak disiapkan | Pastikan `.env` ada di `mobile_app/` dan berisi `SUPABASE_URL` serta `SUPABASE_PUBLISHABLE_KEY`, lalu jalankan ulang `flutter run` |
| Push Git diminta login | Gunakan Personal Access Token sebagai password / siapkan GitHub Credential Manager |
| Realtime tidak jalan | Pastikan tabel `orders`, `menus`, dan `menu_toppings` sudah masuk `supabase_realtime` publication (diatur otomatis oleh `database/database_schema.sql`) |
