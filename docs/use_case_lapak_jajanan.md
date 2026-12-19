# Use Case — Lapak Jajanan
## Sistem Pemesanan & Kasir Hybrid

| Atribut | Keterangan |
| :--- | :--- |
| **Versi** | 1.0 |
| **Dasar Dokumen** | PRD Final — `product_requirements_document_prd_lengkap_lapak_jajanan.md` |
| **Aktor Sistem** | Pelanggan, Admin, Owner |

---

## Daftar Aktor

| ID | Aktor | Deskripsi |
| :--- | :--- | :--- |
| A1 | **Pelanggan** | Pengguna akhir yang mengakses web pemesanan (`web_qr/`) via QR Code atau tautan untuk memesan, membayar, dan memantau pesanan. |
| A2 | **Admin** | Staf operasional yang mengelola katalog, pesanan, kasir POS, ojek, dan lokasi melalui aplikasi mobile Flutter. |
| A3 | **Owner** | Pemilik usaha yang memantau performa bisnis, laporan keuangan, dan analitik melalui aplikasi mobile Flutter. |
| S1 | **Supabase** | Sistem backend (PostgreSQL + Realtime + Edge Functions) sebagai actor sistem pendukung. |
| S2 | **Payment Gateway** | Layanan Midtrans untuk memproses pembayaran QRIS. |
| S3 | **WhatsApp API** | Layanan pengiriman pesan otomatis (struk) dan deep link `wa.me` untuk dispatch ojek. |

---

## Diagram Ringkas (Teks)

```
+------------------+     +------------------+     +------------------+
|   PELANGGAN (A1) |     |    ADMIN (A2)    |     |   OWNER (A3)    |
+--------+---------+     +--------+---------+     +--------+---------+
         |                        |                         |
   UC-P01..P11             UC-A01..A17              UC-O01..O10
         |                        |                         |
         +------------------------+-------------------------+
                                  |
                     +------------+------------+
                     |     SUPABASE BACKEND    |
                     | (PostgreSQL + Realtime) |
                     +------------+------------+
                                  |
               +------------------+------------------+
               |                                     |
   +-----------+-----------+           +-------------+----------+
   | Payment Gateway (S2)  |           |   WhatsApp API (S3)   |
   | QRIS via Midtrans     |           | Struk Otomatis & wa.me |
   +-----------------------+           +------------------------+
```

---

## BAGIAN 1 — USE CASE PELANGGAN (`web_qr/`)

---

### UC-P01: Akses Halaman Pemesanan via QR Code atau Tautan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P01 |
| **Nama** | Akses Halaman Pemesanan via QR Code atau Tautan |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | — |
| **Pemicu** | Pelanggan memindai QR Code di gerai atau membuka tautan web pemesanan. |

**Alur Normal:**
1. Pelanggan memindai QR Code atau membuka tautan web.
2. Sistem membaca parameter lokasi dari URL (contoh: `?loc=lokasi-utama` atau `?loc=pasar-kuliner`).
3. Sistem menampilkan halaman pemesanan sesuai lokasi yang terdeteksi.
4. Halaman menampilkan nama lokasi, status buka/tutup, dan katalog menu.

**Alur Alternatif:**
- **2a.** Jika parameter lokasi tidak ada atau tidak valid, sistem menampilkan halaman pemilihan lokasi untuk dipilih manual oleh Pelanggan.

**Pasca-kondisi:** Halaman pemesanan tampil dengan konteks lokasi yang benar.

---

### UC-P02: Melihat Katalog Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P02 |
| **Nama** | Melihat Katalog Menu |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Pelanggan telah mengakses halaman pemesanan (UC-P01). |
| **Pemicu** | Pelanggan membuka halaman katalog. |

**Alur Normal:**
1. Sistem menampilkan daftar kategori menu.
2. Sistem menampilkan produk per kategori beserta foto, nama, deskripsi, harga dasar, dan label status stok (*Tersedia* / *Habis*).
3. Pelanggan menggulir daftar untuk melihat seluruh produk.

**Pasca-kondisi:** Pelanggan melihat semua produk yang tersedia.

---

### UC-P03: Mencari dan Memfilter Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P03 |
| **Nama** | Mencari dan Memfilter Menu |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Pelanggan berada di halaman katalog. |
| **Pemicu** | Pelanggan mengetik kata kunci atau memilih kategori filter. |

**Alur Normal:**
1. Pelanggan mengetik nama produk pada bilah pencarian.
2. Sistem menyaring daftar produk secara real-time sesuai kata kunci.
3. Pelanggan memilih kategori dari daftar filter.
4. Sistem menampilkan hanya produk dalam kategori yang dipilih.

**Alur Alternatif:**
- **2a.** Jika tidak ada produk yang cocok, sistem menampilkan pesan "Menu tidak ditemukan".

