# Bab 3 — Arsitektur Sistem & Skema Database

Dokumen ini menjelaskan arsitektur perangkat lunak, pemodelan data, dan alur
utama **Lapak Jajanan**. Isi dokumen diturunkan langsung dari implementasi
yang ada di repositori (`mobile_app/`, `web_qr/`, `database/`) agar laporan
dan kode tidak saling bertentangan.

---

## 3.1 Gambaran Umum Sistem

Lapak Jajanan adalah sistem pemesanan makanan dengan tiga kanal utama:

| Kanal | Pengguna | Teknologi | Fungsi |
| :--- | :--- | :--- | :--- |
| **Web QR Pelanggan** | Pelanggan | React 19 + TypeScript + Vite | Melihat menu, memesan, melacak pesanan, melihat riwayat |
| **Aplikasi Admin** | Admin / Kasir | Flutter + Riverpod + go_router | Mengelola menu, kategori, topping, lokasi, pesanan, dan ojek |
| **Aplikasi Owner** | Pemilik | Flutter (read-only) | Memantau KPI, laporan penjualan, transaksi, pembayaran |
| **Backend** | — | Supabase (PostgreSQL + Auth + Realtime) | Basis data, autentikasi staf, sinkronisasi status pesanan |

Pelanggan **tidak membuat akun**. Identitas pelanggan cukup berupa nama dan
nomor WhatsApp, sehingga riwayat pesanan dicari berdasarkan nomor WhatsApp
(FR-P10). Login hanya berlaku untuk staf melalui portal Admin/Owner
(FR-A01) menggunakan Supabase Auth.

### 3.1.1 Diagram Arsitektur

```mermaid
flowchart TB
    subgraph Klien
        W["Web QR Pelanggan<br/>React + Vite"]
        A["App Admin & Kasir<br/>Flutter"]
        O["App Owner<br/>Flutter"]
    end

    subgraph Supabase
        AUTH["Supabase Auth<br/>(email + password)"]
        API["PostgREST API<br/>(tabel + RPC)"]
        RT["Realtime Server<br/>(postgres_changes)"]
        DB[("PostgreSQL<br/>8 tabel + RLS")]
    end

    W -->|"baca menu, insert pesanan,<br/>subscribe status"| API
    W -->|"subscription order"| RT
    A -->|"login staf"| AUTH
    A -->|"CRUD master, update status"| API
    O -->|"login staf"| AUTH
    O -->|"baca laporan"| API

    API --- DB
    RT --- DB
    AUTH --- DB
```

Prinsip desain yang dipakai:

1. **Satu sumber kebenaran** — seluruh data operasional berada di PostgreSQL;
   data contoh di aplikasi hanya dipakai saat environment Supabase kosong
   (mode preview).
2. **Realtime sebagai penggerak UI** — status pesanan pada halaman tracking
   tidak di-*polling*, tetapi menerima perubahan melalui Supabase Realtime.
3. **Pemisahan lapisan** — UI → service/repository → Supabase client. Di
   Flutter, model data pada `lib/data/models/` menjadi kontrak antar-lapisan.

---

## 3.2 Use Case

### 3.2.1 Aktor

| Aktor | Deskripsi |
| :--- | :--- |
| **Pelanggan** | Memindai QR di gerai, memesan, membayar, melacak pesanan |
| **Kasir/Admin** | Mengonfirmasi pesanan, mengubah status, menugaskan ojek, mengelola master data |
| **Owner** | Melihat rekap penjualan dan performa operasional (read-only) |
| **Ojek Langganan** | Menerima penugasan pengantaran (di luar sistem, dihubungi via WhatsApp) |

### 3.2.2 Diagram Use Case

