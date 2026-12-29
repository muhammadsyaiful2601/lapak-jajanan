# Dokumentasi Use Case — Lapak Jajanan

**Versi:** 1.0  
**Tanggal:** 28 Desember 2026  
**Repository:** `Lapak jajanan`  
**Cabang/penyegar:** `pbl` pada `c458c3b` (plus perubahan working tree yang tidak dipush)  
**Sumber kode:** `mobile_app/`, `web_qr/`, `supabase/`, dan `database/database_schema.sql`  
**Batas dokumen:** Dokumen ini hanya memetakan perilaku yang terlihat di kode. Fitur yang masih placeholder, mock, atau belum berjalan end-to-end disebut secara eksplisit.

> **Cara membaca:** Bagian 1 memetakan aktor, batas sistem, dan route. Bagian 2 berisi diagram PlantUML. Bagian 3 berisi tabel skenario per use case. Bagian 4 mencatat ketepatan/kendala kode yang penting agar laporan tidak melebih-lebihkan fitur. Bagian 5 adalah ringkasan aktor dan jumlah use case.

---

## 1. Identifikasi Aktor & Batas Sistem

### 1.1 Aktor

| ID | Aktor | Tipe | Peran di kode | Catatan batas |
| :--- | :--- | :--- | :--- | :--- |
| A1 | **Pelanggan / Pembeli** | Human, web | Pengguna `web_qr/` yang memesan, membayar, melacak, dan melihat riwayat pesanan. Tidak login; identitas diambil dari nama/WhatsApp dan token/kode tiket. | Hanya route customer. Tidak ada admin/owner di `web_qr/src/App.tsx`. |
| A2 | **Kasir / Admin** | Human, mobile | Staf operasional Flutter: kasir POS, kelola pesanan web, konfirmasi pembayaran, tugas driver, katalog, lokasi, tarif ongkir, dan pengatur ojek. | UI memakai shell admin yang sama. RLS membedakan `admin`, `kasir`, dan `owner` pada `app_metadata.role`. Kasir dapat membaca/memperbarui orders dan mengonfirmasi pembayaran; admin adalah pemilik izin manajemen katalog/lokasi/store settings. |
| A3 | **Owner** | Human, mobile | Pemilik usaha: dashboard/analitik/laporan read-only, pengaturan tempat/tarif ongkir/ojek, dan profil. | UI owner umumnya read-only untuk analitik. RLS mengizinkan owner membaca orders/order_items dan menulis settings/lokasi/ojek. Tidak ada UI owner untuk POS atau manajemen pesanan. |
| A4 | **Demo Mode** | Mode lokal, mobile | Pemakai saat Supabase belum dikonfigurasi: halaman login menampilkan pemilih “Halaman Admin”/“Halaman Owner” tanpa login. | Tidak ada backend, Supabase Realtime, atau transaksi sungguhan. Data bersifat lokal/demo. |
| A5 | **Midtrans** | Sistem eksternal | Gateway payment QRIS: membuat charge QRIS, menerima webhook, dan mengembalikan status/QR. | Tidak dipakai oleh mobile POS; POS QRIS adalah simulasi. Midtrans juga dipakai `simulate-qris-payment` hanya di mode mock/UAT. |
| A6 | **OSRM** | Sistem eksternal | Public routing API untuk estimasi jalur jalan di halaman checkout web. | Hanya klien web. Edge Function tetap menghitung ongkir dengan Haversine. Timeout 5 detik, fallback Haversine. |
| A7 | **WhatsApp** | Sistem eksternal | Tautan `wa.me` untuk share lokasi pelanggan dan pesan/redirect ke driver; struk otomatis sesuai komentar PRD, tetapi kode yang ditemukan hanya deep link. | Tidak ada WhatsApp Cloud API/server send. Pembukaan WhatsApp dapat gagal; pesanan tetap tetap dalam statusnya. |
| A8 | **GitHub** | Sistem eksternal | Sumber release APK dan webhook `release` untuk mengisi `app_versions`. | Hook hanya Android dan hanya event `published` non-draft/non-prerelease. |
| A9 | **Supabase** | Sistem internal backend | PostgreSQL, Auth, Realtime, Storage, Edge Functions, pg_cron, dan RLS. | Batas utama antara klien dan backend. Edge Functions memakai service role; sebagian akses klien dibatasi RLS. |

### 1.2 Batas Sistem dan Integrasi

| Boundary | Isi | Catatan |
| :--- | :--- | :--- |
| **Web QR Pelanggan** (`web_qr/`) | React + TypeScript + Vite; menu, cart, checkout, payment, tracking, history. | Customer-only, tanpa login. Memakai Supabase client untuk data publik dan Edge Functions untuk order/payment/tracking/history. |
| **Aplikasi Mobile Admin/Kasir** (`mobile_app/`) | Flutter/Dart; GoRouter, shell admin/owner, POS, order management, catalog, lokasi/ongkir/ojek, riwayat. | Staff/owner login via Supabase Auth. Sebagian data dibaca/tulis langsung dari Supabase; update aplikasi membaca `app_versions`. |
| **Portal Owner** | OwnerShell dan halaman owner pada aplikasi mobile yang sama. | Route `/owner/...`; sebagian subroute memakai `OwnerDashboardPage` dengan tab berbeda, sedangkan `/owner/settings` memakai `OwnerLocationsPage`. |
| **Supabase Backend** | Postgres, RLS, Realtime, Storage, Edge Functions, pg_cron. | Edge Functions memakai JWT verification di gateway nonaktif dan service-role DB client; klien publik tetap tunduk pada RLS. |
| **Midtrans** | QRIS charge dan webhook. | Webhook memverifikasi SHA-512. Tidak ada refund/reconciliation di backend. |
| **OSRM** | Public OSRM route API. | Hanya untuk estimasi/display di klien checkout. |
| **WhatsApp** | `wa.me` deep link. | Tidak ada pengiriman server-side. |
| **GitHub** | Release webhook dan `app_versions`. | Android-only update path pada hook. |

**Integrasi yang benar-benar ada:**

- **Midtrans QRIS:** `create-online-order` membuat charge QRIS; `qris-webhook` memverifikasi dan memperbarui status; `payment-status` mengembalikan status dan bisa memperpanjang/memexpirasi pesanan; `simulate-qris-payment` hanya untuk mock/UAT dan diblokir di production.
- **OSRM:** `web_qr/src/lib/distance.ts:77-115` memanggil `router.project-osrm.org` dengan timeout 5 detik; gagal/timeout → Haversine. Server tidak memakai OSRM.
- **WhatsApp:** `mobile_app/lib/utils/whatsapp_dispatch_helper.dart` membangun pesan driver dan membuka `wa.me`; web checkout memakai `wa.me` untuk share lokasi. Tidak ada API WhatsApp.
- **GitHub:** `github-release-hook` memverifikasi HMAC dan upsert `app_versions`; mobile app membaca `app_versions` dan menampilkan dialog update.
- **Supabase Storage:** `menu-images` public read, authenticated write; proof upload web menargetkan bucket ini. `notification-sounds` untuk suara notifikasi.

### 1.3 Peta Route Mobile (`mobile_app/lib/core/router/app_router.dart:45-146`)

| Route | Halaman / Widget | Shell | Peran dan catatan |
| :--- | :--- | :--- | :--- |
| `/login` | `LoginPage` | Tanpa shell | Login email/kata sandi. Jika Supabase tidak dikonfigurasi, tampilkan pemilih Demo Admin/Owner. Setelah login sukses, selalu `context.go('/')`. |
| `/profile` | `ProfilePage` | AppShell | Email, peran dari `app_metadata['role']`, tombol kembali ke `/owner` bila peran owner, dan logout. |
| `/` | `AdminDashboardPage` | AppShell | Dasbor admin/staf. |
| `/admin/menu` | `CatalogPage` | AppShell | Manajemen katalog menu. |
| `/admin/categories` | `CategoriesPage` | AppShell | Manajemen kategori. |
| `/admin/toppings` | `ToppingsPage` | AppShell | Manajemen variasi/topping. |
| `/admin/orders` | `OrdersPage` | AppShell | Daftar/detail pesanan pelanggan, filter, status, driver, pembayaran, WhatsApp. |
| `/admin/transactions` | `TransactionHistoryPage` | AppShell | Riwayat transaksi POS dan web (memakai `PosHistoryView`). |
| `/admin/pos-history` | `PosHistoryPage` | AppShell | Riwayat khusus transaksi POS. |
| `/admin/locations` | `LocationsPage` | AppShell | Lokasi, jam operasional, tarif ongkir, ojek, dan pengaturan terkait. |
| `/pos` | `PosPage` | AppShell | Terminal kasir POS. |
| `/owner` | `OwnerDashboardPage` | OwnerShell | Dasbor owner: KPI, tren, metode pembayaran, jenis pesanan, best-seller, transaksi terbaru. |
| `/owner/sales` | `OwnerDashboardPage` | OwnerShell | Tab laporan penjualan. |
| `/owner/transactions` | `OwnerDashboardPage` | OwnerShell | Tab laporan transaksi. |
| `/owner/payment-methods` | `OwnerDashboardPage` | OwnerShell | Tab laporan metode pembayaran. |
| `/owner/order-types` | `OwnerDashboardPage` | OwnerShell | Tab laporan jenis pesanan. |
| `/owner/monitoring` | `OwnerDashboardPage` | OwnerShell | Tab monitoring operasional. |
| `/owner/analytics` | `OwnerDashboardPage` | OwnerShell | Tab analitik owner. |
| `/owner/settings` | `OwnerLocationsPage` | OwnerShell | Pengaturan tempat, ongkir, ojek, dan suara. |
| `/owner/settings/locations` | `OwnerLocationsPage` | OwnerShell | Halaman pengaturan tempat yang sama. |
| route lain | `errorBuilder` | — | Halaman “Halaman tidak ditemukan” dengan pesan ramah. |

Catatan route: `/owner/sales`, `/owner/transactions`, `/owner/payment-methods`, `/owner/order-types`, `/owner/monitoring`, dan `/owner/analytics` semuanya memuat `OwnerDashboardPage`; memilih tab dilakukan berdasarkan path di `owner_dashboard_page.dart:23-49`. `/owner/settings` dan `/owner/settings/locations` memakai `OwnerLocationsPage`.

### 1.4 Peta Route Web QR (`web_qr/src/App.tsx:10-26`)

| Route | Halaman | Shell | Peran |
| :--- | :--- | :--- | :--- |
| `/` | `MenuPage` | `Layout` (header + bottom nav) | Katalog, lokasi, pencarian/filter, detail menu, keranjang. |
| `/cart` | `CartPage` | `Layout` | Kelola keranjang, kustomisasi, ringkasan harga. |
| `/checkout` | `CheckoutPage` | Full-screen | Pilih delivery/pickup, form, lokasi/ongkir, metode bayar, buat pesanan. |
| `/pay/:ticketCode` | `PaymentPage` | Full-screen | Status pembayaran, QR Midtrans atau QR statis, unggah bukti, simulasi demo. |
| `/track/:trackingToken` | `TrackingPage` | Full-screen | Lacak pesanan berdasarkan token. |
| `/riwayat` | `HistoryPage` | Full-screen | Cari riwayat dengan WhatsApp + kode tiket. |

Tidak ada route admin/owner di web QR.

### 1.5 Penegasan Peran, RLS, dan Demo