**Pasca-kondisi:** Daftar produk tersaring sesuai kata kunci atau kategori.

---

### UC-P04: Memilih Menu dan Kustomisasi Topping

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P04 |
| **Nama** | Memilih Menu dan Kustomisasi Topping |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Pelanggan berada di halaman katalog dan produk berstatus *Tersedia*. |
| **Pemicu** | Pelanggan mengetuk produk yang ingin dipesan. |

**Alur Normal:**
1. Pelanggan mengetuk produk.
2. Sistem membuka modal/halaman detail produk.
3. Sistem menampilkan variasi (rasa/ukuran) jika tersedia.
4. Sistem menampilkan daftar topping tambahan beserta harga masing-masing.
5. Pelanggan memilih variasi dan mencentang satu atau lebih topping.
6. Sistem menghitung dan menampilkan total harga item secara otomatis (harga dasar + topping dipilih).
7. Pelanggan menetapkan kuantitas dan menambahkan ke keranjang.

**Alur Alternatif:**
- **1a.** Jika produk berstatus *Habis*, tombol "Tambah" dinonaktifkan dan sistem menampilkan label "Habis".

**Pasca-kondisi:** Item beserta kustomisasi topping masuk ke keranjang belanja.

---

### UC-P05: Mengelola Keranjang Belanja

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P05 |
| **Nama** | Mengelola Keranjang Belanja |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Minimal satu item telah ditambahkan ke keranjang. |
| **Pemicu** | Pelanggan membuka halaman keranjang. |

**Alur Normal:**
1. Sistem menampilkan daftar item dalam keranjang beserta nama, topping, harga satuan, dan kuantitas.
2. Pelanggan dapat menambah atau mengurangi kuantitas item.
3. Pelanggan dapat menghapus item dari keranjang.
4. Pelanggan dapat menambahkan catatan khusus per item.
5. Sistem menampilkan ringkasan subtotal secara otomatis.

**Alur Alternatif:**
- **2a.** Jika kuantitas dikurangi hingga nol, sistem menghapus item dari keranjang.
- **5a.** Jika keranjang kosong, sistem menampilkan pesan kosong dan tombol "Lihat Menu".

**Pasca-kondisi:** Keranjang mencerminkan item dan kuantitas yang dikehendaki Pelanggan.

---

### UC-P06: Memilih Jenis Pesanan (Delivery atau Pickup)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P06 |
| **Nama** | Memilih Jenis Pesanan (Delivery atau Pickup) |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Keranjang tidak kosong; Pelanggan menuju proses checkout. |
| **Pemicu** | Pelanggan memilih jenis pengiriman. |

**Alur Normal (Pickup):**
1. Pelanggan memilih opsi **Pickup**.
2. Sistem menampilkan konfirmasi lokasi pengambilan sesuai lokasi QR Code.
3. Tidak ada penambahan ongkos kirim.

**Alur Normal (Delivery):**
1. Pelanggan memilih opsi **Delivery**.
2. Sistem menampilkan form alamat/patokan.
3. Pelanggan mengisi alamat dan menangkap titik GPS via browser.
4. Sistem menampilkan tautan Google Maps berdasarkan koordinat yang didapat.
5. Pelanggan memilih zona tarif ongkir dari daftar yang tersedia.
6. Sistem menambahkan ongkos kirim ke total tagihan.

**Alur Alternatif:**
- **3a.** Jika browser tidak mengizinkan akses GPS, Pelanggan mengisi alamat secara manual tanpa koordinat.

**Pasca-kondisi:** Jenis pesanan, alamat (jika Delivery), dan ongkos kirim tercatat.

---

### UC-P07: Checkout dan Pembayaran

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P07 |
| **Nama** | Checkout dan Pembayaran |
| **Aktor Utama** | Pelanggan |
| **Aktor Pendukung** | Supabase (S1), Payment Gateway (S2) |
| **Prasyarat** | Jenis pesanan telah dipilih (UC-P06). |
| **Pemicu** | Pelanggan menekan tombol "Checkout". |

**Alur Normal (Cash):**
1. Sistem menampilkan form identitas: nama dan nomor WhatsApp.
2. Pelanggan mengisi data identitas.
3. Pelanggan memilih metode pembayaran **Cash**.
4. Pelanggan menekan tombol konfirmasi pesanan.
5. Sistem membuat record pesanan di database dengan status `MENUNGGU_KONFIRMASI` dan `payment_status = PENDING`.
6. Sistem menghasilkan dan menampilkan *Ticket Code* (contoh: `TKT-105`).