```mermaid
flowchart LR
    P(("Pelanggan"))
    K(("Kasir / Admin"))
    OW(("Owner"))

    subgraph Sistem["Sistem Lapak Jajanan"]
        UC1["Pindai QR lokasi"]
        UC2["Lihat katalog & topping"]
        UC3["Kelola keranjang"]
        UC4["Checkout (GPS, CASH/QRIS)"]
        UC5["Lacak status pesanan"]
        UC6["Lihat riwayat via WhatsApp"]
        UC7["Login staf"]
        UC8["Kelola menu/kategori/topping"]
        UC9["Kelola lokasi & jam buka"]
        UC10["Konfirmasi & ubah status pesanan"]
        UC11["Tugaskan ojek langganan"]
        UC12["Lihat laporan penjualan"]
        UC13["Lihat laporan transaksi & pembayaran"]
    end

    P --> UC1
    P --> UC2
    P --> UC3
    P --> UC4
    P --> UC5
    P --> UC6

    K --> UC7
    K --> UC8
    K --> UC9
    K --> UC10
    K --> UC11

    OW --> UC7
    OW --> UC12
    OW --> UC13
```

---

## 3.3 Alur Utama

### 3.3.1 Alur Pemesanan Pelanggan (Web QR)

```mermaid
sequenceDiagram
    autonumber
    actor P as Pelanggan
    participant W as Web QR
    participant S as Supabase API
    participant R as Realtime
    participant K as App Kasir

    P->>W: Pindai QR / buka ?location=<uuid>
    W->>S: select menus, categories, menu_toppings
    S-->>W: Katalog
    P->>W: Pilih menu, topping, catatan, qty
    P->>W: Isi nama, WhatsApp, titik GPS, metode bayar
    W->>S: rpc next_ticket_code() → TKT-101
    W->>S: insert orders (status MENUNGGU_KONFIRMASI)
    W->>S: insert order_items
    W-->>P: Redirect /track/TKT-101
    K->>S: update order_status = DIPROSES
    S-->>R: postgres_changes (orders)
    R-->>W: Payload status baru
    W-->>P: Timeline berubah otomatis
```

### 3.3.2 Siklus Hidup Status Pesanan

Status mengikuti alur tetap dan hanya bergerak maju:

```mermaid
stateDiagram-v2
    [*] --> MENUNGGU_KONFIRMASI: Pesanan dibuat (web/POS)
    MENUNGGU_KONFIRMASI --> DIPROSES: Kasir mengonfirmasi
    DIPROSES --> DIANTAR: Pesanan diserahkan ke ojek (DELIVERY)
    DIPROSES --> SELESAI: Diambil sendiri (PICKUP)
    DIANTAR --> SELESAI: Pesanan diterima pelanggan
    SELESAI --> [*]
```

Setiap perpindahan status mengisi kolom waktu yang sesuai sehingga halaman
tracking dapat menampilkan jam nyata, bukan estimasi:

| Status | Kolom waktu yang diisi |
| :--- | :--- |
| `MENUNGGU_KONFIRMASI` | `created_at` |
| `DIPROSES` | `confirmed_at`, `processed_at` |
| `DIANTAR` | `delivered_at` (waktu berangkat) |
| `SELESAI` | `completed_at` |

> Catatan: `orders.delivered_at` di skema dipakai sebagai waktu **mulai
> diantar**, sedangkan `completed_at` adalah waktu pesanan tiba/selesai.
> Trigger `set_updated_at()` memperbarui `updated_at` pada setiap UPDATE.

### 3.3.3 Alur Login Staf (Admin/Owner)

```mermaid
sequenceDiagram
    autonumber
    actor S as Staf
    participant App as Flutter App
    participant Auth as Supabase Auth
    participant Router as GoRouter

    App->>Auth: Supabase.initialize(url, key)
    App->>Router: authRefreshNotifier.attach()
    S->>App: Buka /login, isi email & password
    App->>Auth: signInWithPassword()
    Auth-->>App: Session + User
    App->>Router: notifyListeners()
    Router-->>S: Redirect ke dashboard
    Note over App,Auth: Logout → signOut() → redirect /login
```

Karena `GoRouter` dibuat sebelum `Supabase.initialize` selesai, seluruh akses
auth dibungkus guard `AuthService.isInitialized`. Notifier baru mulai
mendengarkan perubahan sesi setelah inisialisasi berhasil
(`app_bootstrap.dart`). Bila kredensial belum diisi, aplikasi tetap berjalan
dalam **mode preview** tanpa redirect paksa ke halaman login.

---

## 3.4 Entity Relationship Diagram (ERD)