- **Autentikasi:** `AuthService` memakai Supabase Email/Password. Peran disimpan di `app_metadata.role` dan dibaca oleh profile/notifikasi/RLS. `app_router.dart` hanya memerlukan sesi, bukan peran.
- **Owner bukan otomatis di halaman owner:** setelah login sukses, `LoginPage` selalu menuju `/`. Halaman owner dapat diakses lewat `/owner` atau tombol “Kembali ke portal” di profil bila peran owner. Demo mode memakai tombol “Halaman Owner” langsung ke `/owner`.
- **RLS:** kebijakan memakai `auth.jwt() -> 'app_metadata' ->> 'role'`. Contoh: `admin_manage_menus`, `admin_manage_locations`, `admin_manage_ojek` hanya `admin`; `staff_read_orders`/`staff_update_orders` mengizinkan `admin`, `kasir`, `owner`; `owner_read_orders`/`owner_read_order_items` untuk owner; `staff_update_store_settings` untuk admin/owner. Anon dapat membaca katalog/store_settings tetapi tidak mengubah orders.
- **Dengan demikian**, UI memiliki shell berbeda dan label peran, tetapi guard role di router belum ada. Akses halaman owner bergantung pada RLS dan data yang dapat dibaca; jangan dianggap sebagai isolasi peran yang penuh.
- **Demo mode:** `AppConfig.isConfigured` menentukan login form vs pemilih halaman. Bila tidak terkonfigurasi, fitur yang butuh backend menampilkan pesan/demo dan tidak melakukan transaksi sungguhan.
- **Web customer:** anon, tanpa login. Otorisasi bergantung pada token/tiket/WhatsApp+ticket dan RLS. Ini juga alasan beberapa alur bukti pembayaran web perlu dicatat sebagai kendala (bagian 4).

---

## 2. Diagram Use Case (PlantUML)

Diagram ini memakai `left to right direction`. Use case web, mobile, owner, dan backend dikelompokkan dalam kotak sistem. Relasi `<<include>>` dipakai untuk alur yang dimasukkan secara wajib; `<<extend>>` dipakai untuk pengembangan alternatif (mis. metode bayar QRIS). Arah extend ditulis dari use case extension ke base.

```plantuml
@startuml
left to right direction
skinparam packageStyle rectangle
skinparam usecase {
  BackgroundColor #FFFFFF
  BorderColor #5B4636
  ArrowColor #5B4636
}

actor "Pelanggan\n(Pembeli Web)" as Pelanggan
actor "Kasir / Admin\n(Mobile)" as Kasir
actor "Owner\n(Mobile)" as Owner
actor "Demo Mode\n(Tanpa Supabase)" as Demo
actor "Midtrans" as Midtrans
actor "OSRM" as OSRM
actor "WhatsApp" as WhatsApp
actor "GitHub" as GitHub

rectangle "Sistem Lapak Jajanan" {
  package "Web QR Pelanggan" {
    usecase "UC-W01 Akses Katalog, Pilih Gerai, dan Cari/Filter Menu" as W01
    usecase "UC-W02 Kelola Keranjang dan Kustomisasi" as W02
    usecase "UC-W03 Checkout Delivery/Pickup dan Buat Pesanan Online" as W03
    usecase "UC-W04 Bayar QRIS Midtrans Instant" as W04
    usecase "UC-W05 Bayar QRIS Statis Manual dan Unggah Bukti" as W05
    usecase "UC-W06 Lacak Pesanan" as W06
    usecase "UC-W07 Lihat Riwayat Pesanan" as W07
  }

  package "Aplikasi Mobile Admin dan Kasir" {
    usecase "UC-M01 Masuk ke Portal dan Kelola Profil" as M01
    usecase "UC-M02 Transaksi POS Tunai" as M02
    usecase "UC-M03 Transaksi POS QRIS Simulasi" as M03
    usecase "UC-M04 Kelola dan Proses Pesanan Pelanggan" as M04
    usecase "UC-M05 Konfirmasi Pembayaran Tunai/QRIS Manual" as M05
    usecase "UC-M06 Tugaskan Ojek dan Kirim Tautan WhatsApp" as M06
    usecase "UC-M07 Kelola Katalog, Lokasi, Tarif Ongkir, dan Ojek" as M07
    usecase "UC-M08 Lihat Riwayat Transaksi" as M08
  }

  package "Portal Owner" {
    usecase "UC-O01 Pantau Dashboard, Analitik, dan Laporan Owner" as O01
    usecase "UC-O02 Kelola Tempat, Tarif Ongkir, dan Ojek (Owner)" as O02
  }

  package "Backend dan Integrasi" {
    usecase "UC-S01 Buat Pesanan Online dan Hitung Ongkir di Server" as S01
    usecase "UC-S02 Terima Webhook Midtrans dan Perbarui Status Pembayaran" as S02
    usecase "UC-S03 Cek Status Pembayaran dan Keluaran Kedaluwarsa" as S03
    usecase "UC-S04 Lacak dan Lihat Riwayat Pesanan via Edge Function" as S04
    usecase "UC-S05 Terima Notifikasi Release GitHub dan Kelola Versi Aplikasi" as S05
  }
}

Pelanggan --> W01
Pelanggan --> W02
Pelanggan --> W03
Pelanggan --> W04
Pelanggan --> W05
Pelanggan --> W06
Pelanggan --> W07
Kasir --> M01
Kasir --> M02
Kasir --> M03
Kasir --> M04
Kasir --> M05
Kasir --> M06
Kasir --> M07
Kasir --> M08
Owner --> O01
Owner --> O02
Demo --> M01 : pilih halaman demo

W02 --> W03 : lanjut checkout
W03 ..> S01 : <<include>>
W04 ..> W03 : <<extend>>
W05 ..> W03 : <<extend>>
W06 ..> S04 : <<include>>
W07 ..> S04 : <<include>>
W05 --> M05 : verifikasi gerai

M04 ..> M05 : <<include>>
M04 ..> M06 : <<include>>
M05 --> M04 : perbarui status pembayaran
M06 --> WhatsApp : wa.me deep link
M03 --> M02 : pilih metode bayar POS

W03 --> OSRM : rute jalan (klien)
W03 --> WhatsApp : share lokasi
S01 --> Midtrans : create QRIS charge
S02 --> Midtrans : verifikasi SHA-512
S05 --> GitHub : webhook release

note bottom of S01
  Semua use case backend memakai Supabase Postgres,
  Edge Functions, Realtime, Storage, dan pg_cron.
  OSRM hanya klien; server menghitung ongkir dengan Haversine.
end note

note right of W05
  Kode saat ini: createOnlineOrder menolak respons QRIS
  tanpa objek payment, dan anon tidak punya UPDATE orders.
  Alur statis belum berjalan end-to-end pada skema baseline.
end note

@enduml
```

**Cara render:** tempel ke plantuml.com, VS Code PlantUML, atau CLI PlantUML. Diagram sengaja dibuat horizontal agar proporsional saat diekspor ke laporan.

---

## 3. Tabel Spesifikasi Use Case

Setiap tabel memakai format yang diminta. Angka pada alur utama mengikuti urutan yang dapat dilacak di kode; rujukan `file:line` adalah penanda, bukan jalur eksekusi yang harus dihitung manual.

### 3.1 Web QR Pelanggan

#### UC-W01 — Akses Katalog, Pilih Gerai, dan Cari/Filter Menu

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W01 — Akses Katalog, Pilih Gerai, dan Cari/Filter Menu |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan membuka halaman web melalui QR/tautan, menentukan gerai/lokasi, melihat katalog menu dan status operasional, lalu mencari/filter/mengurutkan menu. |
| **Precondition** | `web_qr` dapat dijalankan; Supabase dikonfigurasi (atau muncul `SetupNotice`); data `categories`, `menus`, `menu_toppings`, dan `locations` tersedia; gerai aktif atau tetap dapat dilihat statusnya. |
| **Main Flow** | 1. Pelanggan membuka `/` atau tautan QR dengan parameter lokasi. `web_qr/src/lib/location.ts:19-99` membaca/validasi `?location=` (slug/UUID), menyimpan pilihan di sessionStorage, dan menetapkan gerai aktif atau menampilkan pemilihan.<br>2. `MenuPage.tsx:53-175` memuat kategori, menu, dan topping; menu terhapus/tidak tersedia disaring.<br>3. Sistem menampilkan nama/alamat/jam operasional gerai dan status buka/tutup (`MenuPage.tsx:209-223`).<br>4. Pelanggan membuka kategori, mengetik kata kunci, atau memilih urutan populer/murah/nama (`MenuPage.tsx:194-207`, `:256-308`).<br>5. Sistem menyaring menu dan menampilkan hasil; bila kosong, menampilkan state “tidak ada hasil” (`MenuPage.tsx:339-358`).<br>6. Pelanggan membuka detail menu dan kustomisasi (variasi/topping/note), lalu menambahkan ke keranjang (UC-W02). |
| **Alternative / Exception Flow** | 2a. Parameter lokasi tidak ada/tidak valid: sistem menampilkan pemilihan gerai atau memakai gerai pertama yang tersedia.<br>2b. Tidak ada gerai/koordinat: checkout akan meminta tautan QR/gerai yang valid; katalog tetap dapat ditampilkan bila data menu ada.<br>3a. Gerai tutup: status tutup ditampilkan; checkout menawarkan modal “Gerai Sedang Tutup” dengan opsi batal atau lanjut (khusus `allowClosedStore`), tanpa mengubah jadwal.<br>4a. Tidak ada menu yang cocok: pesan kosong dan/atau tarik ulang data.<br>5a. Gagal memuat Supabase: menampilkan error/setup notice dan ajakan muat ulang. |
| **Postcondition** | Pelanggan berada di halaman katalog dengan konteks gerai dan filter yang dipilih; dapat melanjutkan ke keranjang/checkout. |
| **Dasar Kode** | `web_qr/src/App.tsx:14-17`; `web_qr/src/lib/location.ts:19-99`; `web_qr/src/pages/MenuPage.tsx:53-223`, `:339-358`; `web_qr/src/components/Layout.tsx`. |

#### UC-W02 — Kelola Keranjang dan Kustomisasi

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W02 — Kelola Keranjang dan Kustomisasi |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan menambahkan, mengubah kuantitas, mengedit kustomisasi, atau menghapus item; melihat subtotal dan ringkasan keranjang. |
| **Precondition** | Pelanggan berada di katalog/keranjang; data menu/topping/varian tersedia; setidaknya ada item atau pelanggan ingin menambah item. |
| **Main Flow** | 1. Pelanggan membuka detail menu dan memilih varian (mis. reguler/jumbo), topping, dan note (`MenuPage.tsx:390-400`; `MenuDetailSheet`).<br>2. Sistem menghitung harga item (harga dasar + tambahan varian/topping) dan menambahkan ke `CartContext`.<br>3. Pelanggan membuka `/cart` atau keranjang; sistem menampilkan item, varian/topping, harga satuan, kuantitas, dan subtotal (`CartPage.tsx:147`, `:424-443`).<br>4. Pelanggan menambah/mengurangi kuantitas; bila mencapai nol, item dihapus (`MenuPage.tsx:425-460`; `CartPage.tsx:335-381`).<br>5. Pelanggan mengedit kustomisasi/note melalui sheet detail (`CartPage.tsx:496-508`).<br>6. Sistem menyinkronkan ketersediaan menu dan menampilkan total; bila keranjang kosong, menampilkan state kosong dan ajakan lihat menu (`CartPage.tsx:240-249`). |
| **Alternative / Exception Flow** | 2a. Menu/topping menjadi tidak tersedia: kartu/keranjang menandai ketersediaan ulang; checkout akan menolak bila ada item tidak tersedia (`checkout-validation.ts:44-49`).<br>3a. Kuantitas dikurangi ke nol: item dihapus.<br>4a. Keranjang kosong: state kosong, tidak ada submit.<br>5a. Kustomisasi tidak valid/tersedia: sistem membatalkan/edit dan tidak mengizinkan harga tidak valid. |
| **Postcondition** | Keranjang berisi item, kustomisasi, kuantitas, dan harga yang konsisten; siap di-checkout. |
| **Dasar Kode** | `web_qr/src/context/CartContext.tsx`; `web_qr/src/lib/cart.ts`; `web_qr/src/pages/MenuPage.tsx:390-476`; `web_qr/src/pages/CartPage.tsx:147-508`; `web_qr/src/components/catalog/MenuDetailSheet.tsx`. |

