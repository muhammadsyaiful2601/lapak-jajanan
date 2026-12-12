# 📋 Dokumentasi Kontribusi Tim — Proyek Lapak Jajanan (PBL)

> **Branch:** `pbl`  
> **Perintah:** `git log pbl --no-merges --stat`  
> **Catatan:** Syaiful (`muhammadsyaiful2601`) memiliki tabel khusus di bagian 6 karena kontribusinya paling signifikan (26 commit, 51.711 perubahan).  
> **Tanggal Analisis:** 13 Desember 2026

---

## 🎯 Ringkasan Eksekutif

Pada branch `pbl`, terdapat **39 commit** dari **6 kontributor** (termasuk Syaiful), dengan total:

| Metrik | Nilai |
|--------|-------|
| Total Commit | 39 |
| Total File Diubah | 796 |
| Total Insertions (+) | 70.239 |
| Total Deletions (−) | 16.392 |
| Total Perubahan | 86.631 |

---

## 👥 1. Tika (`tikawulandari`)

| Metrik | Nilai |
|--------|-------|
| Commit | 6 |
| File | 48 |
| Insertions (+) | 12.248 |
| Deletions (−) | 796 |
| **Total Changes** | **13.044** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `79a30a6` | 2026-12-09 | Selesaikan fitur Admin Pesanan Online & Monitoring Operasional/Ongkir Owner | 9 | 3.052 | 58 |
| 2 | `295c3c9` | 2026-12-08 | Implementasi Slot 3 (M3): Kelola Pesanan Online Admin dengan Timestamp | 5 | 2.539 | 12 |
| 3 | `d4acd39` | 2026-12-03 | Selesaikan Slot 5 (M2): Logika Kasir POS Walk-In, QRIS & Struk Thermal | 8 | 1.952 | 656 |
| 4 | `93d178d` | 2026-11-30 | Update checkout_page | 1 | 1 | 1 |
| 5 | `5c3e3b1` | 2026-11-26 | feat(customer): add checkout, order tracking, and order history UI | 20 | 1.069 | 67 |
| 6 | `ddd258e` | 2026-11-26 | feat(customer): add checkout, order tracking, and order history UI | 5 | 3.635 | 2 |

### Fitur Utama
- **POS Kasir Walk-In, QRIS & Struk Thermal** — `pos_page.dart`, `pos_models.dart`, `pos_dialogs.dart`, `menu_card.dart`, `pos_top_bar.dart`, `pos_test.dart`
- **Admin Pesanan Online & Monitoring Operasional** — `online_order_model.dart`, `orders_page.dart`, `owner_monitoring_page.dart`, `owner_dashboard_page.dart`, `owner_shell.dart`
- **Customer Checkout, Order Tracking & History UI** — `checkout_page.dart`, `tracking_page.dart`, `order_history_page.dart`, `customer_theme.dart`