```mermaid
erDiagram
    LOCATIONS ||--o{ ORDERS : "lokasi gerai"
    CATEGORIES ||--o{ MENUS : "mengelompokkan"
    MENUS ||--o{ MENU_TOPPINGS : "memiliki add-on"
    MENUS ||--o{ ORDER_ITEMS : "dipesan sebagai"
    SHIPPING_RATES ||--o{ ORDERS : "acuan ongkir"
    OJEK_DRIVERS ||--o{ ORDERS : "mengantar"
    ORDERS ||--|{ ORDER_ITEMS : "berisi"

    LOCATIONS {
        uuid id PK
        text name
        text address
        time open_time
        time close_time
        boolean is_open
        timestamptz created_at
    }

    CATEGORIES {
        uuid id PK
        text name
        integer sort_order
    }

    MENUS {
        uuid id PK
        uuid category_id FK
        text name
        text description
        numeric price
        text image_url
        boolean is_available
        timestamptz created_at
    }

    MENU_TOPPINGS {
        uuid id PK
        uuid menu_id FK
        text topping_name
        numeric extra_price
        boolean is_available
    }

    SHIPPING_RATES {
        uuid id PK
        text zone_name
        numeric fee
        boolean is_active
    }

    OJEK_DRIVERS {
        uuid id PK
        text name
        text whatsapp_number
        text vehicle_plate
        boolean is_online
        boolean is_busy
        timestamptz created_at
    }

    ORDERS {
        uuid id PK
        text ticket_code UK
        uuid location_id FK
        uuid ojek_id FK
        text order_source
        text order_type
        text customer_name
        text customer_whatsapp
        text delivery_address
        numeric delivery_lat
        numeric delivery_lng
        numeric shipping_fee
        text payment_method
        text payment_status
        text order_status
        numeric subtotal_amount
        numeric total_amount
        numeric cash_received
        numeric cash_change
        boolean wa_receipt_sent
        timestamptz created_at
        timestamptz confirmed_at
        timestamptz processed_at
        timestamptz delivered_at
        timestamptz completed_at
        timestamptz updated_at
    }

    ORDER_ITEMS {
        uuid id PK
        uuid order_id FK
        uuid menu_id FK
        text menu_name
        jsonb selected_toppings
        integer quantity
        numeric unit_price
        numeric subtotal
        text item_note
    }
```

### 3.4.1 Keterangan Tabel

| Tabel | Peran | Catatan penting |
| :--- | :--- | :--- |
| `locations` | Master gerai | `open_time`/`close_time` bertipe `TIME` |
| `categories` | Kategori menu | Urutan tampil dari `sort_order` |
| `menus` | Katalog | `is_available` mengontrol badge "Habis" |
| `menu_toppings` | Add-on per menu | Harga tambahan `extra_price` |
| `shipping_rates` | Zona ongkir | `is_active` menyaring pilihan checkout |
| `ojek_drivers` | Ojek langganan | `is_online` + `is_busy` menentukan ketersediaan |
| `orders` | Header pesanan | `ticket_code` UNIQUE, menyimpan snapshot biaya & timestamp |
| `order_items` | Detail item | `menu_name` disalin (snapshot) agar riwayat tetap valid meski menu berubah |

### 3.4.2 Integritas & Index

- `orders.ticket_code` **UNIQUE** — mencegah duplikasi kode tiket.
- Semua foreign key memakai `ON DELETE` yang eksplisit; `order_items.order_id`
  memakai `CASCADE`, sehingga detail terhapus bersama pesanan.
- Index disediakan untuk kolom yang sering difilter: `orders(order_status)`,
  `orders(created_at DESC)`, `orders(customer_whatsapp)`,
  `orders(location_id)`, `orders(ojek_id)`, `menus(category_id)`,
  `menu_toppings(menu_id)`, dan `order_items(order_id)`.
- Trigger `set_updated_at()` menjaga `orders.updated_at` tetap akurat.

---

## 3.5 Generator Kode Tiket

### 3.5.1 Format

Kode tiket berformat `TKT-<urutan>` dan dimulai dari `TKT-101`:

```
TKT-101, TKT-102, TKT-103, ...
```

