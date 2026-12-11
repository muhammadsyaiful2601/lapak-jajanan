# Setup database Supabase

Folder ini dipangkas menjadi tiga file:

| File | Fungsi |
|---|---|
| `README.md` | Panduan setup database dan urutan langkah |
| `database_schema.sql` | Delapan tabel, index, trigger, kebijakan RLS, grants, Realtime, dan generator kode tiket |
| `seed_dev_accounts.ps1` | Membuat akun development admin dan owner melalui Supabase Auth Admin API |

## Database dan tabel

1. Buat project di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor → New query**, salin seluruh isi `database_schema.sql`, lalu jalankan sekali. Script ini idempoten untuk project yang sudah memiliki skema sebelumnya.
3. Tidak ada data katalog contoh yang dimasukkan. Tambahkan kategori, menu, lokasi, tarif, dan driver dari aplikasi admin setelah akun admin tersedia.
4. Deploy Supabase Edge Functions yang dipakai aplikasi dari folder `supabase/functions/` secara terpisah.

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