**Alur Normal (QRIS):**
1–3. Sama seperti alur Cash.
4. Pelanggan memilih metode pembayaran **QRIS**.
5. Sistem memanggil Edge Function `create-online-order` untuk membuat transaksi di Midtrans.
6. Sistem menampilkan QR Code QRIS dinamis.
7. Pelanggan melakukan scan dan pembayaran via aplikasi e-wallet/mobile banking.
8. Midtrans mengirim notifikasi lunas ke webhook `qris-webhook`.
9. Sistem memperbarui `payment_status = PAID`.
10. Sistem menampilkan halaman konfirmasi dengan *Ticket Code*.

**Alur Alternatif:**
- **7a.** Jika pembayaran QRIS tidak selesai dalam batas waktu, sistem membatalkan transaksi dan menginformasikan Pelanggan.

**Pasca-kondisi:** Pesanan tercatat di database; Pelanggan memegang *Ticket Code* untuk pelacakan.

---

### UC-P08: Melacak Status Pesanan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P08 |
| **Nama** | Melacak Status Pesanan |
| **Aktor Utama** | Pelanggan |
| **Aktor Pendukung** | Supabase Realtime (S1) |
| **Prasyarat** | Pelanggan memiliki *Ticket Code* dari pesanan yang aktif. |
| **Pemicu** | Pelanggan membuka halaman pelacakan dan memasukkan *Ticket Code*. |

**Alur Normal:**
1. Pelanggan memasukkan *Ticket Code*.
2. Sistem menampilkan halaman pelacakan dengan status terkini.
3. Supabase Realtime mendorong pembaruan status secara otomatis ke halaman.
4. Halaman menampilkan progres: `Menunggu Konfirmasi` → `Diproses` → `Diantar` → `Selesai`.

**Alur Alternatif:**
- **2a.** Jika *Ticket Code* tidak ditemukan, sistem menampilkan pesan error.

**Pasca-kondisi:** Pelanggan melihat status pesanan terkini secara real-time.

---

### UC-P09: Melihat Informasi Status Pengantaran

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P09 |
| **Nama** | Melihat Informasi Status Pengantaran |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | Pesanan berjenis Delivery dan statusnya `DIANTAR`. |
| **Pemicu** | Status pesanan berubah menjadi `DIANTAR`. |

**Alur Normal:**
1. Sistem menampilkan informasi ojek yang bertugas (nama, nomor WhatsApp, plat kendaraan).
2. Pelanggan dapat menghubungi ojek secara langsung via link WhatsApp.

**Pasca-kondisi:** Pelanggan mengetahui identitas ojek pengantar.

---

### UC-P10: Melihat Riwayat Pesanan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P10 |
| **Nama** | Melihat Riwayat Pesanan |
| **Aktor Utama** | Pelanggan |
| **Prasyarat** | — |
| **Pemicu** | Pelanggan membuka halaman riwayat pesanan. |

**Alur Normal:**
1. Pelanggan membuka halaman riwayat.
2. Sistem mengambil data pesanan berdasarkan nomor WhatsApp atau sesi perangkat.
3. Sistem menampilkan daftar riwayat transaksi beserta detail ringkas (tanggal, total, status).

**Alur Alternatif:**
- **2a.** Jika belum ada riwayat, sistem menampilkan pesan kosong.

**Pasca-kondisi:** Pelanggan melihat semua transaksi yang pernah dilakukan.

---

### UC-P11: Menerima Struk via WhatsApp

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-P11 |
| **Nama** | Menerima Struk via WhatsApp |
| **Aktor Utama** | Pelanggan |
| **Aktor Pendukung** | WhatsApp API (S3) |
| **Prasyarat** | Pesanan selesai atau pembayaran QRIS lunas; nomor WhatsApp Pelanggan tercatat. |
| **Pemicu** | Sistem memicu pengiriman struk otomatis. |

**Alur Normal:**
1. Sistem secara otomatis mengirim struk transaksi ke nomor WhatsApp Pelanggan.
2. Struk memuat: *Ticket Code*, daftar item + topping, subtotal, ongkir (jika Delivery), total, metode bayar, dan nama/lokasi gerai.
3. Halaman web menampilkan pratinjau struk digital yang dapat diunduh oleh Pelanggan.

**Pasca-kondisi:** Pelanggan menerima struk di WhatsApp; `wa_receipt_sent = TRUE` pada record pesanan.

---

## BAGIAN 2 — USE CASE ADMIN (`mobile_app/`)

---

### UC-A01: Melihat Dashboard Admin

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A01 |
| **Nama** | Melihat Dashboard Admin |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin telah login ke aplikasi mobile. |
| **Pemicu** | Admin membuka aplikasi atau navigasi ke halaman beranda. |

**Alur Normal:**
1. Sistem menampilkan ringkasan operasional harian:
   - Status buka/tutup tiap lokasi (Lokasi Utama & Pasar Kuliner).
   - Jumlah ojek yang sedang *Online*.
   - Jumlah pesanan aktif hari ini.
