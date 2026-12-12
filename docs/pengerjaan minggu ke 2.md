Slot 1 (M2): Core Models, Generator Ticket Code & Bab 3 (Arsitektur & ERD)
Slot 2 (M2): Logika Web Pelanggan (Load Menu/Topping Realtime, Keranjang & GPS Delivery)
Slot 3 (M2): Logika Admin Master (CRUD Menu, Kategori, Topping & Toggle Ketersediaan Stok)
Slot 4 (M2): Logika Admin Lokasi & Ojek (Jam Operasional Lokasi, Tarif Ongkir & Ojek Online)
Slot 5 (M2): Logika Kasir POS Walk-In (Pilih Menu/Topping, Keranjang & Hitung Kembalian)
Slot 6 (M2): Logika Owner Dasar (Monitoring Total Penjualan, Pendapatan & Laporan Periode)


```

### Rincian Tugas Minggu 2

* **Slot 1 — Core Models, Generator Ticket Code & Bab 3:**

  * Membuat file model data (`OrderModel`, `MenuModel`, `LocationModel`, `OjekDriverModel`), koneksi *Supabase Client*, fungsi generator **Ticket Code** otomatis (`TKT-101`, dst.), dan penulisan **Bab 3 (Arsitektur & Skema Database)**.

* **Slot 2 — Logika Web Pelanggan (Katalog, Keranjang & GPS):**

  * Menghubungkan katalog & *topping* ke Supabase, fungsi keranjang belanja, dan fitur pengambilan koordinat **GPS (`latitude`, `longitude`)** saat pelanggan memilih jenis pesanan **Delivery**.

* **Slot 3 — Logika Admin Master (CRUD Menu & Stok):**

  * Mengimplementasikan Tambah/Edit/Hapus **Katalog Menu, Kategori, Variasi & Topping**, serta tombol saklar cepat **Tersedia / Habis** (`admin_master/`).

* **Slot 4 — Logika Admin Lokasi, Ongkir & Ojek Langganan:**

  * Mengimplementasikan pengaturan status & jam buka/tutup **Lokasi Utama & Pasar Kuliner**, pengelolaan **Tarif Ongkir**, serta CRUD kontak **Ojek Langganan** lengkap dengan saklar **Online / Offline**.

* **Slot 5 — Logika Kasir POS Walk-In:**

  * Mengimplementasikan input pesanan langsung (*walk-in*), pemilihan menu & topping, pengelolaan keranjang kasir, serta perhitungan total dan uang kembalian tunai (`admin_pos_orders/`).

* **Slot 6 — Logika Owner Dasar:**

  * Menghubungkan Dashboard Owner ke tabel `orders` untuk menampilkan **Monitoring Total Penjualan & Pendapatan**, **Laporan Periode** (*Hari Ini, Mingguan, Bulanan, Custom*), dan **Laporan Transaksi** (`owner_analytics/`).