Nomor **tidak di-reset harian** agar tidak pernah bentrok selama data pesanan
masih tersimpan. Kode yang tidak sesuai pola (mis. data lama `#KD-5082`)
diabaikan saat menghitung nomor berikutnya.

### 3.5.2 Implementasi

| Lapisan | Berkas | Fungsi |
| :--- | :--- | :--- |
| Flutter | `mobile_app/lib/core/utils/ticket_code_generator.dart` | `nextFrom()`, `generate()`, `generateWithRetry()` |
| Web | `web_qr/src/lib/ticketCode.ts` | `nextTicketCodeFrom()`, `generateTicketCode()`, `isTicketCodeConflict()` |
| Database | `database/database_schema.sql` | `next_ticket_code()` berbasis sequence atomik |

Urutan strategi yang dipakai kedua klien:

1. Panggil RPC `next_ticket_code()` (atomik, aman dari race condition).
2. Bila RPC belum dipasang, fallback membaca 500 kode terbaru dari `orders`
   lalu menghitung nomor tertinggi + 1.
3. Saat INSERT, bila PostgreSQL mengembalikan error `23505` pada
   `ticket_code`, klien mengambil kode baru dan mencoba ulang (hingga 3 kali).

Contoh penggunaan di Flutter:

```dart
final code = await TicketCodeGenerator.generate(
  Supabase.instance.client,
); // "TKT-101"
```

Contoh penggunaan di web:

```ts
const code = await generateTicketCode(supabase); // "TKT-101"
```

---

## 3.6 Lapisan Model Data (Flutter)

Model pada `mobile_app/lib/data/models/` memetakan tabel PostgreSQL menjadi
objek Dart dengan `fromMap`, `toMap`/`toWriteMap`, dan `copyWith`.

| Model | Tabel | Enum pendukung |
| :--- | :--- | :--- |
| `LocationModel` | `locations` | — |
| `MenuModel` | `menus` (+ `categories`, `menu_toppings`) | — |
| `MenuCategoryModel` | `categories` | — |
| `MenuToppingModel` | `menu_toppings` | — |
| `OjekDriverModel` | `ojek_drivers` | — |
| `OrderModel` | `orders` (+ relasi ojek & item) | `OrderStatus`, `OrderType`, `OrderSource`, `PaymentMethod`, `PaymentStatus` |
| `OrderItemModel` | `order_items` | — |

`SupabaseService` (`mobile_app/lib/data/services/supabase_service.dart`)
menjadi satu-satunya gerbang akses data dan menyediakan operasi:

- **Pesanan** — `watchOrders`, `watchOrderByTicket`, `fetchOrderByTicket`,
  `fetchOrdersByWhatsapp`, `createOrder`, `updateOrderStatus`,
  `assignOjek`, `nextTicketCode`.
- **Menu** — `fetchMenus`, `watchMenus`, `setMenuAvailability`,
  `fetchCategories`, `fetchToppings`.
- **Lokasi** — `fetchLocations`, `watchLocations`.
- **Ojek** — `fetchOjekDrivers`, `fetchAvailableOjekDrivers`,
  `watchOjekDrivers`, `setOjekAvailability`.

Dengan pola ini, widget tidak perlu mengetahui nama kolom mentah dan
perubahan skema cukup ditangani di satu tempat.

---

## 3.7 Sinkronisasi Realtime

Supabase Realtime memakai channel `postgres_changes` pada tabel yang sudah
didaftarkan di publikasi (`rls_policies.sql`): `orders`, `order_items`,
`menus`, `locations`, `ojek_drivers`.

### 3.7.1 Halaman Tracking (`web_qr/src/pages/TrackingPage.tsx`)

1. Fetch awal `orders` + relasi `ojek_drivers` berdasarkan `ticket_code`.
2. Berlangganan `UPDATE` pada `orders` dengan filter
   `ticket_code=eq.<kode>`.
3. Berlangganan perubahan `order_items` dengan filter `order_id=eq.<id>`.
4. Saat `ojek_id` berubah, data ojek diambil ulang sehingga nama, plat, dan
   tombol WhatsApp muncul tanpa reload.
5. Indikator koneksi menampilkan **Live / Menghubungkan / Preview** beserta
   jam pembaruan terakhir.

### 3.7.2 Halaman Riwayat (`web_qr/src/pages/HistoryPage.tsx`)