2. Sistem menyediakan pintasan navigasi ke modul Pesanan, Kasir POS, Katalog, dan Pengaturan.

**Pasca-kondisi:** Admin mendapat gambaran situasi operasional terkini.

---

### UC-A02: Mengelola Katalog Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A02 |
| **Nama** | Mengelola Katalog Menu |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Katalog Menu. |
| **Pemicu** | Admin ingin menambah, mengubah, atau menghapus produk. |

**Alur Normal (Tambah Menu):**
1. Admin menekan tombol "Tambah Menu".
2. Admin mengisi: nama produk, kategori, deskripsi, harga dasar, dan foto.
3. Admin menyimpan; sistem menyimpan ke tabel `menus`.

**Alur Normal (Edit Menu):**
1. Admin memilih produk dari daftar.
2. Admin mengubah data yang diperlukan.
3. Admin menyimpan; sistem memperbarui record di database.

**Alur Normal (Hapus Menu):**
1. Admin memilih produk dan memilih aksi "Hapus".
2. Sistem meminta konfirmasi.
3. Admin mengonfirmasi; sistem menghapus produk dari tabel `menus`.

**Pasca-kondisi:** Katalog produk diperbarui dan langsung terlihat di Web Pelanggan.

---

### UC-A03: Mengelola Kategori Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A03 |
| **Nama** | Mengelola Kategori Menu |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Kategori. |
| **Pemicu** | Admin ingin menambah, mengubah, atau menghapus kategori. |

**Alur Normal:**
1. Admin menambah nama kategori baru atau memilih kategori yang ada.
2. Admin mengatur urutan tampil (`sort_order`).
3. Sistem menyimpan ke tabel `categories`.

**Pasca-kondisi:** Kategori menu diperbarui.

---

### UC-A04: Mengelola Variasi dan Topping Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A04 |
| **Nama** | Mengelola Variasi dan Topping Menu |
| **Aktor Utama** | Admin |
| **Prasyarat** | Produk sudah ada di katalog. |
| **Pemicu** | Admin membuka detail produk dan masuk ke tab Topping/Variasi. |

**Alur Normal:**
1. Admin memilih produk.
2. Admin menambah, mengubah, atau menghapus entri topping (nama + harga tambahan).
3. Admin mengatur status ketersediaan per topping.
4. Sistem menyimpan ke tabel `menu_toppings`.

**Pasca-kondisi:** Daftar topping produk diperbarui.

---

### UC-A05: Memperbarui Status Ketersediaan Menu

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A05 |
| **Nama** | Memperbarui Status Ketersediaan Menu (Tersedia / Habis) |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di halaman daftar menu atau detail produk. |
| **Pemicu** | Stok produk berubah. |

**Alur Normal:**
1. Admin menekan tombol toggle pada produk yang ingin diubah statusnya.
2. Sistem memperbarui kolom `is_available` di tabel `menus`.
3. Supabase Realtime mendorong perubahan ke Web Pelanggan secara seketika.
4. Label status produk di Web Pelanggan berubah menjadi *Habis* atau *Tersedia*.

**Pasca-kondisi:** Status stok real-time terperbarui di semua sisi (admin & pelanggan).

---

### UC-A06: Melihat dan Mengelola Pesanan Masuk

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A06 |
| **Nama** | Melihat dan Mengelola Pesanan Masuk |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Pesanan. |
| **Pemicu** | Pesanan baru masuk dari Web Pelanggan. |

**Alur Normal:**
1. Supabase Realtime memicu notifikasi pesanan baru ke aplikasi Admin.
2. Admin membuka daftar pesanan; sistem menampilkan detail lengkap: menu, topping, jenis pesanan, titik GPS (jika Delivery), ongkir, dan status pembayaran.
3. Admin meninjau detail pesanan.

**Pasca-kondisi:** Admin memiliki informasi lengkap untuk memproses pesanan.

---

### UC-A07: Memperbarui Status Pesanan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A07 |
| **Nama** | Memperbarui Status Pesanan |
| **Aktor Utama** | Admin |
| **Prasyarat** | Pesanan ada di daftar pesanan aktif. |
| **Pemicu** | Admin memproses tahapan pesanan. |

**Alur Normal:**
1. Admin menekan tombol **Konfirmasi** → sistem mengubah status menjadi `DIPROSES` dan mencatat `confirmed_at` serta `processed_at`.
2. Admin menekan tombol **Siap/Selesai Diproses**.
3. Untuk pesanan **Delivery**: admin menekan **Diantar** → status berubah menjadi `DIANTAR`, dicatat `delivered_at`.
4. Admin menekan **Selesai** → status berubah menjadi `SELESAI`, dicatat `completed_at`.
5. Setiap perubahan status dikirim real-time ke halaman pelacakan Pelanggan.

