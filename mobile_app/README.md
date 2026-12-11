# mobile_app — Admin, Kasir & Owner (Flutter)

Aplikasi Flutter untuk aktor Admin dan Owner Lapak Jajanan.

## Menjalankan

```bash
flutter pub get
flutter test
flutter analyze

# Isi .env (lihat .env.example) lalu:
./run.sh      # Linux/macOS
.\run.ps1     # Windows PowerShell
```

Atau manual: `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`.

Kredensial Supabase wajib diisi di `.env` dan aplikasi dijalankan melalui `run.sh` atau `run.ps1`. Tanpa konfigurasi, aplikasi menampilkan pesan konfigurasi dan tidak memuat data demo. Halaman `/login` memakai Supabase Auth; akun staf wajib memiliki `app_metadata.role` = `admin` atau `owner` (lihat `docs/01_panduan_setup.md`).

Persyaratan Dart SDK: `^3.13.0` (termasuk Flutter dengan Dart 3.13 atau lebih baru).

## Rute (go_router)

| Rute | Halaman | FR |
| :--- | :--- | :--- |
| `/login` | Masuk dengan email dan kata sandi Supabase Auth | FR-A01 |
| `/` | Dashboard operasional admin | FR-A01 |
| `/admin/menu` | Katalog menu & ketersediaan | FR-A02, FR-A05 |
| `/admin/categories` | Kategori menu | FR-A03 |
| `/admin/toppings` | Variasi & topping menu | FR-A04 |
| `/admin/locations` | Lokasi & jam operasional | FR-A16 |
| `/admin/locations/configure` | Konfigurasi & penyesuaian gerai | FR-A16 |
| `/admin/orders` | Pesanan & dispatch ojek | FR-A06–A09, A16–A17 |
| `/pos` | Kasir walk-in | FR-A10–A15 |
| `/owner` | Laporan & monitoring owner | FR-O01–O10 |

Menu, kategori, topping, lokasi, tarif ongkir, ojek, pesanan online, transaksi POS, dan laporan owner mengambil data dari Supabase.
