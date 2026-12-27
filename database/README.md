# Setup database Supabase

Untuk database baru melalui SQL Editor, gunakan satu baseline final:
`database/database_schema.sql`. Database yang sudah memakai Supabase CLI harus
tetap mengikuti riwayat migrasi bertahap di `supabase/migrations/`; jangan
menggabungkan atau menghapus migrasi yang mungkin sudah tercatat di database.

| File | Fungsi |
|---|---|
| `README.md` | Panduan setup/reset database dan urutan langkah |
| `database_schema.sql` | Baseline final tunggal dan idempoten untuk database baru melalui SQL Editor. |
| `supabase/migrations/` | Riwayat perubahan bertahap untuk project Supabase CLI, termasuk database yang sudah ada. Jangan jalankan file-file ini satu per satu setelah baseline SQL. |
| `seed_dev.sql` | Data development/UAT idempoten; juga membuat akun demo admin/owner dengan password awal tetap. Jangan pernah jalankan di produksi. |
| `seed_dev_accounts.ps1` | Alternatif untuk membuat/memperbarui akun admin/owner dengan password yang diminta secara interaktif lewat Auth Admin API. |

**Testing lokal:** gunakan Supabase CLI; migrasi dan seeder development
dijalankan otomatis. **Database baru melalui SQL Editor:** jalankan hanya
`database_schema.sql`. **Project remote yang sudah memakai Supabase CLI:**
gunakan `supabase db push` untuk migrasi yang belum diterapkan. Jangan campur
alur SQL Editor dan CLI pada project yang sama.

## Testing lokal (tanpa deploy)

1. Pastikan Docker Desktop berjalan dengan Linux containers.
2. Dari root repository jalankan:

   ```powershell
   npx --yes supabase@latest start
   ```

   Supabase lokal menerapkan semua file migrasi secara berurutan. Konfigurasi
   `[db.seed]` di `supabase/config.toml` lalu menjalankan
   `database/seed_dev.sql` secara otomatis setelah migrasi. Ini membuat tabel,
   kolom arsip menu, data demo, dan akun testing hanya di database lokal.
3. Untuk perubahan Edge Function dengan hot reload, buka terminal lain dan
   jalankan `npx --yes supabase@latest functions serve` dari root repository.
   Fungsi tersedia melalui URL lokal Supabase; tidak perlu deploy.
4. Arahkan `web_qr/.env.local` ke Supabase lokal:

   ```dotenv
   VITE_SUPABASE_URL=http://127.0.0.1:54321
   VITE_SUPABASE_PUBLISHABLE_KEY=<publishable-key dari supabase status lokal>
   ```

   Ambil publishable key dari output `npx --yes supabase@latest status`, lalu
   jalankan `npm run dev` dari folder `web_qr`. Jangan masukkan service-role
   key ke file web.

Jika stack lokal sudah pernah dibuat sebelum konfigurasi seed ini ditambahkan,
`npx --yes supabase@latest db reset` akan menerapkan ulang migrasi dan seeder
**pada database lokal saja** serta menghapus data lokal. Jangan jalankan reset
ini untuk project remote/produksi.

## Reset / setup database dari nol

1. Buat project di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor → New query**, salin seluruh isi `database/database_schema.sql`, lalu jalankan sekali (aman diulang / idempotent). Untuk alur ini, jangan jalankan lagi file-file di `supabase/migrations/`.
   - Script ini **membuat seluruh skema dari nol** bila database masih kosong dan **tidak menghapus data** bila dijalankan ulang. Tabel legacy `shipping_rates` (mode ongkir zona, tidak lagi dipakai) hanya dibersihkan bila ada.
   - Isi yang dibuat: `locations`, `categories`, `menus`, `menu_toppings`, `ojek_drivers`, `orders`, `order_items`, `app_versions`, `store_settings`, `rate_limits`, `payment_audit_logs`.
   - Termasuk kolom arsip `menus.is_deleted`, `locations.is_deleted`, koordinat lokasi, kolom ongkir per kilometer, relasi pesanan dan driver, RLS/grants, fungsi database, Realtime, jadwal `pg_cron`, serta bucket/policy Storage.
   - File yang sudah tersimpan di Storage lama tidak dihapus oleh script SQL ini.
   - Untuk project yang sudah memakai Supabase CLI, jangan jalankan baseline SQL ini; gunakan hanya `supabase db push` agar migrasi berjalan sesuai riwayat.
3. **(Khusus development / UAT, opsional)** Setelah skema siap, jalankan `database/seed_dev.sql` di **SQL Editor** untuk mengisi data demo serta akun dev `admin@lapakjajanan.dev` dan `owner@lapakjajanan.dev` dengan password awal `LapakDev2026!`. File ini aman dijalankan ulang.
   > **PERINGATAN PRODUKSI:** `seed_dev.sql` **TIDAK BOLEH** dijalankan di database produksi. Di produksi, buat akun staf dari Supabase Dashboard (`app_metadata.role`) dan tambahkan katalog langsung dari aplikasi admin.
   - Jika ingin password akun custom, jalankan `seed_dev_accounts.ps1` **sebelum** `seed_dev.sql`; SQL seeder akan mempertahankan password akun yang sudah ada. Jika SQL seeder sudah membuat akun lebih dulu, skrip PowerShell tidak mengubah passwordnya.
4. Deploy Supabase Edge Functions yang dipakai aplikasi dari folder `supabase/functions/` secara terpisah.

## Deploy lengkap untuk client baru

Gunakan urutan berikut agar setup database dan Edge Function konsisten:

1. Jalankan satu kali [database_schema.sql](database_schema.sql) pada SQL Editor project baru.
2. Set secret Edge Function minimum:
   ```powershell
   npx supabase secrets set APP_ORIGIN=https://domain-client.vercel.app,http://localhost:5173
   npx supabase secrets set PAYMENT_MOCK_MODE=true
   npx supabase secrets set QRIS_EXPIRY_MINUTES=15
   ```
   Untuk produksi Midtrans, ganti mode mock dan set `MIDTRANS_SERVER_KEY` serta `MIDTRANS_IS_PRODUCTION`.
3. Deploy semua function yang dipakai:
   ```powershell
   npx supabase functions deploy create-online-order order-tracking order-history payment-status qris-webhook simulate-qris-payment
   ```
4. Isi environment frontend:
   ```dotenv
   VITE_SUPABASE_URL=https://<project-ref>.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=<publishable-key>
   ```
5. Redeploy frontend setelah environment berubah.

## Alur perubahan struktur database (setelah baseline)

- **Database baru via SQL Editor:** jalankan satu file `database_schema.sql`.
- **Database baru atau existing via Supabase CLI:** gunakan berkas berurutan
  di `supabase/migrations/` melalui `supabase db push`; jangan hapus atau
  squash migrasi yang mungkin sudah diterapkan ke project live.
- **Perubahan struktur ke depan:** buat file migrasi baru dengan nama
  `YYYYMMDDHHMMSS_deskripsi.sql`, gunakan operasi idempoten, dan sinkronkan
  definisi final di `database_schema.sql` agar setup SQL Editor tetap satu file.
  Jangan mengubah migrasi lama yang sudah diterapkan.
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

Pilih salah satu cara untuk akun demo:

- Cara ringkas: `seed_dev.sql` membuat akun dengan password awal tetap
  `LapakDev2026!` bersama data demo.
- Password khusus: jalankan skrip berikut dari root repository sebelum
  `seed_dev.sql`. SQL seeder akan mempertahankan password akun yang sudah ada.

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