#### UC-W03 — Checkout Delivery/Pickup dan Buat Pesanan Online

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W03 — Checkout Delivery/Pickup dan Buat Pesanan Online |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan memilih delivery/pickup, mengisi data alamat/lokasi, melihat ongkir, memilih metode bayar, dan membuat pesanan melalui Edge Function. |
| **Precondition** | Keranjang tidak kosong dan tidak ada item tidak tersedia; Supabase terkonfigurasi; gerai dan pengaturan ongkir terambil; untuk delivery, titik koordinat/alamat/patokan tersedia. |
| **Main Flow** | 1. Pelanggan membuka `/checkout`; sistem memuat `store_settings` (base fee, fee/km, multiplier, max km) dan koordinat gerai terbaru non-deleted (`CheckoutPage.tsx:120-175`).<br>2. Pelanggan memilih Delivery/Pickup, mengisi nama, WhatsApp, alamat, patokan, dan lokasi pengiriman (GPS, peta/manual, atau share lokasi via WhatsApp) (`CheckoutPage.tsx:260-287`, `:662-825`).<br>3. Sistem menghitung ongkir: memakai OSRM bila tersedia (debounce 400 ms, timeout 5 detik), jika gagal/timeout memakai Haversine × `delivery_distance_multiplier`; formula `<=1 km: base`, `>1 km: base + (ceil(km)-1)*feePerKm`; bila melewati `delivery_max_km`, ditolak (`distance.ts:126-201`; `CheckoutPage.tsx:186-250`).<br>4. Sistem memvalidasi form: Supabase, keranjang, item tersedia, gerai terpilih, jam buka (kecuali “lanjut meski tutup”), nama, WhatsApp 9–15 digit, alamat/patokan delivery, batas 500 karakter, pembebasan ongkir, dan batas jarak (`checkout-validation.ts:37-110`; `CheckoutPage.tsx:289-335`).<br>5. Pelanggan memilih Cash atau QRIS Instant lalu submit. Kode tiket dibuat lewat RPC `next_ticket_code` (`CheckoutPage.tsx:98-116`, `:341-379`; `web_qr/src/lib/ticketCode.ts:37-70`).<br>6. Klien memanggil `create-online-order` dengan item/varian/topping/alamat/koordinat/metode bayar (`payments.ts:187-220`). Edge Function memvalidasi ulang, menghitung harga dari database, memakai Haversine untuk ongkir, dan menyimpan order+items lewat RPC `create_online_order` (`create-online-order/index.ts:186-453`).<br>7. Bila berhasil, sistem menyimpan tracking token/kontak, membersihkan keranjang, dan mengarahkan: QRIS dengan `payment` → `/pay/:ticket?token=...`; QRIS dengan `qr_image_url` → `/pay/:ticket?token=...&manual=1`; kasus lain → tracking atau `/pay/:ticket` (`CheckoutPage.tsx:385-420`). |
| **Alternative / Exception Flow** | 2a. GPS ditolak/tidak ada: pelanggan memakai pin peta/manual atau share lokasi; delivery tetap wajib punya koordinat/alamat.<br>3a. OSRM gagal/timeout: fallback Haversine; label UI “Estimasi garis lurus”.<br>3b. Jarak melebihi max km: checkout menolak dengan pesan batas jarak.<br>4a. Form tidak valid: pesan spesifik (nama, WhatsApp, alamat, patokan, 500 karakter, ongkir belum siap, dll.).<br>4b. Gerai tutup: modal konfirmasi; batal atau lanjut dengan `allowClosedStore`.<br>5a. Kode tiket bentrok (23505): klien membuat kode baru dan maksimal 3 percobaan; bila tetap gagal, order tidak dibuat.<br>6a. Edge 400/409/429/403/500/502: tampilkan error; bila charge Midtrans gagal, order bisa tersimpan dengan `payment_status=FAILED` dan `gateway_status=charging_failed` tanpa retry otomatis/refund.<br>6b. `createOnlineOrder` saat ini menolak respons QRIS yang tidak punya objek `payment`; karena itu jalur QRIS statis/server-side non-live tidak berakhir di halaman bayar pada kode client ini (lihat bagian 4). |
| **Postcondition** | Order online tersimpan dengan status pesanan `MENUNGGU_KONFIRMASI`, payment `PENDING` (CASH atau QRIS), rincian item, subtotal/ongkir/total, dan tracking token; pelanggan diarahkan ke halaman bayar/tracking. Bila gagal, tidak ada order baru atau order gagal tetap terdokumentasi sesuai respons. |
| **Dasar Kode** | `web_qr/src/pages/CheckoutPage.tsx:98-175`, `:186-335`, `:337-425`; `web_qr/src/lib/distance.ts:77-201`; `web_qr/src/lib/checkout-validation.ts:37-110`; `web_qr/src/lib/payments.ts:187-220`; `supabase/functions/create-online-order/index.ts:186-541`; `database/database_schema.sql` (tabel orders/order_items/store_settings). |

#### UC-W04 — Bayar QRIS Midtrans Instant

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W04 — Bayar QRIS Midtrans Instant |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan membayar QRIS yang dibuat Midtrans di halaman `/pay/:ticketCode`, dengan status dipantau lewat polling/Realtime dan webhook. |
| **Precondition** | Order QRIS sudah dibuat dengan `payment_gateway_enabled=true` dan respons `payment` berisi `qr_string`/`qr_url`/expiry; halaman `/pay/:ticketCode` dibuka. |
| **Main Flow** | 1. Halaman membaca `ticketCode` dan token tracking, lalu memanggil `payment-status` (`PaymentPage.tsx:136-182`; `payments.ts:222-238`).<br>2. Sistem menampilkan metode, nominal, sisa waktu 15 menit (berdasarkan `expires_at`), dan QR live dari `qr_string` atau `qr_url` (`PaymentPage.tsx:226-262`, `:420-461`).<br>3. Pelanggan membuka app bank/e-wallet, memindai QR, dan menyelesaikan pembayaran.<br>4. Sistem mempoll status setiap 10 detik sambil `PENDING` dan berlangganan Realtime `orders` (`PaymentPage.tsx:184-231`).<br>5. Midtrans mengirim webhook; `qris-webhook` memverifikasi SHA-512, amount, dan status, lalu mengupdate payment/gateway fields (`qris-webhook/index.ts:53-110`; `_shared/midtrans.ts:262-287`).<br>6. Halaman memperbarui status; bila `PAID`, menampilkan lunas dan tombol “Lihat Status Pesanan”/“Pesan Menu Lainnya” (`PaymentPage.tsx:579-614`). |
| **Alternative / Exception Flow** | 2a. QR belum tersedia: menampilkan “QR belum tersedia.”<br>3a. Mode demo/mock: QR tidak bisa dibayar di app bank; muncul notice dan tombol “Simulasikan Pembayaran (Demo)” (`PaymentPage.tsx:430-437`, `:528-538`).<br>4a. Webhook gagal/tanda tangan salah: 401; amount tidak cocok: 400; order gateway tidak dikenali: 404; server error: 500 agar Midtrans bisa retry.<br>4b. QRIS kedaluwarsa/expired: halaman menampilkan pembayaran kedaluwarsa dan ajakan pesan ulang (`PaymentPage.tsx:617-644`).<br>4c. Polling/Realtime jeda: status dapat dianggap tertunda; tombol “Cek Status Pembayaran” memuat ulang.<br>5a. Webhook tidak mengubah `order_status`; pesanan tetap menunggu konfirmasi gerai. Tidak ada audit log dan tidak ada refund/reconciliation. |
| **Postcondition** | `payment_status` menjadi `PAID` (atau `EXPIRED`/`FAILED` sesuai notifikasi/kedaluwarsa), dengan gateway/transaction/expiry/`paid_at`; halaman menampilkan hasil. Status fulfillment pesanan tetap ditentukan kasir/owner. |
| **Dasar Kode** | `web_qr/src/pages/PaymentPage.tsx:136-262`, `:420-644`; `web_qr/src/lib/payments.ts:222-251`; `supabase/functions/qris-webhook/index.ts:53-110`; `supabase/functions/payment-status/index.ts:97-155`; `supabase/functions/_shared/midtrans.ts:262-287`. |

#### UC-W05 — Bayar QRIS Statis Manual dan Unggah Bukti

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W05 — Bayar QRIS Statis Manual dan Unggah Bukti |
| **Aktor** | Pelanggan / Pembeli (web) dan Kasir/Admin (mobile) untuk verifikasi |
| **Deskripsi Singkat** | Ketika gateway Midtrans nonaktif, pelanggan melihat QRIS statis dari `store_settings.qr_image_url`, melakukan transfer manual, mengunggah bukti, lalu kasir memverifikasi dan menandai lunas. |
| **Precondition** | `payment_gateway_enabled=false`; order QRIS `PENDING`; `qr_image_url` tersedia; halaman `/pay/:ticketCode?manual=1`; kasir punya akses RLS untuk update orders. |
| **Main Flow** | 1. Checkout membuat order QRIS; server non-live mengembalikan `qr_image_url` tanpa `payment` (`create-online-order/index.ts:432-452`). Klien seharusnya membuka `/pay/:ticket?manual=1` (`CheckoutPage.tsx:407-415`).<br>2. Halaman membaca `store_settings.qr_image_url` dan menampilkan gambar QR statis; menyembunyikan countdown live; menampilkan info “setelah transfer diverifikasi gerai” (`PaymentPage.tsx:79`, `:90-104`, `:420-474`).<br>3. Pelanggan melakukan transfer manual dan memilih file bukti, lalu “Unggah Bukti”. Klien mengupload ke bucket `menu-images`, mendapat public URL, dan menulis `orders.payment_proof_url` (`PaymentPage.tsx:106-134`, `:475-505`).<br>4. Sistem menampilkan “bukti berhasil diunggah, menunggu verifikasi gerai”; status tetap `PENDING`.<br>5. Kasir membuka pesanan di mobile, memeriksa bukti, dan menekan verifikasi QRIS; repository mengupdate `payment_status=PAID`, `paid_at`, `updated_at` dengan syarat QRIS/PENDING (`online_order_repository.dart:184-213`; `orders_page.dart:1838-1886`).<br>6. Pesanan dapat diselesaikan/dilanjutkan; pelanggan melihat status melalui tracking/history. |
| **Alternative / Exception Flow** | 2a. `qr_image_url` kosong: fallback menampilkan `order.qr_string` bila ada, atau “QR belum tersedia.”<br>3a. Upload/gagal update: tampilkan pesan error; status tidak berubah.<br>4a. Kasir belum memverifikasi: pesanan tetap PENDING; cron/payment-status bisa menandai EXPIRED bila lewat waktu.<br>5a. Tanpa `payment_proof_url`: `canConfirmQrisPayment=false`, verifikasi tidak tersedia.<br>5b. Order sudah lunas/selesai/ditolak: tombol verifikasi tidak tersedia.<br>**Kendala kode:** (i) `createOnlineOrder` di `payments.ts:213-217` melempar error bila metode QRIS tidak punya `payload.payment`, sehingga respons `qr_image_url`-only tidak sampai ke navigasi manual; (ii) skema baseline tidak memberi anon policy UPDATE `orders`, sehingga upload langsung dari web bisa gagal RLS; (iii) tidak ada Edge Function/validator bukti. Alur ini perlu perbaikan backend/client/RLS sebelum dianggap end-to-end. |
| **Postcondition** | Jika berjalan: `payment_proof_url` tersimpan dan kasir membuat `payment_status=PAID`/`paid_at`; jika kendala: order tetap PENDING/EXPIRED dan tidak ada lunas otomatis. |
| **Dasar Kode** | `web_qr/src/pages/PaymentPage.tsx:79-134`, `:420-505`; `web_qr/src/lib/payments.ts:213-217`; `web_qr/src/pages/CheckoutPage.tsx:398-420`; `supabase/functions/create-online-order/index.ts:432-452`; `mobile_app/lib/features/admin/data/online_order_repository.dart:184-213`; `mobile_app/lib/features/admin/orders_page.dart:1838-1886`; `database/database_schema.sql:773-797`, `:864-897`. |