1. Nomor WhatsApp terakhir disimpan di `localStorage`
   (`lapak-jajanan-customer-contact`) dan otomatis dicari saat halaman dibuka.
2. Berlangganan perubahan `orders` dengan filter
   `customer_whatsapp=eq.<nomor>` dan perubahan `order_items`.
3. Daftar "Dalam Proses" dan "Riwayat Selesai" ikut diperbarui otomatis.

### 3.7.3 Konsekuensi Desain

- Tidak ada polling berkala; beban baca ke database lebih rendah.
- Bila koneksi realtime terputus, UI tetap menampilkan data terakhir dan
  memberi penanda "Pembaruan realtime tidak aktif".
- Channel selalu dibersihkan (`removeChannel`) pada cleanup effect untuk
  mencegah kebocoran koneksi saat berpindah halaman.

---

## 3.8 Keamanan & Row Level Security

`database/database_schema.sql` mengaktifkan RLS pada seluruh tabel:

| Kebijakan | Kondisi | Tujuan |
| :--- | :--- | :--- |
| Baca publik | `SELECT using (true)` | Katalog, lokasi, dan pelacakan pesanan dapat diakses pelanggan tanpa login |
| Tulis prototipe | `FOR ALL using (true)` | Memungkinkan demo admin/POS sebelum integrasi JWT penuh |

**Catatan pengembangan:** kebijakan tulis `true` adalah keputusan prototipe.
Untuk produksi, kebijakan perlu diubah menjadi berbasis peran (JWT
`app_metadata.role`) sehingga hanya staf terautentikasi yang dapat mengubah
master data dan status pesanan. Operasi sensitif sebaiknya dipindahkan ke
fungsi `SECURITY DEFINER` (seperti `next_ticket_code()`) atau Edge Function.

Autentikasi staf memakai Supabase Auth dengan email/password. Akun dibuat
oleh pemilik melalui dashboard Supabase; aplikasi tidak menyediakan
registrasi mandiri.

---

## 3.9 Pemetaan Kebutuhan Fungsional

| Kode FR | Fitur | Implementasi |
| :--- | :--- | :--- |
| FR-A01 | Login staf | `core/auth/auth_service.dart`, `features/auth/login_page.dart` |
| FR-A02–A05 | Katalog, kategori, topping, stok | `MenuModel`, `SupabaseService.fetchMenus`, halaman admin |
| FR-A06–A09 | Pesanan & riwayat | `OrderModel`, `updateOrderStatus`, `fetchOrders` |
| FR-A10–A15 | POS kasir | `features/pos/` (data lokal, siap dihubungkan ke service) |
| FR-A16 | Lokasi & jam operasional | `LocationModel`, `fetchLocations` |
| FR-A17 | Ojek langganan | `OjekDriverModel`, `assignOjek`, `fetchAvailableOjekDrivers` |
| FR-O01–O10 | Laporan owner | `features/owner/` + `fetchOrders` |
| FR-P01 | Deteksi lokasi dari QR | `web_qr/src/lib/location.ts` |
| FR-P05–P07 | Checkout & pembayaran | `web_qr/src/pages/CheckoutPage.tsx` |
| FR-P08 | Tracking status | `TrackingPage.tsx` + Realtime |
| FR-P10 | Riwayat via WhatsApp | `HistoryPage.tsx` + Realtime |

---

## 3.10 Ringkasan Keputusan Arsitektur

1. **Supabase sebagai BaaS** — mempercepat pengembangan karena API, auth,
   realtime, dan database tersedia dalam satu layanan.
2. **Web untuk pelanggan, Flutter untuk staf** — pelanggan cukup membuka
   tautan/QR tanpa instalasi; staf membutuhkan aplikasi dengan akses perangkat.
3. **Kode tiket sekuensial berbasis sequence** — mudah dibaca kasir dan bebas
   race condition.
4. **Realtime channel per halaman** — pembaruan status terasa instan tanpa
   membebani database dengan polling.
5. **Model class eksplisit** — memisahkan bentuk database dari UI dan
   memudahkan pengujian unit (`test/models_test.dart`,
   `test/ticket_code_generator_test.dart`).
