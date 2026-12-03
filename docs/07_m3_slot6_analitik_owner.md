# M3 Slot 6 — Analitik Owner

Implementasi awal FR-O05–O07 pada aplikasi Flutter:

- Ringkasan jumlah pesanan selesai dan lunas serta pendapatan produk.
- Perbandingan Cash dan QRIS, serta Delivery dan Pickup berdasarkan jumlah pesanan dan pendapatan.
- Daftar lima menu terlaris berdasarkan kuantitas, dengan pendapatan item.
- Perhitungan memakai transaksi `SELESAI` dan `PAID`; pendapatan produk memakai `subtotal_amount` dan tidak memasukkan ongkir.
- Mode pratinjau menampilkan data contoh saat Supabase belum dikonfigurasi. Saat terhubung, data dimuat dari `orders` beserta `order_items`; kesalahan muat ditampilkan dan dapat dicoba ulang.

Validasi lokal:

```powershell
cd mobile_app
flutter analyze
flutter test
```

Laporan saat ini mencakup semua periode. Filter periode/lokasi dan ekspor laporan tetap di luar cakupan slot ini.