#### UC-W06 — Lacak Pesanan

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W06 — Lacak Pesanan |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan membuka `/track/:trackingToken` dan melihat status, rincian, ongkir/payment, alamat, dan informasi driver/ojek. |
| **Precondition** | `trackingToken` valid (32–128 karakter alfanumerik/`-`/`_`); order ada; Supabase/Edge Function tersedia. Token bukan kode tiket saja. |
| **Main Flow** | 1. Pelanggan membuka `/track/:trackingToken` (atau dari halaman bayar/riwayat bila token tersedia). `TrackingPage.tsx:115` memanggil `fetchOrderTracking` (`payments.ts:253-269`).<br>2. Edge `order-tracking` memvalidasi token, mengambil order, item, lokasi, ojek, dan men-mask PII terbaik (`order-tracking/index.ts:88-217`).<br>3. Halaman menampilkan ringkasan order, alamat ter-mask, item, biaya, metode/status pembayaran, dan timeline `MENUNGGU_KONFIRMASI → DIPROSES → DIANTAR → SELESAI`, plus jalur DITOLAK (`TrackingPage.tsx:15`, `:452-511`).<br>4. Pada `DIANTAR`, menampilkan nama/polisi ojek (`TrackingPage.tsx:97-106`, `:516-532`).<br>5. Sistem memakai Realtime dan polling 8 detik sebagai fallback (`TrackingPage.tsx:169-214`).<br>6. Bila pembayaran QRIS masih PENDING, halaman menawarkan tombol ke halaman bayar (`TrackingPage.tsx:325-340`). |
| **Alternative / Exception Flow** | 1a. Hanya `ticket_code` tanpa token: Edge menolak 400.<br>1b. Format token salah: 400; order tidak ditemukan: 404.<br>2a. Supabase/Edge tidak tersedia: error state dan ajakan muat ulang.<br>3a. Status DITOLAK: tampilkan alasan penolakan dan waktu.<br>4a. Tidak ada ojek: bagian driver tidak diisi/tidak tampil.<br>5a. Realtime offline: polling 8 detik tetap berjalan; keduanya gagal: data terakhir tetap ditampilkan. |
| **Postcondition** | Pelanggan melihat status/rincian terkini dan dapat melanjutkan ke pembayaran bila relevan; tidak ada perubahan status oleh pelanggan. |
| **Dasar Kode** | `web_qr/src/pages/TrackingPage.tsx:97-214`, `:325-340`, `:452-532`; `web_qr/src/lib/payments.ts:253-269`; `supabase/functions/order-tracking/index.ts:88-217`. |

#### UC-W07 — Lihat Riwayat Pesanan

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-W07 — Lihat Riwayat Pesanan |
| **Aktor** | Pelanggan / Pembeli (web) |
| **Deskripsi Singkat** | Pelanggan mencari riwayat dengan nomor WhatsApp + kode tiket, melihat daftar pesanan aktif/selesai, dan membuka detail/tracking. |
| **Precondition** | Pelanggan memiliki nomor WhatsApp dan kode tiket; pair cocok di database; Supabase/Edge Function tersedia. |
| **Main Flow** | 1. Pelanggan membuka `/riwayat` dan memasukkan WhatsApp + kode tiket (`HistoryPage.tsx:342-387`).<br>2. Klien memanggil `order-history` (`payments.ts:271-288`); Edge memvalidasi 9–15 digit dan 6–20 kode tiket, membuat varian nomor, dan memverifikasi pasangan (`order-history/index.ts:142-195`).<br>3. Bila cocok, Edge mengembalikan hingga 10 pesanan untuk nomor tersebut, dengan PII ter-mask, `tracking_token`, status, total, lokasi, ojek, dan item ringkas (`order-history/index.ts:195-255`).<br>4. Halaman menampilkan tab aktif/selesai, Realtime dan polling 8 detik (`HistoryPage.tsx:190-255`).<br>5. Pelanggan membuka detail/tracking atau menerima bantuan WhatsApp/struk (`HistoryPage.tsx:469-492`, `:650-673`). |
| **Alternative / Exception Flow** | 1a. Input tidak valid: 400.<br>1b. Pair tidak cocok: 404.<br>2a. Tidak ada hasil: state kosong.<br>3a. Valid pair dapat menampilkan pesanan lain untuk nomor yang sama (maks 10) plus token, karena kueri berdasarkan WhatsApp, bukan hanya satu tiket.<br>4a. Realtime/polling jeda: data terakhir/refresh manual.<br>5a. “Pesan Lagi” hanya menampilkan toast dan navigasi home; tidak memulihkan keranjang (placeholder). |
| **Postcondition** | Pelanggan melihat daftar riwayat dan detail yang dapat dilacak; tidak ada mutasi order. |
| **Dasar Kode** | `web_qr/src/pages/HistoryPage.tsx:190-255`, `:342-387`, `:469-492`, `:650-673`; `web_qr/src/lib/payments.ts:271-288`; `supabase/functions/order-history/index.ts:142-255`. |

### 3.2 Aplikasi Mobile Admin/Kasir

#### UC-M01 — Masuk ke Portal dan Kelola Profil

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M01 — Masuk ke Portal dan Kelola Profil |
| **Aktor** | Kasir/Admin, Owner, Demo Mode |
| **Deskripsi Singkat** | Pengguna masuk dengan email/kata sandi Supabase (atau memilih halaman demo), melihat profil/peran, dan keluar. |
| **Precondition** | Supabase terkonfigurasi untuk login nyata; akun staff/owner sudah ada di Supabase Auth. Untuk demo, Supabase tidak perlu dikonfigurasi. |
| **Main Flow** | 1. Buka `/login`; bila `AppConfig.isConfigured` true, tampilkan form email/kata sandi (`login_page.dart:14-19`, `:124-330`).<br>2. Pengguna mengisi email dan kata sandi (minimal 6 karakter di client), menekan Masuk; `AuthService.signIn` memanggil `signInWithPassword` (`auth_service.dart:41-49`).<br>3. Bila berhasil, router menuju `/` (`login_page.dart:154-168`).<br>4. Buka `/profile`: sistem menampilkan email dan `app_metadata['role']` (`profile_page.dart:10-70`).<br>5. Bila peran owner, tombol “Kembali ke portal” menuju `/owner`; jika lain, `/` (`profile_page.dart:64-69`).<br>6. Pengguna dapat logout; router/session berubah dan arah ke `/login` (`profile_page.dart:22-26`; `app_router.dart:49-58`). |
| **Alternative / Exception Flow** | 2a. Kredensial salah/kata sandi terlalu pendek: form error atau pesan `friendlyErrorMessage` (`login_page.dart:162-172`).<br>2b. Supabase belum terkonfigurasi: tampilkan pemilih Demo Admin/Owner; admin → `/`, owner → `/owner` (`login_page.dart:333-409`).<br>3a. Sesi berakhir/hilang: redirect ke `/login` (`app_router.dart:49-58`).<br>4a. Peran tidak ada/tidak dikenal: profil menampilkan “Demo”/nilai kosong; tombol kembali ke `/`.<br>5a. Tidak ada UI self-service reset password; halaman login hanya berkata “Lupa password? Hubungan Owner” (`login_page.dart:316-324`). |
| **Postcondition** | Sesi Supabase aktif; pengguna masuk ke portal admin (`/`) atau demo; profil menunjukkan email/peran; logout membatalkan sesi. |
| **Dasar Kode** | `mobile_app/lib/features/auth/login_page.dart:14-19`, `:124-409`; `profile_page.dart:10-70`; `auth_service.dart:28-63`; `app_router.dart:45-58`. |

#### UC-M02 — Transaksi POS Tunai

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M02 — Transaksi POS Tunai |
| **Aktor** | Kasir (mobile) |
| **Deskripsi Singkat** | Kasir memasukkan menu/varian/topping/note, memilih dine-in/takeaway dan meja/guest, membayar tunai, menghitung kembalian, lalu menyimpan transaksi dan menampilkan struk. |
| **Precondition** | Supabase terkonfigurasi atau mode demo; menu katalog berhasil dimuat; keranjang tidak kosong; uang diterima ≥ total untuk tunai. |
| **Main Flow** | 1. Buka `/pos`; sistem memuat menu dan kategori, dengan pencarian/filter (`pos_page.dart:62-88`, `:433-514`).<br>2. Kasir memilih menu/varian/topping/note dan menambah ke keranjang; mengubah kuantitas/menghapus (`pos_page.dart:138-180`).<br>3. Kasir memilih Dine-in/Takeaway, mengisi nomor meja/nama guest, dan nota (`pos_page.dart:862-881`, `:1303-1336`).<br>4. Kasir memilih metode Tunai, mengisi uang diterima/quick cash; sistem menghitung kembalian (`pos_page.dart:1460-1608`).<br>5. Tekan checkout; sistem memvalidasi keranjang dan uang diterima (`pos_page.dart:216-224`).<br>6. Sistem membuat `PosTransaction` dengan status `lunas`, metode `tunai`, items, subtotal/total, cash received/change, catatan, dan nama kasir (`pos_page.dart:248-288`).<br>7. Transaksi disimpan melalui `posTransactionRepository` (SharedPreferences + sinkron Supabase) dan dialog struk ditampilkan (`pos_page.dart:290-320`).<br>8. Kasir dapat mulai transaksi baru; tombol “Cetak Bill” memunculkan toast “Mencetak bill sementara ke printer thermal...” (`pos_page.dart:843-847`, `:1183-1187`, `:1208-1213`). |
| **Alternative / Exception Flow** | 2a. Keranjang kosong: toasts “Keranjang masih kosong”.<br>4a. Uang diterima kurang: toasts selisih dan checkout ditahan.<br>5a. Data menu gagal dimuat: tampilkan error dan “Coba lagi” (`pos_page.dart:453-483`).<br>7a. Simpan riwayat gagal: transaksi tetap ditampilkan, dengan toast bahwa riwayat gagal disimpan (`pos_page.dart:290-297`).<br>8a. Cetak bill: saat ini hanya toast; `ReceiptPdfService` menyediakan PDF thermal 58/80 mm, tetapi alur checkout POS tidak memanggilnya. |
| **Postcondition** | Transaksi POS tersimpan/ditandai lunas, struk ditampilkan, keranjang/field dibersihkan untuk transaksi baru. |
| **Dasar Kode** | `mobile_app/lib/features/pos/pos_page.dart:138-322`, `:433-514`, `:843-847`, `:1183-1213`, `:1460-1685`; `mobile_app/lib/features/pos/data/pos_transaction_repository.dart`; `mobile_app/lib/features/pos/models/pos_transaction.dart`. |