### File Signifikan
```
mobile_app/lib/features/pos/pos_page.dart
mobile_app/lib/features/pos/pos_models.dart
mobile_app/lib/features/pos/pos_dialogs.dart
mobile_app/lib/features/pos/pos_test.dart
mobile_app/lib/features/owner/owner_monitoring_page.dart
mobile_app/lib/features/owner/owner_dashboard_page.dart
mobile_app/lib/features/owner/owner_monitoring_model.dart
mobile_app/lib/features/admin/orders_page.dart
mobile_app/lib/features/customer/checkout_page.dart
mobile_app/lib/features/customer/tracking_page.dart

---

## 👥 2. Rahma (`Rahmatulfadillah`)

| Metrik | Nilai |
|--------|-------|
| Commit | 2 |
| File | 34 |
| Insertions (+) | 7.170 |
| Deletions (−) | 145 |
| **Total Changes** | **7.315** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `d681546` | 2026-12-10 | feat(pos): riwayat transaksi kasir dan cetak struk thermal/PDF | 11 | 4.175 | 86 |
| 2 | `43e5888` | 2026-11-26 | feat(owner): slicing dashboard dan laporan owner | 23 | 2.995 | 59 |

### Fitur Utama
- **Riwayat Transaksi Kasir & Cetak Struk Thermal/PDF** — `pos_transaction_repository.dart`, `pos_dialogs.dart`, `pos_transaction.dart`, `pos_history_page.dart`, `receipt_pdf_service.dart`, `pos_sidebar.dart`
- **Slicing Dashboard & Laporan Owner** — `owner_theme.dart`, `analytics_models.dart`, `order_type_page.dart`, `owner_dashboard_page.dart`, `payment_method_page.dart`, `sales_report_page.dart`, `transaction_report_page.dart`, `custom_charts.dart`, `kpi_card.dart`, `owner_shell.dart`

### File Signifikan
```
mobile_app/lib/features/pos/pos_history_page.dart          (2.185 lines)
mobile_app/lib/features/pos/services/receipt_pdf_service.dart  (645 lines)
mobile_app/lib/features/pos/models/pos_transaction.dart     (599 lines)
mobile_app/lib/features/owner/owner_dashboard_page.dart     (971 lines)
mobile_app/lib/data/models/analytics_models.dart            (370 lines)
mobile_app/lib/features/owner/sales_report_page.dart
```

---

## 👥 3. Arum (`Arum`)

| Metrik | Nilai |
|--------|-------|
| Commit | 1 |
| File | 33 |
| Insertions (+) | 6.143 |
| Deletions (−) | 197 |
| **Total Changes** | **6.340** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `c4d59c1` | 2026-11-27 | feat(admin): implement master and location management UI | 33 | 6.143 | 197 |

### Fitur Utama
- **Admin Master & Location Management UI** — `admin_dashboard_page.dart`, `catalog_page.dart`, `categories_page.dart`, `locations_page.dart`, `menu_editor_dialog.dart`, `outlet_configuration_page.dart`, `toppings_page.dart`, `admin_widgets.dart`, `app_shell.dart`, `outlet_model.dart`, `app_router.dart`, `app_bootstrap.dart`

### File Signifikan
```
mobile_app/lib/features/admin/menu_editor_dialog.dart      (1.673 lines)
mobile_app/lib/features/admin/toppings_page.dart            (532 lines)
mobile_app/lib/features/admin/categories_page.dart          (501 lines)
mobile_app/lib/features/admin/admin_dashboard_page.dart     (420 lines)
mobile_app/lib/features/admin/catalog_page.dart             (432 lines)
mobile_app/lib/features/admin/locations_page.dart           (337 lines)
mobile_app/lib/features/shared/widgets/app_shell.dart       (496 lines)
```

---

## 👥 4. Widia (`widia1606`)

| Metrik | Nilai |
|--------|-------|
| Commit | 1 |
| File | 36 |
| Insertions (+) | 4.071 |
| Deletions (−) | 289 |
| **Total Changes** | **4.360** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `1ce03de` | 2026-12-10 | feat: update order tracking and operations | 36 | 4.071 | 289 |

### Fitur Utama
- **Order Tracking & Operations** — `ticket_code_generator.dart`, `order_model.dart`, `location_model.dart`, `menu_model.dart`, `ojek_driver_model.dart`, `auth_service.dart`, `login_page.dart`, `owner_analytics_service.dart`, `owner_dashboard_page.dart`, `pos_page.dart`, `checkout_page.dart`, `history_page.dart`, `tracking_page.dart`, `supabase_service.dart`

### File Signifikan
```
mobile_app/lib/data/models/order_model.dart                (442 lines)
mobile_app/lib/features/auth/login_page.dart               (286 lines)
mobile_app/lib/features/owner/owner_analytics_service.dart (222 lines)
mobile_app/lib/data/services/supabase_service.dart         (339 lines)
web_qr/src/pages/TrackingPage.tsx                          (669 lines)
docs/bab3_arsitektur_skema_database.md                     (502 lines)
mobile_app/lib/features/admin/outlet_configuration_page.dart
mobile_app/lib/features/admin/locations_page.dart
```

---

## 👥 5. Hafiz (`Hafiz-120`)

| Metrik | Nilai |
|--------|-------|
| Commit | 3 |
| File | 25 |
| Insertions (+) | 3.402 |
| Deletions (−) | 459 |
| **Total Changes** | **3.861** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `84da940` | 2026-12-03 | feat(web): complete customer checkout flow | 3 | 305 | 84 |
| 2 | `1a35719` | 2026-12-03 | feat(owner): implement period sales monitoring | 5 | 896 | 366 |
| 3 | `09f4b55` | 2026-11-26 | feat(pos): implement kasir POS modular mingguan | 17 | 2.201 | 9 |

### Fitur Utama
- **Customer Checkout Flow (Web)** — `CheckoutPage.tsx`, `customer.css`, `README.md`
- **Owner Period Sales Monitoring** — `owner_sales_models.dart`, `sales_report_page.dart`, `owner_dashboard_page.dart`, `supabase_service.dart`
- **Kasir POS Modular Mingguan** — `pos_page.dart`, `pos_models.dart`, `pos_dialogs.dart`, `menu_card.dart`, `pos_shared.dart`, `pos_sidebar.dart`, `pos_top_bar.dart`, `pos_app_colors.dart`

### File Signifikan
```
mobile_app/lib/features/pos/pos_page.dart                  (936 lines)
mobile_app/lib/features/owner/sales_report_page.dart       (488 lines)
mobile_app/lib/features/owner/owner_dashboard_page.dart    (427 lines)
mobile_app/lib/features/pos/widgets/pos_top_bar.dart       (116 lines)
web_qr/src/pages/CheckoutPage.tsx                          (353 lines)
web_qr/src/customer.css
```

---

## 👥 6. Syaiful (`muhammadsyaiful2601`) — Khusus

| Metrik | Nilai |
|--------|-------|
| Commit | 26 |
| File | 620 |
| Insertions (+) | 37.205 |
| Deletions (−) | 14.506 |
| **Total Changes** | **51.711** |

### Daftar Commit

| # | Commit | Tanggal | Pesan Commit | File | + | − |
|---|--------|---------|--------------|------|---|---|
| 1 | `b18d8cc` | 2026-12-12 | refactor: simplify local setup and idempotent database schema | 27 | 649 | 170 |
| 2 | `506fd82` | 2026-12-12 | chore(db): add idempotent dev admin and owner auth accounts to seed_dev.sql | 2 | 143 | 4 |
| 3 | `577e0cf` | 2026-12-12 | fix(payments): add pg_cron QRIS expiry job and hide expired QR/simulation UI | 7 | 184 | 24 |
| 4 | `6b93407` | 2026-12-12 | fix(security): tracking_token, PII masking, rate limiting, strict CORS, atomic order RPC, and ticket_code hardening | 19 | 1.224 | 408 |
| 5 | `189b425` | 2026-12-12 | chore(db): add idempotent dev seed and update database setup docs | 3 | 214 | 7 |
| 6 | `1131e4b` | 2026-12-12 | fix(web): single-source LocationProvider, unique realtime topics, ErrorBoundary, and multi-store resolution | 11 | 359 | 128 |
| 7 | `6af3a7f` | 2026-12-11 | feat(database): add order rejection status and fields | 72 | 2.379 | 7.053 |
| 8 | `845a63f` | 2026-12-10 | feat: pindahkan perubahan ke branch syaiful (web QR, database schema, RLS policies, docs) | 36 | 3.488 | 370 |
| 9 | `ff6ee7b` | 2026-12-10 | fix(admin): cegah overflow judul jam operasional pada layar 320px | 1 | 6 | 4 |
| 10 | `4193f79` | 2026-12-09 | docs: add task assignment schedule for project weeks 3-5 | 1 | 119 | 0 |
| 11 | `7ad96a3` | 2026-12-03 | feat(database): add location slug, order PB1 amount, and harden RLS | 19 | 461 | 96 |
| 12 | `6e4fffc` | 2026-12-03 | feat: add basic scaffold pages and services for PBL | 29 | 1.313 | 6 |
| 13 | `4c2cf5a` | 2026-12-03 | chore: add web platform support and owner analytics dashboard | 17 | 869 | 25 |
| 14 | `97a4352` | 2026-12-03 | feat(admin): logika lokasi, tarif ongkir & ojek online (M2 slot 4) | 11 | 2.397 | 9 |
| 15 | `d69d404` | 2026-12-02 | docs: add CHANGELOG.md for supabase-postgres-best-practices v1.6.0 release | 81 | 4.595 | 0 |
| 16 | `9ebbb06` | 2026-12-02 | chore: update database seed config and improve Gradle/env configuration for stability | 9 | 340 | 6 |
| 17 | `1fd81f4` | 2026-11-28 | feat: add windows linter rule and update mobile app dependencies | 72 | 2.733 | 7 |
| 18 | `f4010be` | 2026-11-27 | chore(mobile): hapus folder windows (target build desktop tak dipakai) | 18 | 0 | 1.108 |
| 19 | `adaa3ca` | 2026-11-27 | fix(web): kembalikan MenuPage & index.css yang tertimpa merge arum | 3 | 1.223 | 243 |
| 20 | `1b9e93e` | 2026-11-27 | refactor(mobile): hapus fitur customer — porting ke web selesai & teruji | 4 | 0 | 3.597 |
| 21 | `bbda0bc` | 2026-11-27 | Fix: resolve Dart analysis errors from arum merge - update imports, fix appRouter references, fix deprecated APIs | 15 | 1.850 | 779 |
| 22 | `f400079` | 2026-11-27 | docs: laporan minggu 1, rencana minggu 2 (T1-T7), rencana porting & roadmap 5 minggu | 5 | 632 | 0 |
| 23 | `3fa4431` | 2026-11-27 | feat(web): port halaman customer mobile ke web (checkout, tracking, riwayat) | 8 | 2.618 | 159 |
| 24 | `2880a4d` | 2026-11-27 | fix(router): sediakan GlobalMaterialLocalizations untuk rute customer | 3 | 11 | 11 |
| 25 | `875d201` | 2026-11-26 | setup: fondasi monorepo, PRD, schema Supabase, scaffold Flutter & web | 19 | 2.436 | 292 |
| 26 | `202d041` | 2026-11-26 | first commit: PRD dan fondasi monorepo Lapak Jajanan (Supabase, Flutter, web QR) | 115 | 6.962 | 0 |

### Fitur Utama
- **Fondasi Monorepo & Setup Awal** — `202d041` (first commit), `875d201` (setup monorepo, PRD, schema Supabase, scaffold Flutter & web)
- **Database & Schema** — `database_schema.sql`, `seed.sql`, `rls_policies.sql`, `seed_dev.sql`, `payment_gateway.sql`, `rpc_ticket_code.sql`
- **Supabase Edge Functions** — `create-online-order`, `order-history`, `order-tracking`, `payment-status`, `qris-webhook`, `simulate-qris-payment`, `_shared/http.ts`, `_shared/pii.ts`, `_shared/rateLimit.ts`
- **Web QR (Customer)** — `CheckoutPage.tsx`, `TrackingPage.tsx`, `HistoryPage.tsx`, `MenuPage.tsx`, `CartPage.tsx`, `customer.css`, `payments.ts`, `location.ts`
- **Mobile App (Flutter)** — `app_router.dart`, `supabase_service.dart`, `auth_service.dart`, `login_page.dart`, `owner_dashboard_page.dart`, `admin_dashboard_page.dart`, `main.dart`
- **DevOps & Config** — `pubspec.yaml`, `pubspec.lock`, `gradle.properties`, `vite.config.ts`, `.env.example`, `run.ps1`, `run.sh`, Windows runner files
- **Dokumentasi** — `README.md`, `docs/01_panduan_setup.md`, `docs/06_m2_slot4_admin_lokasi_ojek.md`, `Pembagian_Tugas_Minggu_3_4_5_Tim_Warung_Ceria.md`

### File Signifikan
```
database/database_schema.sql
database/seed_dev.sql
database/seed.sql
database/rls_policies.sql
supabase/functions/create-online-order/index.ts
supabase/functions/order-tracking/index.ts
supabase/functions/payment-status/index.ts
supabase/functions/simulate-qris-payment/index.ts
web_qr/src/pages/CheckoutPage.tsx
web_qr/src/pages/TrackingPage.tsx
web_qr/src/pages/HistoryPage.tsx
web_qr/src/lib/payments.ts
mobile_app/lib/data/services/supabase_service.dart
mobile_app/lib/core/router/app_router.dart
mobile_app/lib/features/auth/login_page.dart
mobile_app/lib/main.dart
README.md
```

---

## 📊 Perbandingan Kontributor (Semua Anggota)

| Kontributor | Commit | File | Insertions (+) | Deletions (−) | Total | Share |
|-------------|--------|------|----------------|---------------|-------|-------|
| **Tika** | 6 | 48 | 12.248 | 796 | **13.044** | 15.1% |
| **Rahma** | 2 | 34 | 7.170 | 145 | **7.315** | 8.4% |
| **Arum** | 1 | 33 | 6.143 | 197 | **6.340** | 7.3% |
| **Widia** | 1 | 36 | 4.071 | 289 | **4.360** | 5.0% |
| **Hafiz** | 3 | 25 | 3.402 | 459 | **3.861** | 4.5% |
| **Syaiful** | 26 | 620 | 37.205 | 14.506 | **51.711** | 59.7% |
| **TOTAL** | **39** | **796** | **70.239** | **16.392** | **86.631** | **100%** |

---

## 🎬 Rekomendasi Alur Demo

Berdasarkan kontribusi dan signifikansi fitur, berikut alur demo yang disarankan:

### Demo Utama (Prioritas Tinggi)

| No | Fitur | Kontributor | File Utama |
|----|-------|-------------|------------|
| 1 | **POS Kasir Walk-In, QRIS & Struk Thermal** | Tika | `pos_page.dart`, `pos_models.dart`, `pos_dialogs.dart` |
| 2 | **Riwayat Transaksi & Cetak Struk PDF** | Rahma | `pos_history_page.dart`, `receipt_pdf_service.dart` |
| 3 | **Admin Master & Manajemen Lokasi** | Arum | `menu_editor_dialog.dart`, `locations_page.dart`, `categories_page.dart` |
| 4 | **Order Tracking & Operasi** | Widia | `order_model.dart`, `tracking_page.dart`, `ticket_code_generator.dart` |
| 5 | **Dashboard Owner & Sales Monitoring** | Hafiz + Rahma | `owner_dashboard_page.dart`, `sales_report_page.dart`, `owner_monitoring_page.dart` |
| 6 | **Customer Checkout Flow (Web)** | Hafiz | `CheckoutPage.tsx`, `customer.css` |

### File Paling Signifikan untuk Screenshot / Live Coding

```
mobile_app/lib/features/pos/pos_page.dart
mobile_app/lib/features/pos/pos_history_page.dart
mobile_app/lib/features/pos/services/receipt_pdf_service.dart
mobile_app/lib/features/owner/owner_dashboard_page.dart
mobile_app/lib/features/owner/owner_monitoring_page.dart
mobile_app/lib/features/admin/menu_editor_dialog.dart
mobile_app/lib/features/admin/orders_page.dart
web_qr/src/pages/CheckoutPage.tsx
web_qr/src/pages/TrackingPage.tsx
mobile_app/lib/data/models/order_model.dart
```

---

## 📁 Struktur Repositori (Ringkasan)

```
Lapak Jajanan/
├── mobile_app/          # Flutter mobile app (kasir, admin, owner)
├── web_qr/              # Web QR (customer checkout, tracking)
├── database/            # SQL schema, seed, RLS policies
├── supabase/            # Edge functions, config
└── docs/                # Dokumentasi teknis & panduan setup
```

---

> **Dokumen ini dibuat untuk keperluan dokumentasi dan persiapan demo PBL.**  
> Data dihasilkan dari `git log pbl --no-merges --stat` — semua kontributor termasuk Syaiful (`muhammadsyaiful2601`).