**Alur Alternatif:**
- **1a.** Pesanan dengan `payment_status = PENDING` (Cash) dikonfirmasi tetapi pembayaran diselesaikan saat pengambilan atau pengantaran.

**Pasca-kondisi:** Status pesanan terperbarui di database dan terlihat oleh Pelanggan secara real-time.

---

### UC-A08: Menugaskan Ojek Langganan (Dispatch via `wa.me`)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A08 |
| **Nama** | Menugaskan Ojek Langganan via WhatsApp |
| **Aktor Utama** | Admin |
| **Aktor Pendukung** | WhatsApp Deep Link (S3) |
| **Prasyarat** | Pesanan berjenis Delivery dan statusnya `DIPROSES`; minimal satu ojek berstatus *Online*. |
| **Pemicu** | Admin menekan tombol "Kirim ke Ojek". |

**Alur Normal:**
1. Sistem menampilkan daftar ojek yang berstatus **Online**.
2. Admin memilih ojek yang akan ditugaskan.
3. Sistem menghasilkan tautan `wa.me` dengan pesan otomatis berisi: kode tiket, titik ambil, nama & nomor WA pelanggan, alamat/patokan, tautan Google Maps, rincian pesanan, status bayar, dan ongkos kirim.
4. Aplikasi membuka WhatsApp dengan pesan yang sudah terisi.
5. Admin mengirim pesan ke ojek yang dipilih.
6. Sistem memperbarui `ojek_id` pada record pesanan dan menandai ojek sebagai `is_busy = TRUE`.

**Alur Alternatif:**
- **1a.** Jika tidak ada ojek yang *Online*, sistem menampilkan pesan peringatan.

**Pasca-kondisi:** Ojek menerima detail pesanan via WhatsApp; pesanan terhubung ke ojek yang ditugaskan.

---

### UC-A09: Melihat Riwayat Pesanan Online

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A09 |
| **Nama** | Melihat Riwayat Pesanan Online |
| **Aktor Utama** | Admin |
| **Prasyarat** | — |
| **Pemicu** | Admin membuka tab Riwayat Pesanan. |

**Alur Normal:**
1. Sistem menampilkan log semua pesanan online yang telah berstatus `SELESAI`.
2. Admin dapat memfilter berdasarkan tanggal atau lokasi.

**Pasca-kondisi:** Admin dapat meninjau histori transaksi online.

---

### UC-A10: Input Pesanan Walk-In (Kasir POS)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A10 |
| **Nama** | Input Pesanan Walk-In (Kasir POS) |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Kasir POS. |
| **Pemicu** | Pelanggan datang langsung ke gerai untuk membeli. |

**Alur Normal:**
1. Admin membuka antarmuka kasir.
2. Admin memilih menu dari katalog yang tampil di layar kasir.
3. Sistem menambahkan item ke keranjang transaksi POS.

**Pasca-kondisi:** Item pesanan walk-in masuk ke keranjang kasir.

---

### UC-A11: Memilih Menu dan Topping (Kasir POS)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A11 |
| **Nama** | Memilih Menu dan Topping pada Kasir POS |
| **Aktor Utama** | Admin |
| **Prasyarat** | Antarmuka kasir aktif. |
| **Pemicu** | Admin menambah item ke keranjang kasir. |

**Alur Normal:**
1. Admin mengetuk produk di antarmuka kasir.
2. Sistem menampilkan pilihan variasi dan topping.
3. Admin memilih dan mengonfirmasi.
4. Item masuk ke keranjang dengan harga yang sudah dikalkulasi.

**Pasca-kondisi:** Item dengan topping masuk ke keranjang kasir.

---

### UC-A12: Mengelola Keranjang Transaksi Kasir

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A12 |
| **Nama** | Mengelola Keranjang Transaksi Kasir |
| **Aktor Utama** | Admin |
| **Prasyarat** | Keranjang kasir berisi minimal satu item. |
| **Pemicu** | Admin perlu mengubah isi keranjang. |

**Alur Normal:**
1. Admin menambah atau mengurangi kuantitas item di keranjang.
2. Admin dapat menghapus item.
3. Admin dapat menambahkan catatan pesanan.
4. Sistem memperbarui total tagihan secara otomatis.

**Pasca-kondisi:** Keranjang kasir mencerminkan pesanan yang benar.

---

### UC-A13: Menghitung Total Pembayaran dan Kembalian

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A13 |
| **Nama** | Menghitung Total Pembayaran dan Kembalian |
| **Aktor Utama** | Admin |
| **Prasyarat** | Keranjang kasir tidak kosong. |
| **Pemicu** | Admin memproses pembayaran tunai. |