#### UC-M03 — Transaksi POS QRIS Simulasi

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M03 — Transaksi POS QRIS Simulasi |
| **Aktor** | Kasir (mobile) |
| **Deskripsi Singkat** | Kasir memilih QRIS di POS; aplikasi menampilkan dialog simulasi QRIS 4 menit dengan tombol “Simulasi Berhasil/Lunas” atau “Kedaluwarsa”, lalu menyimpan transaksi sebagai QRIS lunas. |
| **Precondition** | Keranjang tidak kosong; total terhitung; Supabase/demo tersedia. |
| **Main Flow** | 1. Kasir memilih metode QRIS dan checkout (`pos_page.dart:808-815`, `:1141-1148`).<br>2. Sistem membuka `PosQrisDialog` dengan nomor transaksi dan total (`pos_page.dart:235-246`).<br>3. Dialog menampilkan ikon QR placeholder, “QRIS • GPN”, nomor, total, status “Menunggu Bayar”, dan countdown 4 menit (`pos_dialogs.dart:390-600`).<br>4. Kasir menekan “Simulasi Berhasil / Lunas” atau “Kedaluwarsa”; bila lunas, dialog menutup dengan true dan timer dibatalkan (`pos_dialogs.dart:552-587`).<br>5. Sistem membuat `PosTransaction` payment QRIS, status lunas, `cashReceived=total`, `change=0`, menyimpan, dan menampilkan struk “QRIS Dinamis” (`pos_page.dart:248-320`, `:1610-1685`). |
| **Alternative / Exception Flow** | 3a. Countdown habis: status “Kedaluwarsa”, tombol lunas nonaktif; tutup kembali ke POS (`pos_dialogs.dart:406-436`, `:588-600`).<br>3b. Kasir menutup/membatalkan dialog: kembali ke POS tanpa transaksi.<br>4a. Simulasi tidak terhubung ke Midtrans/payment gateway; tidak ada webhook/QR nyata.<br>4b. Struk menyebut “QRIS Dinamis” meski pembayaran hanya simulasi. |
| **Postcondition** | Transaksi POS QRIS tersimpan sebagai lunas hasil simulasi; tidak ada pembayaran gateway sungguhan. |
| **Dasar Kode** | `mobile_app/lib/features/pos/pos_page.dart:235-320`, `:808-815`, `:1141-1148`, `:1610-1685`; `mobile_app/lib/features/pos/dialogs/pos_dialogs.dart:390-600`. |

#### UC-M04 — Kelola dan Proses Pesanan Pelanggan

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M04 — Kelola dan Proses Pesanan Pelanggan |
| **Aktor** | Kasir/Admin (mobile) |
| **Deskripsi Singkat** | Kasir/Admin membuka daftar pesanan web, memfilter/mencari, membuka detail, menerima/memproses, menolak, mengirim, dan menyelesaikan pesanan. |
| **Precondition** | Autentikasi + RLS membaca `orders`/`order_items`; Supabase terkonfigurasi; ada pesanan. Mode demo memakai data lokal dan tidak dapat memperbarui backend. |
| **Main Flow** | 1. Buka `/admin/orders`; halaman berlangganan Realtime `orders` dan refresh 15 detik, menampilkan metrik (menunggu, diproses, diantar, selesai hari ini) dan filter status/jenis/pembayaran/search (`orders_page.dart:70-119`, `:691-989`).<br>2. Kasir membuka kartu/detail pesanan (`orders_page.dart:1040-1303`, `:1541-1984`).<br>3. Bila status `MENUNGGU_KONFIRMASI`, kasir memilih “Terima & Proses”; konfirmasi dijamin, lalu `updateStatus(DIPROSES)` menulis `confirmed_at`/`processed_at` (`online_order_repository.dart:44-102`).<br>4. Bila `DIPROSES`, kasir memilih “Kirim/Panggil Kurir”. Bila delivery dan belum ada ojek, aplikasi memaksa pemilihan ojek; bila ditolak/dibatalkan, tidak ada status DIANTAR (`orders_page.dart:1622-1649`).<br>5. Bila pickup, status DIANTAR dapat langsung dipakai dengan label “Siap Diambil” (`online_order_model.dart:213-229`).<br>6. Bila `DIANTAR`, kasir menyelesaikan: untuk tunai, konfirmasi pembayaran; untuk QRIS, verifikasi bukti; status `SELESAI` menulis `completed_at` dan, untuk tunai belum lunas, memindahkan pembayaran ke PAID (`online_order_repository.dart:69-86`).<br>7. Kasir dapat menolak pesanan dari `MENUNGGU_KONFIRMASI`/`DIPROSES` dengan alasan wajib; status `DITOLAK` menulis `rejected_at`/`rejection_reason`, dan pembayaran lunas menjadi REFUNDED atau FAILED (`online_order_repository.dart:78-85`).<br>8. Kasir dapat membuka WhatsApp customer, mencetak “struk dapur” (saat ini toast), dan mengulang aksi penugasan (`orders_page.dart:1888-1910`). |
| **Alternative / Exception Flow** | 3a. Konfirmasi dibatalkan: tidak ada perubahan.<br>4a. Delivery tanpa ojek: snackbar “Pilih ojek terlebih dahulu...” dan status tidak disimpan; tombol tidak otomatis nonaktif di semua UI, tetapi efek fungsionalnya penugasan dihalangi.<br>4b. Status berubah sebelum simpan: 0-row update → StateError “status pesanan sudah berubah...”; muat ulang (`online_order_repository.dart:141-151`).<br>6a. Pembayaran sudah PAID/selesai/ditolak: tombol konfirmasi/verifikasi tidak tersedia (`online_order_model.dart:199-211`).<br>7a. Alasan penolakan kosong: `transitionTo` menolak (`online_order_model.dart:241-250`).<br>8a. Cetak struk dapur: toast “Struk dapur ... siap dicetak”; bukan pencetak nyata (`orders_page.dart:1904-1910`). |
| **Postcondition** | Status pesanan dan timestamp diperbarui; ojek/`delivered_at` diisi saat penugasan; pembayaran tunai/QRIS dapat menjadi PAID atau REFUNDED/FAILED bila ditolak. |
| **Dasar Kode** | `mobile_app/lib/features/admin/orders_page.dart:70-119`, `:691-1303`, `:1541-1984`, `:1912-1984`; `mobile_app/lib/features/admin/data/online_order_repository.dart:44-213`; `mobile_app/lib/features/admin/models/online_order_model.dart:199-250`. |

#### UC-M05 — Konfirmasi Pembayaran Tunai/QRIS Manual

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M05 — Konfirmasi Pembayaran Tunai/QRIS Manual |
| **Aktor** | Kasir/Admin (mobile) |
| **Deskripsi Singkat** | Kasir memverifikasi dan mengonfirmasi pembayaran tunai atau bukti QRIS manual, sehingga status pembayaran menjadi PAID tanpa langsung mengubah status fulfillment. |
| **Precondition** | Order ada dan masih PENDING; untuk tunai metode CASH; untuk QRIS metode QRIS dan `payment_proof_url` tidak kosong; order belum SELESAI/DITOLAK. |
| **Main Flow** | 1. Buka detail pesanan dan amati bagian pembayaran (`orders_page.dart:1969`, bagian payment section).<br>2. Kasir memilih “Konfirmasi Pembayaran Tunai” atau “Verifikasi Bukti Pembayaran QRIS”; dialog konfirmasi menampilkan nominal dan status pesanan (`orders_page.dart:1788-1886`).<br>3. Kasir mengonfirmasi; `confirmCashPayment`/`confirmQrisPayment` memvalidasi kondisi dan mengupdate `payment_status=PAID`, `paid_at`, `updated_at` dengan syarat metode/PENDING (`online_order_repository.dart:154-213`).<br>4. UI memperbarui objek pesanan; status fulfillment tidak berubah.<br>5. Kasir dapat melanjutkan mengirim/menyelesaikan pesanan. |
| **Alternative / Exception Flow** | 2a. QRIS tanpa bukti: `canConfirmQrisPayment=false`, aksi tidak tersedia (`online_order_model.dart:205-211`).<br>3a. Order sudah PAID/SELESAI/DITOLAK: aksi tidak tersedia/0-row update → error (“Pembayaran tidak berubah...”).<br>3b. RLS/role tidak mengizinkan update: 0-row/permission error; muat ulang.<br>4a. Bukti tidak diverifikasi otomatis; keputusan tetap kasir. Tidak ada endpoint webhook untuk bukti manual. |
| **Postcondition** | `payment_status=PAID` dan `paid_at` terisi; status fulfillment tetap seperti sebelumnya; dapat dilanjutkan. |
| **Dasar Kode** | `mobile_app/lib/features/admin/orders_page.dart:1788-1886`; `mobile_app/lib/features/admin/data/online_order_repository.dart:154-213`; `mobile_app/lib/features/admin/models/online_order_model.dart:199-211`. |

#### UC-M06 — Tugaskan Ojek dan Kirim Tautan WhatsApp

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M06 — Tugaskan Ojek dan Kirim Tautan WhatsApp |
| **Aktor** | Kasir/Admin (mobile) dan driver/ojek (melalui WhatsApp) |
| **Deskripsi Singkat** | Kasir memilih ojek tersedia, menugaskan dan mengubah pesanan ke DIANTAR, lalu membuka WhatsApp driver dengan pesan rincian dan tautan Maps. |
| **Precondition** | Order `DIPROSES`; untuk delivery, alamat/koordinat dan nomor WhatsApp driver tersedia; ada ojek online dan tidak busy atau input manual. |
| **Main Flow** | 1. Buka detail pesanan `DIPROSES` dan pilih “Kirim Pesanan/Panggil Kurir” (`orders_page.dart:1912-1928`).<br>2. Sistem memuat ojek (`fetchAvailableDrivers`) dan menampilkan daftar “Siap Antar”/“Tidak Tersedia” (`orders_page.dart:1699-1727`, `:2276-2370`).<br>3. Kasir memilih ojek; `assignDriverAndDispatch` mengupdate `ojek_id`, `order_status=DIANTAR`, `delivered_at`, `updated_at` dengan syarat status `DIPROSES` (`online_order_repository.dart:121-152`).<br>4. UI membuka WhatsApp driver via `wa.me` dengan pesan berisi nomor pesanan, customer, alamat, item/varian/topping, label pembayaran, nominal, dan Maps link/address fallback (`whatsapp_dispatch_helper.dart:50-101`; `orders_page.dart:1729-1775`).<br>5. Bila WhatsApp terbuka, driver menerima pesan; bila gagal, snackbar menampilkan bahwa pesanan tetap DIANTAR (`orders_page.dart:1762-1774`).<br>6. Kasir dapat mengulang/ kirim ulang tautan WhatsApp untuk order yang sama. |
| **Alternative / Exception Flow** | 2a. Tidak ada ojek: pesan “Belum ada ojek terdaftar...” atau daftar kosong; penugasan tidak dijalankan.<br>2b. Semua ojek tidak tersedia: tetap bisa dipilih? Kode menampilkan kategori “Tidak Tersedia”, tetapi tombol konfirmasi dibatasi sampai ada ojek terpilih; pastikan versi UI.<br>3a. Status bukan DIPROSES/berubah: 0-row update → “Penugasan ojek gagal...”; muat ulang.<br>4a. Nomor WhatsApp driver kosong: snackbar “Nomor WhatsApp ... tidak tersedia”; tidak ada pengiriman.<br>4b. WhatsApp tidak dapat dibuka: snackbar; order tetap DIANTAR.<br>**Kendala:** `assignDriverAndDispatch` tidak mengubah `ojek_drivers.is_busy`; ketersediaan tetap berdasarkan flag yang ada. Jadi kode tidak otomatis menandai driver sibuk setelah assignment. |
| **Postcondition** | Order `DIANTAR`, `ojek_id` dan `delivered_at` terisi; tautan WhatsApp dibuka (bila aplikasi tersedia); status fulfillment tidak berubah setelah itu sampai selesai. |
| **Dasar Kode** | `mobile_app/lib/features/admin/orders_page.dart:1699-1775`, `:1912-1928`, `:2276-2370`; `mobile_app/lib/features/admin/data/online_order_repository.dart:104-152`; `mobile_app/lib/utils/whatsapp_dispatch_helper.dart:50-101`; `mobile_app/lib/data/models/ojek_driver_model.dart:23-33`. |

