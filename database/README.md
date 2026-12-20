# Setup database Supabase

Folder ini berisi script skema, seed development, dan panduan setup database:

| File | Fungsi |
|---|---|
| `README.md` | Panduan setup database dan urutan langkah |
| `database_schema.sql` | Sembilan tabel, index, trigger, kebijakan RLS, grants, Realtime (orders, order_items, menus, menu_toppings, categories, shipping_rates, locations, ojek_drivers), dan generator kode tiket (tanpa data contoh) |
| `migrations/20261213000001_app_versions.sql` | Migrasi tabel `app_versions` untuk pengecekan pembaruan aplikasi mobile |
| `migrations/20261215000001_realtime_catalog_visibility.sql` | Menu/topping yang habis tetap tampil ("Stok habis") dan tabel kategori, topping, serta tarif ongkir masuk publication realtime |
| `migrations/20261215000002_owner_manage_settings.sql` | Mengizinkan role owner mengelola lokasi, tarif ongkir, dan ojek melalui halaman Pengaturan Tempat |
| `seed_dev.sql` | Seed katalog, lokasi, tarif ongkir, ojek, serta akun dev admin & owner (idempoten, khusus development/UAT) |
| `seed_dev_accounts.ps1` | Membuat/memperbarui akun development admin dan owner dengan password custom melalui Supabase Auth Admin API |

## Database dan tabel

1. Buat project di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor → New query**, salin seluruh isi `database_schema.sql`, lalu jalankan sekali. Script ini idempoten untuk project yang sudah memiliki skema sebelumnya.
3. Terapkan migrasi tambahan di `supabase/migrations/` dan `database/migrations/` sesuai urutan versi (jika menggunakan Supabase CLI, gunakan `supabase db push` pada project dev; migrasi di `database/migrations/` dapat dijalankan lewat SQL Editor).
   - `20261212000001_security_hardening.sql`: menambah `tracking_token`, `rate_limits`, RPC `check_rate_limit`, RPC `create_online_order`, dan `payment_audit_logs`.
   - `20261212000002_payment_expiry_cron.sql`: menjadwalkan `pg_cron` tiap menit untuk mengubah `payment_status = 'EXPIRED'` pada pesanan QRIS `PENDING` yang melewati `payment_expires_at`. **Catatan keputusan:** `order_status` sengaja tidak diubah secara otomatis agar jejak audit tetap membedakan pesanan yang kedaluwarsa otomatis vs ditolak manual oleh kasir.
   - `database/migrations/20261213000001_app_versions.sql`: membuat tabel `app_versions` untuk In-App Update Checker aplikasi mobile. Jalankan file ini di SQL Editor (atau salin ke `supabase/migrations/` bila memakai Supabase CLI).
   - `20261215000001_realtime_catalog_visibility.sql` (tersedia di `database/migrations/` dan `supabase/migrations/`): menu/topping yang habis tetap tampil dengan label "Stok habis", serta tabel `categories`, `menu_toppings`, dan `shipping_rates` didaftarkan ke publication `supabase_realtime`.
   - `20261215000002_owner_manage_settings.sql` (tersedia di `database/migrations/` dan `supabase/migrations/`): memberi owner akses CRUD berbasis `app_metadata.role` ke `locations`, `shipping_rates`, dan `ojek_drivers`; kebijakan baca publik yang sudah ada tetap berlaku.
4. **(Khusus development / UAT)** Jalankan `seed_dev.sql` di **SQL Editor** setelah `database_schema.sql` untuk mengisi 2 lokasi, 4 kategori, 10 menu, topping, 5 zona ongkir, 3 driver ojek, serta akun dev `admin@lapakjajanan.dev` dan `owner@lapakjajanan.dev` (password awal dev: `LapakDev2026!`). File ini aman dijalankan ulang.
   > **PERINGATAN PRODUKSI:** `seed_dev.sql` **TIDAK BOLEH** dijalankan di database produksi. Di produksi, buat akun staf dari Supabase Dashboard (`app_metadata.role`) dan tambahkan katalog langsung dari aplikasi admin.
5. Deploy Supabase Edge Functions yang dipakai aplikasi dari folder `supabase/functions/` secara terpisah.

## In-App Update Checker

Aplikasi mobile sekarang memeriksa rilis terbaru langsung dari GitHub Releases
(`api.github.com/repos/<owner>/<repo>/releases`), bukan dari tabel Supabase.
Rilis harus memiliki asset `.apk` dan, umumnya, penanda
`<!-- version_code: N -->` di body (workflow `release-mobile.yml` menulis
penanda ini). Aplikasi membandingkan `version_code` dengan `buildNumber`
lokal dan menampilkan dialog berisi catatan rilis serta tombol
**Update Sekarang** yang membuka URL unduhan APK.

Pembaruan dengan `version_code` sama tetap terdeteksi bila APK, catatan rilis,
atau `updated_at` rilis GitHub berubah; fingerprint rilis dan build baseline
disimpan agar notifikasi tidak muncul berulang untuk rilis yang sudah
ditanggapi atau sudah terpasang. Repo GitHub
default adalah `muhammadsyaiful2601/lapak-jajanan`; untuk fork/kustomisasi,
setel `GITHUB_REPO=owner/repo` pada `.env` atau `--dart-define`.

Tabel `app_versions` dan webhook Supabase masih dipertahankan sebagai jalur
lama/opsional. Jika dipakai, aplikasi dapat dibalik ke sumber Supabase dengan
mengambil `AppUpdateService` (mis. `AppUpdateGate(service: AppUpdateService())`).
Format baris rilis:

```sql
INSERT INTO public.app_versions (
  platform, version_name, version_code, release_notes, apk_url,
  is_active, is_force_update
) VALUES (
  'android',
  '1.1.0',
  2,
  E'- Perbaikan stabilitas aplikasi\n- Peningkatan performa katalog',
  'https://contoh-domain.com/apk/lapak-jajanan-1.1.0.apk',
  TRUE,
  FALSE
)
ON CONFLICT (platform, version_code) DO UPDATE SET
  version_name = EXCLUDED.version_name,
  release_notes = EXCLUDED.release_notes,
  apk_url = EXCLUDED.apk_url,
  is_active = EXCLUDED.is_active,
  is_force_update = EXCLUDED.is_force_update;
```

Naikkan juga `version` di `mobile_app/pubspec.yaml` (contoh `1.1.0+2`) agar
build berikutnya memakai `versionCode` yang sama dengan baris rilis.

## Akun development

Dari root repository, jalankan di PowerShell:

```powershell
.\database\seed_dev_accounts.ps1
```

Seeder meminta Project URL dan secret/service-role key secara interaktif. Untuk
akun baru, seeder juga meminta password. Password dan key tidak ditulis ke
repository maupun file `.env`.

| Peran | Email |
|---|---|
| Admin | `admin@lapakjajanan.dev` |
| Owner | `owner@lapakjajanan.dev` |

Jika akun sudah ada, seeder hanya memperbarui `app_metadata.role` dan status
email terkonfirmasi; password yang sudah ada tidak diubah. Setelah seeding,
logout lalu login lagi agar access token memuat role terbaru.

Gunakan akun serta key admin hanya pada project development. Jangan pernah
menaruh secret/service-role key di client Flutter, web, atau `.env` aplikasi.