**Alur Normal:**
1. Sistem menampilkan total tagihan.
2. Admin memasukkan nominal uang tunai yang diterima dari pelanggan (atau memilih dari tombol pecahan cepat).
3. Sistem menghitung dan menampilkan kembalian secara otomatis.

**Pasca-kondisi:** Nominal kembalian ditampilkan; transaksi siap diselesaikan.

---

### UC-A14: Pembayaran Cash dan QRIS (Kasir POS)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A14 |
| **Nama** | Pembayaran Cash dan QRIS pada Kasir POS |
| **Aktor Utama** | Admin |
| **Aktor Pendukung** | Payment Gateway (S2) |
| **Prasyarat** | Keranjang kasir tidak kosong. |
| **Pemicu** | Admin menyelesaikan transaksi kasir. |

**Alur Normal (Cash):**
1. Admin memilih metode **Cash**.
2. Admin mengonfirmasi nominal diterima dan kembalian.
3. Sistem menyimpan transaksi dengan `payment_status = PAID`, `order_source = POS_WALKIN`.

**Alur Normal (QRIS):**
1. Admin memilih metode **QRIS**.
2. Sistem menghasilkan QR Code QRIS dinamis via Payment Gateway.
3. Pelanggan scan dan bayar.
4. Gateway mengonfirmasi pembayaran; sistem memperbarui `payment_status = PAID`.

**Pasca-kondisi:** Transaksi walk-in tersimpan dengan status lunas.

---

### UC-A15: Mencetak Struk dan Melihat Riwayat Transaksi Kasir

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A15 |
| **Nama** | Mencetak Struk dan Melihat Riwayat Transaksi Kasir |
| **Aktor Utama** | Admin |
| **Prasyarat** | Transaksi kasir telah selesai (UC-A14). |
| **Pemicu** | Admin ingin mencetak struk atau meninjau riwayat kasir. |

**Alur Normal (Cetak Struk):**
1. Sistem menampilkan pratinjau struk transaksi.
2. Admin menekan cetak; struk dikirim ke printer thermal atau disimpan sebagai PDF.

**Alur Normal (Riwayat Kasir):**
1. Admin membuka tab Riwayat Transaksi Kasir.
2. Sistem menampilkan daftar transaksi POS hari ini dan hari sebelumnya.

**Pasca-kondisi:** Struk dicetak; Admin dapat meninjau transaksi kasir historis.

---

### UC-A16: Mengelola Lokasi Operasional

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A16 |
| **Nama** | Mengelola Lokasi Operasional dan Waktu Operasional |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Pengaturan Lokasi. |
| **Pemicu** | Admin ingin mengubah jadwal atau status buka lokasi. |

**Alur Normal:**
1. Admin memilih lokasi (Lokasi Utama atau Pasar Kuliner).
2. Admin mengatur jam buka dan tutup.
3. Admin mengaktifkan atau menonaktifkan status buka (`is_open`).
4. Sistem menyimpan ke tabel `locations`; perubahan terlihat langsung di Web Pelanggan.

**Pasca-kondisi:** Jadwal dan status operasional lokasi diperbarui.

---

### UC-A17: Mengelola Tarif Ongkir dan Daftar Ojek Langganan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-A17 |
| **Nama** | Mengelola Tarif Ongkir dan Status Online Ojek Langganan |
| **Aktor Utama** | Admin |
| **Prasyarat** | Admin berada di modul Pengantaran. |
| **Pemicu** | Admin perlu memperbarui tarif ongkir atau status ojek. |

**Alur Normal (Tarif Ongkir):**
1. Admin menambah, mengubah, atau menghapus zona tarif ongkir.
2. Sistem menyimpan ke tabel `shipping_rates`.

**Alur Normal (Ojek Langganan):**
1. Admin menambah ojek baru: nama, nomor WhatsApp (`628...`), plat kendaraan.
2. Admin mengaktifkan atau menonaktifkan saklar **Online/Offline** per ojek.
3. Sistem memperbarui kolom `is_online` di tabel `ojek_drivers`.

**Pasca-kondisi:** Daftar zona ongkir dan status ojek diperbarui.

---

## BAGIAN 3 — USE CASE OWNER (`mobile_app/`)

---

### UC-O01: Melihat Dashboard Owner

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O01 |
| **Nama** | Melihat Dashboard Owner |
| **Aktor Utama** | Owner |
| **Prasyarat** | Owner telah login ke aplikasi mobile. |
| **Pemicu** | Owner membuka aplikasi atau navigasi ke beranda. |

**Alur Normal:**
1. Sistem menampilkan KPI utama secara real-time:
   - Total penjualan (jumlah transaksi sukses).
   - Total pendapatan bersih.
   - Total biaya pengantaran (akumulasi ongkir).
   - Performa per lokasi (Lokasi Utama vs. Pasar Kuliner).