#### UC-M07 — Kelola Katalog, Lokasi, Tarif Ongkir, dan Ojek

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M07 — Kelola Katalog, Lokasi, Tarif Ongkir, dan Ojek |
| **Aktor** | Admin/Owner (mobile) |
| **Deskripsi Singkat** | Pengelola mengubah menu/kategori/topping, lokasi/jam operasional, tarif ongkir, nomor WhatsApp gerai, gateway/QRIS statis, ojek, dan suara notifikasi. |
| **Precondition** | Autentikasi + RLS (`admin` untuk katalog/lokasi/store settings; owner untuk settings/lokasi/ojek); Supabase terkonfigurasi. Kasir umumnya tidak punya izin menulis settings. |
| **Main Flow** | 1. Buka `/admin/locations` atau `/owner/settings`; akses tab Lokasi/Ongkir/Ojek/Suara (`owner_locations_page.dart:37-77`; admin locations page setara).<br>2. Kelola lokasi: nama, alamat, jam buka/tutup, status aktif; validasi jam (tutup > buka); simpan/hapus. Bila lokasi masih punya order, soft-delete/nonaktifkan; jika tidak, hapus (`operational_logic.dart:82-115`; `owner_locations_page.dart:931-1033`, `:1289-1334`).<br>3. Kelola tarif ongkir: base fee, fee/km, multiplier, max km; validasi non-negatif dan max km > 0; simpan ke `store_settings` (`owner_locations_page.dart:317-446`, `:557-718`).<br>4. Kelola nomor WhatsApp gerai dengan format `628...` 11–15 digit (`operational_logic.dart:93-128`).<br>5. Kelola ojek: nama, WhatsApp, plat, status online/busy; simpan/hapus (`admin_settings_controller.dart:367-418`; `owner_settings_controller.dart:280-320`).<br>6. Kelola gateway: toggle `payment_gateway_enabled`; unggah/hapus QRIS statis ke bucket `menu-images` dan simpan `qr_image_url` (`admin_settings_controller.dart:290-345`).<br>7. Kelola suara notifikasi dan preview/upload (`order_sound_settings_section.dart`).<br>8. Simpan; data berikutnya dipakai checkout/order dan daftar ojek. |
| **Alternative / Exception Flow** | 2a. Jam tidak valid/tutup ≤ buka: validation error; simpan ditahan.<br>3a. Tarif negatif atau max km ≤ 0: error; simpan ditahan.<br>4a. Nomor WA tidak valid: error format `628...`.<br>5a. Ojek/WA tidak valid: error; simpan ditahan.<br>6a. Upload QRIS gagal: error; `qr_image_url` tidak berubah.<br>7a. Upload suara gagal: error; pengaturan lama tetap.<br>8a. Mode demo: perubahan hanya lokal/tidak ada backend. |
| **Postcondition** | Katalog/lokasi/tarif/ojek/QRIS/suara terupdate; checkout dan penugasan ojek memakai data baru; QRIS statis/gateway berubah untuk order baru. |
| **Dasar Kode** | `mobile_app/lib/features/admin/admin_settings_controller.dart:254-449`; `mobile_app/lib/features/owner/owner_locations_page.dart:317-446`, `:557-1334`; `mobile_app/lib/core/logic/operational_logic.dart:82-158`; `mobile_app/lib/features/shared/widgets/order_sound_settings_section.dart`; `database/database_schema.sql` (store_settings/ojek_drivers/menus). |

#### UC-M08 — Lihat Riwayat Transaksi

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-M08 — Lihat Riwayat Transaksi |
| **Aktor** | Kasir/Admin (mobile) |
| **Deskripsi Singkat** | Kasir/Admin membuka riwayat transaksi POS dan/atau web, memfilter rentang tanggal/pencarian/kasir/metode/status/sumber, melihat metrik, detail, mencetak struk/PDF, dan membatalkan/memrefund transaksi POS. |
| **Precondition** | Autentikasi + RLS membaca data; data transaksi tersedia. |
| **Main Flow** | 1. Buka `/admin/transactions` (semua transaksi) atau `/admin/pos-history` (sumber POS) (`history_pages.dart:5-36`; `app_router.dart:82-89`).<br>2. Halaman `PosHistoryView` memuat transaksi dan memfilter teks, rentang tanggal (quick 7 hari/this month/custom), kasir, metode pembayaran, status, dan sumber (`pos_history_page.dart:33-131`, `:445-560`).<br>3. Sistem menampilkan metrik total transaksi, omzet lunas, rata-rata, dan dibatalkan/refund (`pos_history_page.dart:346-438`).<br>4. Kasir membuka detail; dapat mencetak thermal 58/80 mm, mengunduh PDF, membatalkan, atau memrefund transaksi POS (`pos_history_page.dart:725-788`, `:1607-1980`).<br>5. Perubahan status disimpan melalui repository; UI memperbarui/daftar ulang. |
| **Alternative / Exception Flow** | 2a. Filter tidak ada hasil: state “Belum ada transaksi pada filter ini” dan reset (`pos_history_page.dart:1508-1538`).<br>2b. Gagal memuat: error state dan retry.<br>4a. Transaksi remote gagal di-update: pesan error dan data tetap.<br>4b. Cetak/PDF gagal: error dari `ReceiptPdfService`/printing. |
| **Postcondition** | Kasir melihat/menganalisis riwayat, dapat mencetak struk/PDF, dan membatalkan/memrefund transaksi POS sesuai kode. |
| **Dasar Kode** | `mobile_app/lib/features/admin/history_pages.dart:5-36`; `mobile_app/lib/features/pos/pos_history_page.dart:33-131`, `:346-788`, `:1508-1980`; `mobile_app/lib/features/pos/data/pos_transaction_repository.dart`; `mobile_app/lib/features/pos/services/receipt_pdf_service.dart`. |

### 3.3 Portal Owner

#### UC-O01 — Pantau Dashboard, Analitik, dan Laporan Owner

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-O01 — Pantau Dashboard, Analitik, dan Laporan Owner |
| **Aktor** | Owner (mobile) |
| **Deskripsi Singkat** | Owner melihat KPI penjualan, tren harian, breakdown metode pembayaran/jenis pesanan, best-seller, transaksi terbaru, dan laporan penjualan/transaksi/analytics. |
| **Precondition** | Autentikasi + data order; Supabase terkonfigurasi. UI owner umumnya read-only; mode demo menampilkan penghubung Supabase. |
| **Main Flow** | 1. Buka `/owner` atau subroute (`/owner/sales`, `/owner/transactions`, `/owner/payment-methods`, `/owner/order-types`, `/owner/monitoring`, `/owner/analytics`) (`owner_dashboard_page.dart:23-49`; `owner_shell.dart:21-58`).<br>2. Owner memilih rentang cepat Hari Ini/7 Hari/Bulan Ini atau custom date range (`owner_dashboard_page.dart:125-156`).<br>3. Sistem memuat `fetchSalesOrders`, `fetchTopMenuItems`, dan `fetchRecentOrders`, lalu menghitung summary/KPI/trend/best-seller/transaksi terbaru (`owner_dashboard_page.dart:80-123`).<br>4. Owner melihat kartu KPI (gross/net, jumlah transaksi, total ongkir), grafik tren, breakdown metode/jenis, top menu, dan tabel transaksi (`owner_dashboard_page.dart:206-1526`).<br>5. Owner membuka laporan penjualan/transaksi/analytics sesuai tab (`sales_report_page.dart`, `transaction_report_page.dart`, `owner_analytics_page.dart`).<br>6. UI menampilkan notice “Mode Owner (Read-Only)” dan menonaktifkan edit/pembatalan pada portal owner (`owner_dashboard_page.dart:1493-1521`). |
| **Alternative / Exception Flow** | 2a. Rentang custom gagal/dibatalkan: kembali ke rentang terakhir.<br>3a. Gagal muat: tampilkan error dan “Coba lagi” (`owner_dashboard_page.dart:183-203`).<br>3b. Supabase belum terkonfigurasi: tampilkan penghubung dan data kosong (`:168-182`).<br>6a. Owner tidak memiliki aksi edit/pembatalan di dashboard; fitur tersebut bukan bagian use case ini. |
| **Postcondition** | Owner melihat ringkasan dan laporan sesuai rentang; data tidak diubah dari dashboard. |
| **Dasar Kode** | `mobile_app/lib/features/owner/owner_dashboard_page.dart:23-49`, `:80-203`, `:1493-1521`; `mobile_app/lib/features/owner/owner_shell.dart:21-58`; `mobile_app/lib/features/owner/sales_report_page.dart`; `transaction_report_page.dart`; `owner_analytics_page.dart`. |

#### UC-O02 — Kelola Tempat, Tarif Ongkir, dan Ojek (Owner)

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-O02 — Kelola Tempat, Tarif Ongkir, dan Ojek (Owner) |
| **Aktor** | Owner (mobile) |
| **Deskripsi Singkat** | Owner mengelola lokasi/operasional, tarif ongkir per km, nomor WhatsApp gerai, ojek, dan suara notifikasi melalui `/owner/settings`. |
| **Precondition** | Autentikasi peran owner + RLS `owner` untuk settings/lokasi/ojek; Supabase terkonfigurasi. |
| **Main Flow** | 1. Buka `/owner/settings` atau `/owner/settings/locations` (`app_router.dart:119-130`).<br>2. `OwnerLocationsPage` menampilkan tab Lokasi, Ongkir, Ojek, Suara (`owner_locations_page.dart:37-77`).<br>3. Owner mengelola lokasi/nama/alamat/jam/status dan soft-delete bila ada order (`owner_locations_page.dart:931-1334`).<br>4. Owner mengubah base fee/fee/km/multiplier/max km, memvalidasi, dan menyimpan ke `store_settings` (`owner_locations_page.dart:317-446`, `:557-718`).<br>5. Owner mengelola ojek (nama/WA/plat/online/busy) dan suara notifikasi (`owner_locations_page.dart`; `owner_settings_controller.dart:280-320`).<br>6. Simpan; checkout/order dan daftar ojek memakai data baru. |
| **Alternative / Exception Flow** | 3a. Jam invalid/tutup ≤ buka: validation error.<br>4a. Tarif negatif/max km ≤ 0: error.<br>5a. Data ojek/WA invalid: error.<br>6a. Mode demo/Supabase tidak terkonfigurasi: perubahan lokal/tidak ada backend. |
| **Postcondition** | Setting tempat/ongkir/ojek/suara owner terupdate; operasi berikutnya memakai data baru. |
| **Dasar Kode** | `mobile_app/lib/features/owner/owner_locations_page.dart:37-77`, `:317-446`, `:557-1334`; `mobile_app/lib/features/owner/owner_settings_controller.dart:240-320`; `mobile_app/lib/core/logic/operational_logic.dart:82-158`; `mobile_app/lib/core/router/app_router.dart:119-130`. |

