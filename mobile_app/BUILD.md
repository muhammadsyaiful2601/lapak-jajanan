# Panduan Build Lapak Jajanan (Mobile)

Dokumen ini untuk seluruh anggota kelompok agar aplikasi Flutter dapat di-build
dan dijalankan dengan stabil di semua perangkat (Windows / macOS / Linux).

## 1. Prasyarat

Pastikan terinstal dan terdeteksi dengan benar:

```bash
flutter doctor
```

Harus tidak ada issue kritis pada:
- Flutter SDK
- Android toolchain (Android Studio + SDK command-line tools)
- Chrome (opsional, untuk web)
- Connected device (HP Android via USB debugging atau emulator)

## 2. Clone dan setup pertama kali

```bash
# Masuk ke folder mobile_app
cd mobile_app

# Ambil dependencies sesuai versi yang terkunci di pubspec.lock
flutter pub get
```

> **Penting:** Jangan `flutter pub upgrade` secara sembarangan. Gunakan `pubspec.lock` yang sudah di-commit agar semua anggota pakai versi dependency yang identik.

## 3. Menyalakan HP Android (debug mode)

1. Aktifkan **Developer Options** dan **USB Debugging** di HP.
2. Colokkan HP ke laptop via kabel USB.
3. Izinkan debugging saat notifikasi muncul di HP.
4. Verifikasi perangkat terdeteksi:

```bash
flutter devices
```

Harus muncul serial HP kamu (misalnya `CPH2711`).

## 4. Build dan jalankan (debug)

```bash
# Bersihkan build lama (selalu lakukan sebelum build pertama kali di mesin baru)
flutter clean

# Ambil dependencies ulang (jika perlu)
flutter pub get

# Jalankan di HP yang terdeteksi
flutter run
```

Atau tentukan perangkat secara eksplisit:

```bash
flutter run -d <device-id>
```

## 5. Jika build Gradle gagal (Windows file-lock)

Kemungkinan besar disebabkan cache incremental Kotlin yang terkunci. Langkah pemulihan:

```bash
flutter clean
# Tutup Android Studio / IDE yang membuka project ini
# Lalu coba lagi
flutter run
```

Jika masih gagal, matikan paksa proses Gradle daemon lalu coba kembali:

```bash
cd android
./gradlew --stop
cd ..
flutter clean
flutter run
```

## 6. File yang HANYA ada di lokal (JANGAN di-commit)

File berikut sudah diatur di `.gitignore` dan **tidak boleh** di-commit ke repo, karena setiap anggota memiliki path SDK yang berbeda:

- `mobile_app/android/local.properties` (berisi `flutter.sdk` dan `sdk.dir` milik masing-masing)
- `mobile_app/build/`
- `mobile_app/android/.gradle/`
- `mobile_app/.dart_tool/`
- `mobile_app/.idea/` dan `*.iml`

## 7. File yang SUDAH di-commit sebagai fix bersama

`mobile_app/android/gradle.properties` — berisi pengaturan yang sudah disesuaikan untuk stabilitas lintas-perangkat:

- `kotlin.incremental=false` — mencegah error *"Could not close incremental caches"* di Windows.
- `org.gradle.daemon=false` — mencegah Gradle daemon memegang file-lock antar-build.
- `org.gradle.jvmargs=-Xmx4G ...` — heap konservatif agar tidak OOM di laptop RAM 8 GB.

**Jangan mengubah file ini kecuali truly diperlukan dan telah diskusikan bersama tim.**

## 8. Checklist sebelum commit

- [ ] `flutter clean` sudah dijalankan (tidak ada folder `build/` yang ikut ter-commit)
- [ ] `flutter analyze` tidak menunjukkan error
- [ ] Hanya `pubspec.yaml`, `pubspec.lock`, `lib/`, dan `android/gradle.properties` yang berubah (biasanya)
- [ ] Tidak ada file `local.properties` atau hasil build yang ikut di-commit
