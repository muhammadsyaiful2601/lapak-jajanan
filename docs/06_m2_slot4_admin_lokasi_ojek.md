# Catatan Pekerjaan — M2 Slot 4: Logika Admin Lokasi & Ojek

**Tanggal:** 3 Desember 2026
**Branch:** `syaiful`
**Cakupan PRD:** FR-A16 (Kelola Lokasi Operasional & Waktu Operasional), FR-A17 (Kelola Tarif Ongkir & Status Online Ojek Langganan)
**Status Git:** perubahan **belum di-commit dan belum di-push** (lihat bagian 8).

Dokumen ini mencatat apa yang dibuat untuk tugas Minggu 2 Slot 4
("Jam Operasional Lokasi, Tarif Ongkir & Ojek Online") sebelum push ke remote.

---

## 1. Ringkasan

Halaman admin baru **Lokasi & Pengantaran** (`/admin/locations`) dengan tiga tab:

| Tab | Isi | FR |
| :--- | :--- | :--- |
| **Lokasi** | Jam buka/tutup + saklar status aktif untuk **Lokasi Utama** & **Pasar Kuliner**, chip status "Buka/Tutup" hasil hitung otomatis | FR-A16 |
| **Ongkir** | CRUD zona/tarif ongkir + saklar **Aktif** (zonanya ditawarkan ke pelanggan di checkout web) | FR-A17 |
| **Ojek** | CRUD kontak ojek langganan (Nama, WA `628...`, Plat) + saklar **Online/Offline**, chip ketersediaan, tombol chat `wa.me` | FR-A17 |

Data operasional halaman ini dibaca dan ditulis melalui Supabase; jika koneksi gagal, halaman menampilkan pesan error dan tombol coba lagi tanpa data pratinjau.

- Tanpa konfigurasi `--dart-define` Supabase, aplikasi menampilkan pesan konfigurasi dan tidak menggunakan data preview lokal.
- Dengan Supabase, halaman memuat data dari `locations`, `shipping_rates`, dan `ojek_drivers` serta menyimpan perubahan ke database.

---

## 2. File baru

| File | Peran |
| :--- | :--- |
| `mobile_app/lib/core/logic/operational_logic.dart` | Logika murni tanpa UI: `computeLocationOpenState` (status buka/tutup dari jam + saklar), `parseClockToMinutes`/`formatMinutesToClock`/`formatClockDisplay`, `validateOperatingHours`, `validateWhatsappNumber`/`normalizeWhatsappNumber`, `validateShippingZone`, `computeOjekAvailability`, `formatRupiah` |
| `mobile_app/lib/data/models/admin_settings.dart` | Model `LocationSettings`, `ShippingRateSetting`, `OjekDriverSetting` + `fromMap` (menormalkan TIME Postgres `09:00:00` → `09:00`) |
| `mobile_app/lib/features/admin/admin_settings_controller.dart` | State Riverpod (`AdminSettingsState`) + `AdminSettingsController`: load/refresh, simpan jam lokasi, toggle status aktif, CRUD zona ongkir, CRUD ojek + toggle Online/Offline. Data dimuat langsung dari Supabase (seed dev tersedia di `database/seed_dev.sql`) |
| `mobile_app/lib/features/admin/locations_page.dart` | Halaman 3 tab + dialog jam operasional (`showTimePicker`), dialog zona ongkir, dialog ojek, konfirmasi hapus, empty state, banner gagal muat |
| `mobile_app/test/operational_logic_test.dart` | 30 uji logika murni (jam, validasi WA, validasi zona, ketersediaan ojek, format rupiah, model, seed) |
| `mobile_app/test/locations_page_test.dart` | 2 uji widget: tab + data pratinjau, alur saklar status aktif lokasi |

## 3. File yang diubah

| File | Perubahan |
| :--- | :--- |
| `mobile_app/lib/core/router/app_router.dart` | Rute baru `/admin/locations` → `LocationsPage` |
| `mobile_app/lib/data/services/supabase_service.dart` | Metode baru: `fetchLocations`, `updateLocation`, `fetchShippingRates`, `upsertShippingRate`, `deleteShippingRate`, `fetchOjekDrivers`, `upsertOjekDriver`, `deleteOjekDriver` (insert/update mengembalikan baris terbaru agar state sinkron dengan server) |
| `mobile_app/lib/features/admin/admin_dashboard_page.dart` | Menjadi `ConsumerWidget`: kartu **Lokasi Buka** (hitung otomatis dari jam operasional) & **Ojek Online** terisi dari state; pintasan **Lokasi & Ojek**; kartu status Supabase menjelaskan mode pratinjau vs terhubung |
| `mobile_app/test/widget_test.dart` |bungkus `ProviderScope` (dashboard kini memakai Riverpod) + assert pintasan M2 |

Tidak ada perubahan di `web_qr/` — checkout **sudah** menyaring `.eq('is_active', true)`,
sehingga saklar Aktif zona ongkir langsung berpengaruh ke pelanggan.

---

## 4. Logika bisnis yang diimplementasikan