### 3.4 Backend dan Integrasi

#### UC-S01 — Buat Pesanan Online dan Hitung Ongkir di Server

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-S01 — Buat Pesanan Online dan Hitung Ongkir di Server |
| **Aktor** | Sistem `create-online-order` (dipicu pelanggan web) |
| **Deskripsi Singkat** | Edge Function memvalidasi input, menghitung ulang harga/ongkir dengan Haversine, membuat pesanan/items via RPC, dan menyiapkan QRIS Midtrans atau QR statis. |
| **Precondition** | Edge Function aktif; `store_settings` id=1; gerai/menu/topping valid; kode tiket unik; untuk delivery koordinat valid. |
| **Main Flow** | 1. Terima POST JSON; validasi metode, lokasi, tipe order, customer name/WhatsApp, alamat/koordinat, item 1–50, qty 1–99, varian reguler/jumbo, topping ≤20 unik, note ≤140 (`create-online-order/index.ts:35-215`).<br>2. Muat menu/topping; tolak menu terhapus/tidak tersedia (409), topping tidak valid/habis (`:186-290`).<br>3. Hitung harga server-side (harga menu + varian + topping) dan subtotal; jangan percaya harga klien (`:272-290`).<br>4. Muat `store_settings`; untuk delivery, ambil koordinat gerai non-deleted terbaru, hitung Haversine × multiplier, cek max km, dan hitung ongkir per km; pickup ongkir 0 (`:292-371`).<br>5. Hitung total; buat `gatewayOrderId` bila QRIS+gateway aktif; insert order+items atomically via RPC `create_online_order` (`:373-428`).<br>6. Bila QRIS+gateway aktif, buat charge Midtrans QRIS (acquirer gopay, expiry, item + shipping), update gateway/QR/expiry/payload; bila gagal, set order `FAILED`/`charging_failed` dan kembalikan 502 (`:455-516`).<br>7. Bila QRIS gateway nonaktif, kirim respons non-live dengan `payment:null` dan `qr_image_url`; CASH sama (`:432-452`).<br>8. Kembalikan order/payment/`qr_image_url` (`:518-541`). |
| **Alternative / Exception Flow** | 1a. Validasi gagal: 400 dengan field/detail.<br>2a. Menu/topping tidak tersedia: 409.<br>3a. Harga server berbeda dari klien: server yang dipakai; tidak ada diskon/coupon.<br>4a. Koordinat/gerai tidak ada: 400/409; jarak > max: 409.<br>5a. Kode tiket bentrok 23505: 409 code 23505; klien mencoba kode baru.<br>6a. Midtrans gagal: order FAILED, 502; tidak ada retry/refund otomatis.<br>7a. QRIS gateway nonaktif: respons `qr_image_url` tanpa payment (namun `payments.ts` client saat ini menolak; lihat bagian 4).<br>**Legacy:** `shipping_rate_id`/zone rates tidak dipakai; `delivery_pricing_mode='per_zone'` di skema tidak diimplementasikan; hanya per_km Haversine. |
| **Postcondition** | Order+items tersimpan atomik; payment PENDING (CASH) atau gateway/QR/expiry tersedia (QRIS live); respons memuat `qr_image_url` untuk kasus non-live. |
| **Dasar Kode** | `supabase/functions/create-online-order/index.ts:35-541`; `database/database_schema.sql:97-144`, `:213-225`, `:477-583`; `supabase/migrations/20261225000002_initial_schema.sql` (setara). |

#### UC-S02 — Terima Webhook Midtrans dan Perbarui Status Pembayaran

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-S02 — Terima Webhook Midtrans dan Perbarui Status Pembayaran |
| **Aktor** | Sistem Midtrans (webhook) dan backend `qris-webhook` |
| **Deskripsi Singkat** | Midtrans mengirim notifikasi pembayaran; backend memverifikasi signature/amount dan memperbarui status pembayaran/gateway. |
| **Precondition** | `MIDTRANS_SERVER_KEY` terkonfigurasi; order punya `gateway_order_id`; notifikasi mengandung order_id/status_code/gross_amount/signature_key. |
| **Main Flow** | 1. Terima POST; validasi field wajib dan SHA-512 `order_id+status_code+gross_amount+server key` secara timing-safe (`qris-webhook/index.ts:33-78`; `_shared/midtrans.ts:240-260`).<br>2. Cari order by `gateway_order_id` (404 jika tak ada); bandingkan `gross_amount` dengan `total_amount` toleransi 0.01 (400 bila salah) (`:44-78`).<br>3. Petakan `transaction_status`: settlement/capture (kecuali fraud) → PAID; pending → PENDING; expire → EXPIRED; cancel/deny/failure → FAILED; refund/partial_refund → REFUNDED; default → PENDING (`_shared/midtrans.ts:262-287`).<br>4. Update payment/gateway status/transaction/payload; jangan turunkan PAID kecuali REFUNDED; set `paid_at` hanya bila PAID dan belum terisi (`qris-webhook/index.ts:53-110`).<br>5. Kembalikan 200 `{ok,payment_status}`; 401/400/404/500 sesuai kasus. |
| **Alternative / Exception Flow** | 1a. Signature salah: 401.<br>2a. Field kurang: 400; amount tidak cocok: 400; order tidak ditemukan: 404; error server: 500 (Midtrans retry).<br>3a. Notifikasi duplikat/tertua: tidak merusak PAID kecuali refund.<br>4a. Tidak ada audit log dan tidak mengubah `order_status`; fulfillment tetap menunggu staff.<br>4b. Tidak ada refund/reconciliation/settlement. |
| **Postcondition** | `payment_status`/gateway fields diperbarui sesuai notifikasi; order fulfillment tidak otomatis berubah. |
| **Dasar Kode** | `supabase/functions/qris-webhook/index.ts:33-110`; `supabase/functions/_shared/midtrans.ts:240-287`; `supabase/functions/payment-status/index.ts:97-155`. |

#### UC-S03 — Cek Status Pembayaran dan Keluaran Kedaluwarsa

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-S03 — Cek Status Pembayaran dan Keluaran Kedaluwarsa |
| **Aktor** | Sistem `payment-status`/pg_cron (dipicu halaman bayar/timer) |
| **Deskripsi Singkat** | Mengembalikan status pembayaran dan memindahkan QRIS PENDING yang kedaluwarsa menjadi EXPIRED bila masih PENDING. |
| **Precondition** | Kode tiket valid 6–20; order QRIS; `payment_expires_at`/gateway status tersedia. |
| **Main Flow** | 1. Halaman bayar memanggil `payment-status` atau timer/polling memanggilnya (`payments.ts:222-238`; `PaymentPage.tsx:184-231`).<br>2. Edge memvalidasi tiket; bila QRIS PENDING dan `payment_expires_at` lewat, dan gateway status null/pending/creating, update `payment_status=EXPIRED`, `gateway_status=expire` (`payment-status/index.ts:97-129`; `database/database_schema.sql` fungsi expiry).<br>3. Kembalikan tiket, tipe order, metode/status pembayaran, gateway status/transaction, QR string/URL, proof URL, expiry, paid_at, nominal, created_at, dan flag mock (`payment-status/index.ts:131-155`).<br>4. pg_cron menjalankan expiry setiap menit (`database/database_schema.sql:999-1030`); bila pg_cron/tabel tidak tersedia, job di-skip. |
| **Alternative / Exception Flow** | 1a. Kode tiket salah/kosong: 400; order tidak ditemukan: 404.<br>2a. Webhook PAID bersamaan expiry: update kondisional hanya bila masih PENDING; PAID harus menang; race masih mungkin.<br>3a. QRIS kedaluwarsa tetap dikembalikan di respons meski status EXPIRED.<br>3b. Tidak ada audit log; proof tidak diverifikasi; CORS/429/500 sesuai umum. |
| **Postcondition** | Status QRIS menjadi EXPIRED bila belum dibayar dan lewat expiry; jika sudah PAID, status tetap PAID. |
| **Dasar Kode** | `supabase/functions/payment-status/index.ts:97-155`; `supabase/functions/_shared/midtrans.ts`; `database/database_schema.sql` (fungsi expiry/pg_cron). |

#### UC-S04 — Lacak dan Lihat Riwayat Pesanan via Edge Function

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-S04 — Lacak dan Lihat Riwayat Pesanan via Edge Function |
| **Aktor** | Sistem `order-tracking`/`order-history` (dipicu pelanggan web) |
| **Deskripsi Singkat** | Mengembalikan data pelacakan token dan riwayat pasangan WhatsApp+tiket dengan PII ter-mask. |
| **Precondition** | Token tracking valid (32–128) atau pasangan WhatsApp+tiket cocok; order/items tersedia. |
| **Main Flow** | 1. `order-tracking`: GET/POST token; tolak jika hanya ticket; validasi regex; ambil order/item/location/ojek; mask nama/alamat; kembalikan rincian, payment/gateway, proof URL, timestamp, rejection, lokasi, ojek (`order-tracking/index.ts:88-217`).<br>2. `order-history`: GET/POST WhatsApp+tiket; validasi 9–15 digit/6–20; buat varian nomor; verifikasi pair; ambil maksimal 10 order untuk WhatsApp; kembalikan PII ter-mask, tracking_token, status, total, lokasi, ojek, dan item ringkas (menu/qty/subtotal) (`order-history/index.ts:142-255`).<br>3. Klien memakai data untuk tracking/riwayat (`TrackingPage.tsx:115-214`; `HistoryPage.tsx:190-387`). |
| **Alternative / Exception Flow** | 1a. Ticket-only: 400; format token salah: 400; tidak ditemukan: 404.<br>2a. Input salah: 400; pair tidak cocok: 404.<br>3a. Valid pair menampilkan order lain untuk nomor yang sama (maks 10) plus token.<br>3b. PII masking best-effort; history tidak memuat proof URL/notes/topping yang lengkap.<br>3c. 429/403/500 sesuai umum. |
| **Postcondition** | Data pelacakan/riwayat dikembalikan tanpa mengubah data. |
| **Dasar Kode** | `supabase/functions/order-tracking/index.ts:88-217`; `supabase/functions/order-history/index.ts:142-255`; `web_qr/src/pages/TrackingPage.tsx:115-214`; `web_qr/src/pages/HistoryPage.tsx:190-387`. |

#### UC-S05 — Terima Notifikasi Release GitHub dan Kelola Versi Aplikasi