2. Owner dapat melihat ringkasan tanpa perlu navigasi lebih jauh.

**Pasca-kondisi:** Owner memperoleh gambaran bisnis terkini dalam satu layar.

---

### UC-O02: Monitoring Total Penjualan dan Pendapatan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O02 |
| **Nama** | Monitoring Total Penjualan dan Pendapatan |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka modul Penjualan. |

**Alur Normal:**
1. Sistem menampilkan jumlah transaksi sukses (`order_status = SELESAI`) pada periode yang dipilih.
2. Sistem menampilkan pendapatan kotor (`total_amount`) dan pendapatan bersih produk (`subtotal_amount`).

**Pasca-kondisi:** Owner mengetahui volume dan nilai penjualan.

---

### UC-O03: Laporan Penjualan Berdasarkan Periode

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O03 |
| **Nama** | Laporan Penjualan Berdasarkan Periode |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner memilih filter periode atau lokasi. |

**Alur Normal:**
1. Owner memilih filter periode: **Hari Ini**, **Mingguan**, **Bulanan**, atau **Rentang Tanggal Kustom**.
2. Owner memilih filter lokasi: **Semua Lokasi**, **Lokasi Utama**, atau **Pasar Kuliner**.
3. Sistem menampilkan laporan penjualan yang telah difilter.

**Pasca-kondisi:** Laporan penjualan tersaring sesuai periode dan lokasi yang dipilih.

---

### UC-O04: Melihat Laporan Transaksi Detail

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O04 |
| **Nama** | Melihat Laporan Transaksi Detail |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka tab Laporan Transaksi. |

**Alur Normal:**
1. Sistem menampilkan tabel rincian seluruh transaksi dari dua kanal: **Web Pelanggan** (`order_source = WEB_QR`) dan **POS Kasir** (`order_source = POS_WALKIN`).
2. Owner dapat melihat detail per baris: tanggal, tiket, asal kanal, metode bayar, total, dan status.

**Pasca-kondisi:** Owner dapat meninjau setiap transaksi secara individual.

---

### UC-O05: Laporan Metode Pembayaran (Cash vs QRIS)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O05 |
| **Nama** | Laporan Metode Pembayaran |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka tab Metode Pembayaran. |

**Alur Normal:**
1. Sistem menampilkan grafik perbandingan pendapatan antara **Cash** dan **QRIS**.
2. Sistem menampilkan rincian jumlah transaksi dan nilai per metode pada periode yang dipilih.

**Pasca-kondisi:** Owner mengetahui proporsi penggunaan tiap metode pembayaran.

---

### UC-O06: Laporan Jenis Pesanan (Delivery vs Pickup)

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O06 |
| **Nama** | Laporan Jenis Pesanan |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka tab Jenis Pesanan. |

**Alur Normal:**
1. Sistem menampilkan grafik dan rincian perbandingan volume transaksi antara **Delivery** dan **Pickup**.
2. Sistem menampilkan omzet yang dihasilkan masing-masing jenis pesanan.

**Pasca-kondisi:** Owner mengetahui proporsi dan omzet per jenis pesanan.

---

### UC-O07: Analisis Menu Terlaris

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O07 |
| **Nama** | Analisis Menu Terlaris |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka tab Analisis Menu. |

**Alur Normal:**
1. Sistem menampilkan peringkat menu berdasarkan kuantitas terjual dan kontribusi pendapatan.
2. Sistem menampilkan topping paling banyak dipilih.
3. Owner dapat memfilter berdasarkan periode.

**Pasca-kondisi:** Owner mengetahui produk dan topping terlaris untuk pengambilan keputusan stok dan promosi.

---

### UC-O08: Monitoring Performa Operasional

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O08 |
| **Nama** | Monitoring Performa Operasional |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka modul Performa Operasional. |

**Alur Normal:**
1. Sistem menghitung rata-rata waktu pemrosesan pesanan berdasarkan selisih *timestamp* (`confirmed_at` → `processed_at` → `completed_at`).
2. Sistem menghitung **Tingkat Penyelesaian Pesanan**: persentase pesanan `SELESAI` dibanding total pesanan masuk.
3. Sistem menampilkan perbandingan jumlah pesanan, omzet, dan kecepatan layanan antara Lokasi Utama dan Pasar Kuliner.
4. Sistem menampilkan rekap jumlah pengantaran berhasil per ojek langganan.

**Pasca-kondisi:** Owner memiliki data performa untuk mengevaluasi efisiensi operasional.

---

### UC-O09: Monitoring Biaya Pengantaran

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O09 |
| **Nama** | Monitoring Biaya Pengantaran |
| **Aktor Utama** | Owner |
| **Prasyarat** | — |
| **Pemicu** | Owner membuka modul Biaya Pengantaran. |

