# Setup database Supabase

Semua skema dan migrasi sudah disatukan ke **satu file**: `database_schema.sql`.

| File | Fungsi |
|---|---|
| `README.md` | Panduan setup/reset database dan urutan langkah |
| `database_schema.sql` | **Satu-satunya file schema baseline** (idempotent): membuat seluruh tabel, index, trigger, fungsi, RLS, grants, Realtime, pg_cron, dan storage bucket/policy. Aman dijalankan di database baru dari nol atau diulang. |
| `supabase/migrations/20261225000002_initial_schema.sql` | Salinan identik dari `database_schema.sql` untuk dipakai Supabase CLI (`db push`/`db migrate`) pada project yang sudah memakai alur migrations. |
| `seed_dev.sql` | Seed katalog, lokasi beserta koordinat, pengaturan ongkir per kilometer, ojek, serta akun dev admin & owner (opsional, idempoten, khusus development/UAT) |
| `seed_dev_accounts.ps1` | Membuat/memperbarui akun development admin dan owner dengan password custom melalui Supabase Auth Admin API |

**Struktur migrasi:** Seluruh migrasi lama telah digabung (direpth squash) ke
`database_schema.sql` dan `supabase/migrations/20261225000002_initial_schema.sql`.
Folder `database/migrations/` tidak lagi ada. Untuk perubahan struktur ke depan,
buat **file migrasi baru** di `supabase/migrations/` (jangan edit baseline
yang sudah terpakai) — lihat "Alur perubahan struktur" di bawah.

## Reset / setup database dari nol

1. Buat project di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor → New query**, salin seluruh isi `database/database_schema.sql`, lalu jalankan sekali (aman diulang / idempotent).
   - Script ini **membuat seluruh skema dari nol** bila database masih kosong dan **tidak menghapus data** bila dijalankan ulang. Tabel legacy `shipping_rates` (mode ongkir zona, tidak lagi dipakai) hanya dibersihkan bila ada.
   - Isi yang dibuat: `locations`, `categories`, `menus`, `menu_toppings`, `ojek_drivers`, `orders`, `order_items`, `app_versions`, `store_settings`, `rate_limits`, `payment_audit_logs`.
   - Termasuk kolom `locations.is_deleted`, `locations.latitude`/`longitude`, kolom ongkir per kilometer pada `store_settings` (`delivery_base_fee`, `delivery_fee_per_km`, `delivery_distance_multiplier`, `delivery_max_km`), `orders.tracking_token`, `orders.ojek_id`, akses baca publik `store_settings`/`locations` untuk checkout, RLS `admin`/`kasir`/`owner` (termasuk baca ojek untuk kasir), fungsi `next_ticket_code`, `check_rate_limit`, `create_online_order`, `expire_pending_qris_orders`, Realtime, jadwal `pg_cron`, serta bucket/policy storage `menu-images` dan `notification-sounds`.
   - File yang sudah tersimpan di Storage lama tidak dihapus oleh script SQL ini.
   - Untuk project yang memakai Supabase CLI, cukup terapkan baseline migrasi: `supabase migration up` (file `supabase/migrations/20261225000002_initial_schema.sql` identik dengan `database_schema.sql`).
3. **(Khusus development / UAT, opsional)** Jalankan `database/seed_dev.sql` di **SQL Editor** untuk mengisi 2 lokasi (dengan koordinat), 4 kategori, 10 menu, topping, pengaturan ongkir per kilometer, 3 driver ojek, serta akun dev `admin@lapakjajanan.dev` dan `owner@lapakjajanan.dev` (password awal dev: `LapakDev2026!`). File ini aman dijalankan ulang.
   > **PERINGATAN PRODUKSI:** `seed_dev.sql` **TIDAK BOLEH** dijalankan di database produksi. Di produksi, buat akun staf dari Supabase Dashboard (`app_metadata.role`) dan tambahkan katalog langsung dari aplikasi admin.
4. Deploy Supabase Edge Functions yang dipakai aplikasi dari folder `supabase/functions/` secara terpisah.

## Alur perubahan struktur database (setelah baseline)

- **Instalasi / reset baru:** jalankan satu file baseline (`database_schema.sql`
  di SQL Editor, atau `supabase/migrations/20261225000002_initial_schema.sql`
  lewat Supabase CLI).
- **Perubahan struktur ke depan:** jangan edit baseline yang sudah terpakai.
  Buat file migrasi baru di `supabase/migrations/` dengan nama
  `YYYYMMDDHHMMSS_deskripsi.sql` (mis. `20261226000001_add_xxx.sql`), gunakan
  perintah idempotent (`ADD COLUMN IF NOT EXISTS`, `CREATE OR REPLACE`,
  `DROP POLICY IF EXISTS` + `CREATE POLICY`, `ON CONFLICT DO NOTHING`) agar
  aman dijalankan ulang. Terapkan lewat Supabase Dashboard (SQL Editor) atau
  `supabase db push`.
- **Jangan** menjalankan `supabase db reset` / `drop table` otomatis ke
  production. `supabase db reset` hanya untuk lokal/development dan akan
  menghapus data.

## In-App Update Checker

Aplikasi mobile memeriksa rilis terbaru langsung dari GitHub Releases
(`api.github.com/repos/<owner>/<repo>/releases`), bukan dari tabel Supabase.
Rilis harus memiliki asset `.apk` dan, umumnya, penanda
`<!-- version_code: N -->` di body (workflow `release-mobile.yml` menulis
penanda ini). Aplikasi memilih rilis terbaru berdasarkan versi pada tag
(mis. `v1.0.2` > `v1.0.0beta`), lalu membandingkan versi tag dan `version_code`
dengan versi/build lokal, dan menampilkan dialog berisi catatan rilis serta
tombol **Update Sekarang** yang membuka URL unduhan APK. Workflow menolak tag
yang tidak sama dengan `version:` di `mobile_app/pubspec.yaml` agar APK dan
versi di Pengaturan Android tidak tertinggal dari tag.

Pembaruan dengan `version_code` sama tetap terdeteksi bila APK, catatan rilis,
atau `updated_at` rilis GitHub berubah; fingerprint rilis dan build baseline
disimpan agar notifikasi tidak muncul berulang untuk rilis yang sudah
ditanggapi atau sudah terpasang. Repo GitHub default adalah
`muhammadsyaiful2601/lapak-jajanan`; untuk fork/kustomisasi, setel
`GITHUB_REPO=owner/repo` pada `.env` atau `--dart-define`.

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