| Field | Keterangan |
| :--- | :--- |
| **ID & Nama Use Case** | UC-S05 — Terima Notifikasi Release GitHub dan Kelola Versi Aplikasi |
| **Aktor** | GitHub (webhook) dan backend `github-release-hook`; aplikasi mobile |
| **Deskripsi Singkat** | Webhook release GitHub memvalidasi tanda tangan, mengekstrak versi/APK/force update, dan mengupsert `app_versions`; mobile app membaca versi aktif dan menampilkan dialog update. |
| **Precondition** | `GITHUB_WEBHOOK_SECRET` dan `x-hub-signature-256` valid; event `release`/`published`; tag dan asset APK HTTPS ada; versi valid. |
| **Main Flow** | 1. Verifikasi HMAC-SHA256 body mentah (`github-release-hook/index.ts:59-81`, `:109-133`).<br>2. Tolak/abaikan event non-release/non-published/draft/prerelease dengan 202 (`:135-153`).<br>3. Ekstrak tag, URL APK `.mpk`/`.apk` HTTPS, `version_code` dari komentar `<!-- version_code: N -->` atau fallback semver, `version_name`, `force_update` dari komentar, dan bersihkan HTML dari release notes (`:155-206`).<br>4. Upsert `app_versions` platform `android`, `is_active=true`, `is_force_update` pada `(platform, version_code)` (`:180-192`).<br>5. Mobile app membaca versi aktif tertinggi untuk platform dan membandingkan dengan build lokal (`app_update_service.dart:99-145`); tampilkan dialog/force update bila lebih baru (`app_update_gate.dart`). |
| **Alternative / Exception Flow** | 1a. Signature salah: 401; secret belum diset: 500.<br>2a. Non-release/published/draft/prerelease: 202 ignored.<br>3a. Tag/APK/versi tidak valid: 422; parse lain: 400.<br>4a. Upsert gagal: 500.<br>4b. Hook Android-only; baris lama tetap aktif, client memilih versi aktif tertinggi.<br>5a. Pemeriksaan update best-effort; gagal jaringan/desktop/web diabaikan. |
| **Postcondition** | `app_versions` memuat rilis; mobile app menampilkan/memaksa pembaruan bila relevan. |
| **Dasar Kode** | `supabase/functions/github-release-hook/index.ts:59-206`; `mobile_app/lib/core/update/app_update_service.dart:99-145`; `mobile_app/lib/core/update/app_update_gate.dart`. |

---

## 4. Catatan Ketepatan dan Kendala Kode

Bagian ini penting agar laporan tidak mengklaim fitur yang belum berjalan. Semua poin di bawah berasal dari kode yang diaudit.

| No | Temuan | Dampak terhadap use case | Bukti |
| :--- | :--- | :--- | :--- |
| 1 | **POS QRIS adalah simulasi, bukan Midtrans.** Dialog menampilkan placeholder QR dan tombol “Simulasi Berhasil / Lunas”; tidak ada panggilan Midtrans/QR nyata. | UC-M03 menghasilkan transaksi lunas hasil simulasi; UC-W04 tetap memakai Midtrans untuk web. | `pos_dialogs.dart:390-600`; `pos_page.dart:235-320`, `:1610-1685` |
| 2 | **Jalur QRIS statis web belum end-to-end.** `createOnlineOrder` menolak respons QRIS tanpa `payload.payment`, sedangkan `create-online-order` mengembalikan `qr_image_url` tanpa `payment` bila gateway nonaktif. Selain itu, anon tidak punya policy UPDATE `orders`, dan tidak ada Edge Function/validator bukti. | UC-W05 tidak dapat menyelesaikan alur statis + unggah bukti pada skema baseline tanpa perbaikan client/backend/RLS. | `web_qr/src/lib/payments.ts:213-217`; `supabase/functions/create-online-order/index.ts:432-452`; `database/database_schema.sql:773-797`; `web_qr/src/pages/PaymentPage.tsx:106-134` |
| 3 | **OSRM hanya klien; server memakai Haversine.** Checkout web menampilkan ongkir OSRM bila tersedia, tetapi Edge Function menghitung ongkir dengan Haversine × multiplier. | Total yang ditampilkan bisa berbeda dari total yang di-charge/disimpan. OSRM bukan sumber harga final. | `web_qr/src/lib/distance.ts:77-201`; `CheckoutPage.tsx:186-250`; `create-online-order/index.ts:292-371` |
| 4 | **Login owner tidak otomatis ke `/owner`.** `LoginPage` selalu `context.go('/')` setelah sukses; profil memandu ke `/owner` bila peran owner. Demo mode memakai tombol owner langsung. | Alur “Owner masuk langsung ke portal owner” perlu dijalankan lewat profil/tautan manual, bukan otomatis. | `login_page.dart:154-168`; `profile_page.dart:64-69`; `login_page.dart:333-409` |
| 5 | **Router belum mem-enforce peran.** `app_router.dart` hanya memeriksa sesi; `/owner` dapat ditapiku langsung. RLS masih menjadi penentu utama, dan sebagian policy orders/order_items mengizinkan admin/kasir/owner membaca. | UI owner tidak sepenuhnya terisolasi dari staff lain pada level router; jangan mengklaim peran owner mutlak hanya dari rute. | `app_router.dart:49-58`, `:95-130`; `database/database_schema.sql:773-814` |
| 6 | **Penugasan driver tidak mengubah `ojek_drivers.is_busy`.** `assignDriverAndDispatch` hanya mengupdate `orders.ojek_id/status/delivered_at`. | Driver yang sama dapat muncul tersedia untuk order lain sampai flag/busy diubah manual; ketersediaan tidak otomatis terkunci. | `online_order_repository.dart:121-152`; `ojek_driver_model.dart:23-33` |
| 7 | **Cetak bill di checkout POS hanya toast.** `ReceiptPdfService` ada, tetapi alur `pos_page.dart` checkout tidak memanggil pencetakan; riwayat POS memakai service tersebut untuk cetak/PDF. | UC-M02 “Cetak Bill” saat ini hanya notifikasi; pencetakan nyata lebih lengkap di riwayat. | `pos_page.dart:843-847`, `:1183-1213`; `pos_history_page.dart:763-781`; `receipt_pdf_service.dart` |
| 8 | **Riwayat web “Pesan Lagi” placeholder.** Hanya toast + navigasi home; tidak memulihkan keranjang. Tidak ada alur pembatalan customer di web. | UC-W07 tidak termasuk reorder/restoration; pembatalan hanya lewat admin/owner (dan tidak ada endpoint khusus di web). | `HistoryPage.tsx:469-492`, `:650-673` |
| 9 | **Legacy `shipping_rate_id`/zone rate tidak dipakai.** Skema kanonik tidak memakai `orders.shipping_rate_id`; Edge Function hanya `delivery_base_fee`, `delivery_fee_per_km`, `delivery_distance_multiplier`, `delivery_max_km`. `delivery_pricing_mode='per_zone'` tidak diimplementasikan. | Alternatif “error shipping_rate_id” bukan jalur normal; validasi form dan batas jarak adalah yang berjalan. Zone rate tidak menghasilkan ongkir zona. | `create-online-order/index.ts:292-371`; `database/database_schema.sql:176-189`, `:213-225` |
| 10 | **Rate limit bisa fail-open** bila RPC `check_rate_limit` error; IP diambil dari header proxy yang dapat di-spoof bila tidak di-overwrite. | Perlindungan 429 bukan jaminan mutlak; use case tetap berjalan, tapi ketahanan/keamanan rate limit terbatas. | `supabase/functions/_shared/rateLimit.ts:17-73` |
| 11 | **PII masking dan proof URL best-effort.** Masking regex/format, dan proof upload ke bucket public. | Data pelanggan dan bukti pembayaran memiliki batas privasi; jangan dianggap enkripsi/terverifikasi penuh. | `supabase/functions/_shared/pii.ts`; `database/database_schema.sql:864-897`; `web_qr/src/pages/PaymentPage.tsx:106-134` |
| 12 | **Webhook tidak mengubah status fulfillment dan tidak menulis audit log.** Midtrans hanya mengubah payment/gateway fields; kasir/owner tetap memproses order. | UC-S02 tidak otomatis mengubah status operasional; alur konfirmasi pesanan tetap di mobile. | `qris-webhook/index.ts:53-110`; `online_order_repository.dart:44-102` |

---

## 5. Ringkasan Aktor dan Jumlah Use Case

### 5.1 Ringkasan Aktor

- **Aktor manusia/modalitas:** Pelanggan/Pembeli web (A1); Kasir/Admin mobile (A2); Owner mobile (A3); Demo Mode tanpa Supabase (A4).
- **Aktor sistem:** Supabase (A9), Midtrans (A5), OSRM (A6), WhatsApp (A7), GitHub (A8).
- **Aktor yang benar-benar ada di kode:** tidak ada role “customer” terpisah di mobile; customer hanya di web. Mobile memakai peran staff/owner di Supabase Auth/RLS. Tidak ada aplikasi web admin/owner.

### 5.2 Jumlah Use Case

| Kelompok | Jumlah | Kode |
| :--- | ---: | :--- |
| Web QR Pelanggan | 7 | UC-W01 … UC-W07 |
| Mobile Admin/Kasir | 8 | UC-M01 … UC-M08 |
| Portal Owner | 2 | UC-O01 … UC-O02 |
| Backend/Sistem | 5 | UC-S01 … UC-S05 |
| **Total** | **22** | — |

### 5.3 Pemetaan Singkat ke Kode

| Use Case | File utama |
| :--- | :--- |
| UC-W01–W03 | `web_qr/src/pages/MenuPage.tsx`, `CartPage.tsx`, `CheckoutPage.tsx`; `web_qr/src/lib/location.ts`, `distance.ts`, `checkout-validation.ts`, `ticketCode.ts`, `payments.ts` |
| UC-W04–W05 | `web_qr/src/pages/PaymentPage.tsx`; `supabase/functions/create-online-order`, `payment-status`, `qris-webhook`; `supabase/functions/_shared/midtrans.ts` |
| UC-W06–W07 | `web_qr/src/pages/TrackingPage.tsx`, `HistoryPage.tsx`; `supabase/functions/order-tracking`, `order-history` |
| UC-M01–M03 | `mobile_app/lib/features/auth/login_page.dart`, `profile_page.dart`; `mobile_app/lib/features/pos/pos_page.dart`, `dialogs/pos_dialogs.dart` |
| UC-M04–M06 | `mobile_app/lib/features/admin/orders_page.dart`, `data/online_order_repository.dart`, `models/online_order_model.dart`; `mobile_app/lib/utils/whatsapp_dispatch_helper.dart` |
| UC-M07–M08 | `mobile_app/lib/features/admin/admin_settings_controller.dart`; `mobile_app/lib/features/owner/owner_locations_page.dart`, `owner_settings_controller.dart`; `mobile_app/lib/features/pos/pos_history_page.dart`, `admin/history_pages.dart` |
| UC-O01–O02 | `mobile_app/lib/features/owner/owner_dashboard_page.dart`, `owner_shell.dart`, `sales_report_page.dart`, `transaction_report_page.dart`, `owner_analytics_page.dart`, `owner_locations_page.dart` |
| UC-S01–S05 | `supabase/functions/create-online-order`, `qris-webhook`, `payment-status`, `order-tracking`, `order-history`, `github-release-hook`; `supabase/functions/_shared/*`; `database/database_schema.sql` |

---

## 6. Lampiran: Keterbatasan Dokumen dan Cara Verifikasi

- Dokumen ini dibuat pada `c458c3b` plus working tree yang belum dipush. Perlu diingat: perubahan `mobile_app`, `supabase/functions`, migration, dan `database/database_schema.sql` masih ada di working tree dan tidak ikut dipush; dokumen memuat perilaku kerja yang teramati, termasuk perubahan itu.
- Beberapa angka (mis. batas 15 menit, 4 menit, 10 requests/60 detik, maksimum 10 pesanan riwayat, batas item/teks) berasal dari konstanta/kode yang disebut pada tabel. Jika kode berubah, tabel perlu disinkronkan ulang.
- Untuk memverifikasi ulang: buka file yang disebut, jalankan `flutter analyze` di `mobile_app/` dan `npx oxlint`/`npx tsc --noEmit -p tsconfig.app.json` di `web_qr/` untuk perubahan kode (bukan untuk dokumen ini), dan jalankan `graphify update .` bila struktur kode berubah.
- Dokumen ini tidak mengubah kode aplikasi. Tugas dokumentasi ini hanya menambahkan `docs/USE_CASE_LAPORAN.md`; file lain yang tampak belum ter-commit di working tree berasal dari pekerjaan sebelumnya.