1. **Status operasional lokasi dihitung otomatis** (`computeLocationOpenState`):
   - saklar status aktif mati → **Nonaktif** (terlepas dari jam);
   - sebelum jam buka → **Belum buka**; di dalam rentang → **Buka sekarang**; sesudah jam tutup → **Sudah tutup**;
   - jam buka **inklusif** (tepat 09.00 = buka), jam tutup **eksklusif** (tepat 21.00 = tutup);
   - jam tidak valid / rentang terbalik dianggap **tutup** agar status "buka" tidak pernah salah tampil.
2. **Validasi jam operasional** saat simpan: jam tutup wajib setelah jam buka (error muncul di dialog, tidak ditutup sampai valid).
3. **Validasi nomor WA ojek**: wajib format `628...`, 11–15 digit, hanya angka; spasi/tanda hubung/`+` dinormalkan otomatis sebelum disimpan.
4. **Validasi zona ongkir**: nama wajib diisi & unik (case-insensitive), biaya ≥ 0 (angka saja). Zona baru otomatis urut berdasarkan biaya, konsisten dengan urutan di checkout web.
5. **Saklar Aktif zona** → web hanya menampilkan zona `is_active = true` (sudah diverifikasi di `CheckoutPage.tsx`).
6. **Ketersediaan ojek** (`computeOjekAvailability`): `Offline` (saklar mati) / `Siap antar` (online, tidak sibuk) / `Sibuk` (online, sedang mengantar) — hanya ojek **Online** yang jadi kandidat dispatch di modul berikutnya. Status `is_busy` ditampilkan read-only (diisi alur dispatch M3).
7. **Dashboard** menampilkan jumlah lokasi yang sedang *buka* (hasil hitung jam, bukan sekadar saklar) dan jumlah ojek online.
8. **Hapus ojek aman** untuk riwayat pesanan (`orders.ojek_id` memakai `ON DELETE SET NULL` sesuai skema).

---

## 5. Cara menjalankan & menguji

```bash
cd mobile_app
flutter analyze          # bersih, 0 issue
flutter test             # 34 test lulus

# Catatan: isi data dev di database terlebih dahulu via `database/seed_dev.sql` (jangan pakai di produksi).

# Mode data asli Supabase:
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```

Buka menu **Admin → pintasan "Lokasi & Ojek"** (rute `/admin/locations`).

---

## 6. Verifikasi yang sudah dijalankan

| Pemeriksaan | Hasil |
| :--- | :--- |
| `flutter analyze` | **No issues found** |
| `flutter test` | **34/34 lulus** (31 logika + 2 widget halaman + 1 dashboard) |
| Uji jam operasional (inklusif/eksklusif, nonaktif, jam rusak) | Sesuai bagian 4 |
| Uji validasi WA `628...`, zona duplikat/negatif, ketersediaan ojek | Sesuai bagian 4 |
| Widget test: 3 tab, data seed, saklar lokasi → status ikut berubah | Lulus |
| Konsistensi dengan web checkout (filter `is_active`) | Tidak ada perubahan web yang diperlukan |

---

## 7. Belum dikerjakan / catatan

- Penugasan ojek ke pesanan (dispatch) & perubahan `is_busy` otomatis — **modul dispatch pesanan** (bukan slot ini).
- Realtime stream untuk halaman admin (saat ini muat ulang manual + banner "Coba lagi"); tabel `locations` & `ojek_drivers` sudah masuk publication realtime di `rls_policies.sql`.
- Policy RLS penulisannya masih prototype (`USING (true)`) — pengerasan per-role JWT ada di catatan `rls_policies.sql` (TODO minggu 3).
- Uji di perangkat fisik / emulator belum dilakukan (lingkungan Windows; `flutter test` & `flutter analyze` sudah jalan).

---

## 8. Status Git

Perubahan **belum di-commit** dan **belum di-push**.

File yang akan di-commit:

```
mobile_app/lib/core/logic/operational_logic.dart            (baru)
mobile_app/lib/data/models/admin_settings.dart              (baru)
mobile_app/lib/features/admin/admin_settings_controller.dart (baru)
mobile_app/lib/features/admin/locations_page.dart           (baru)
mobile_app/test/operational_logic_test.dart                 (baru)
mobile_app/test/locations_page_test.dart                    (baru)
mobile_app/lib/core/router/app_router.dart                  (ubah)
mobile_app/lib/data/services/supabase_service.dart          (ubah)
mobile_app/lib/features/admin/admin_dashboard_page.dart     (ubah)
mobile_app/test/widget_test.dart                            (ubah)
docs/06_m2_slot4_admin_lokasi_ojek.md                       (baru — dokumen ini)
```

Saran pesan commit:

```bash
git add mobile_app docs/06_m2_slot4_admin_lokasi_ojek.md
git commit -m "feat(admin): logika lokasi, tarif ongkir & ojek online (M2 slot 4)"
git push -u origin syaiful
```

Jangan commit `.env`, `node_modules/`, `dist/`, `.dart_tool/`, `build/`, atau `local.properties`.