**Alur Normal:**
1. Sistem menampilkan total akumulasi ongkos kirim (`shipping_fee`) pada periode yang dipilih, dipisah dari pendapatan produk (`subtotal_amount`).
2. Sistem menampilkan rincian ongkir yang dihasilkan per ojek langganan.
3. Sistem menampilkan rincian ongkir per zona pengantaran.
4. Owner menggunakan data ini untuk rekonsiliasi/setoran ongkir harian kepada ojek.

**Pasca-kondisi:** Owner mengetahui total dan distribusi biaya pengantaran secara rinci.

---

### UC-O10: Ekspor Laporan

| Field | Keterangan |
| :--- | :--- |
| **ID** | UC-O10 |
| **Nama** | Ekspor Laporan |
| **Aktor Utama** | Owner |
| **Prasyarat** | Owner berada di halaman laporan manapun. |
| **Pemicu** | Owner menekan tombol Ekspor. |

**Alur Normal:**
1. Owner memilih format ekspor: **PDF** atau **CSV / Excel**.
2. Owner memilih jenis laporan: penjualan, biaya pengantaran, atau performa operasional.
3. Sistem menghasilkan file laporan sesuai format.
4. Owner mengunduh atau membagikan file.

**Pasca-kondisi:** Laporan tersimpan atau dibagikan dalam format yang dipilih.

---

## Ringkasan Use Case

| ID | Nama Use Case | Aktor |
| :--- | :--- | :--- |
| UC-P01 | Akses Halaman Pemesanan via QR Code atau Tautan | Pelanggan |
| UC-P02 | Melihat Katalog Menu | Pelanggan |
| UC-P03 | Mencari dan Memfilter Menu | Pelanggan |
| UC-P04 | Memilih Menu dan Kustomisasi Topping | Pelanggan |
| UC-P05 | Mengelola Keranjang Belanja | Pelanggan |
| UC-P06 | Memilih Jenis Pesanan (Delivery atau Pickup) | Pelanggan |
| UC-P07 | Checkout dan Pembayaran | Pelanggan, S1, S2 |
| UC-P08 | Melacak Status Pesanan | Pelanggan, S1 |
| UC-P09 | Melihat Informasi Status Pengantaran | Pelanggan |
| UC-P10 | Melihat Riwayat Pesanan | Pelanggan |
| UC-P11 | Menerima Struk via WhatsApp | Pelanggan, S3 |
| UC-A01 | Melihat Dashboard Admin | Admin |
| UC-A02 | Mengelola Katalog Menu | Admin |
| UC-A03 | Mengelola Kategori Menu | Admin |
| UC-A04 | Mengelola Variasi dan Topping Menu | Admin |
| UC-A05 | Memperbarui Status Ketersediaan Menu | Admin |
| UC-A06 | Melihat dan Mengelola Pesanan Masuk | Admin |
| UC-A07 | Memperbarui Status Pesanan | Admin |
| UC-A08 | Menugaskan Ojek Langganan via WhatsApp | Admin, S3 |
| UC-A09 | Melihat Riwayat Pesanan Online | Admin |
| UC-A10 | Input Pesanan Walk-In (Kasir POS) | Admin |
| UC-A11 | Memilih Menu dan Topping (Kasir POS) | Admin |
| UC-A12 | Mengelola Keranjang Transaksi Kasir | Admin |
| UC-A13 | Menghitung Total Pembayaran dan Kembalian | Admin |
| UC-A14 | Pembayaran Cash dan QRIS (Kasir POS) | Admin, S2 |
| UC-A15 | Mencetak Struk dan Melihat Riwayat Transaksi Kasir | Admin |
| UC-A16 | Mengelola Lokasi Operasional | Admin |
| UC-A17 | Mengelola Tarif Ongkir dan Daftar Ojek Langganan | Admin |
| UC-O01 | Melihat Dashboard Owner | Owner |
| UC-O02 | Monitoring Total Penjualan dan Pendapatan | Owner |
| UC-O03 | Laporan Penjualan Berdasarkan Periode | Owner |
| UC-O04 | Melihat Laporan Transaksi Detail | Owner |
| UC-O05 | Laporan Metode Pembayaran (Cash vs QRIS) | Owner |
| UC-O06 | Laporan Jenis Pesanan (Delivery vs Pickup) | Owner |
| UC-O07 | Analisis Menu Terlaris | Owner |
| UC-O08 | Monitoring Performa Operasional | Owner |
| UC-O09 | Monitoring Biaya Pengantaran | Owner |
| UC-O10 | Ekspor Laporan | Owner |

**Total: 38 use case** (11 Pelanggan · 17 Admin · 10 Owner)
