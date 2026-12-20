# Panduan CI/CD Rilis Mobile (Flutter)

Panduan ini menjelaskan cara menyiapkan build APK otomatis lewat GitHub Actions,
menandatangani APK dengan keystore rilis, dan mempublikasikan rilis GitHub.
Aplikasi Flutter membaca rilis terbaru langsung dari GitHub Releases untuk
menampilkan notifikasi/dialog pembaruan. Webhook ke Supabase dan tabel
`app_versions` masih dipertahankan sebagai jalur lama/opsional.

Alur singkat:

```
git tag v1.0.1  ──push──▶  release-mobile.yml
                               │ build APK (release signing)
                               ▼
                        GitHub Release (asset .apk)
                               │
                              ┌─────────────────────────────┐
                              │ Aplikasi membaca Releases   │
                              │ langsung dari GitHub API    │
                              └─────────────────────────────┘
                               │ (opsional, jalur lama)
                               │ webhook "release published"
                               ▼
                     Edge Function github-release-hook
                               │ upsert service role
                               ▼
                        tabel app_versions
```

Catatan penting: pengecekan pembaruan utama tidak lagi memerlukan Supabase
`app_versions`. Rilis dengan `version_code` sama tetap dianggap pembaruan
bila asset APK/catatan/`updated_at` GitHub berubah. Lihat bagian 5 dan 8.

## 1. Buat keystore rilis (PowerShell)

Jalankan dari folder `mobile_app/android/app` agar file tersimpan di sana:

```powershell
cd mobile_app\android\app

keytool -genkeypair -v `
  -keystore upload-keystore.jks `
  -storetype JKS `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10000 `
  -alias upload `
  -storepass "GANTI_PASSWORD_KUAT" `
  -keypass "GANTI_PASSWORD_KUAT" `
  -dname "CN=Lapak Jajanan, OU=Mobile, O=Lapak Jajanan, L=Bandung, S=Jawa Barat, C=ID"
```

> Simpan file `upload-keystore.jks` dan password-nya di tempat aman (bukan di
> repository). Jika keystore hilang, APK baru tidak bisa memperbarui APK lama
> karena signature berbeda.

## 2. Ubah keystore menjadi Base64

Base64 **wajib satu baris** (tanpa newline), karena akan disimpan sebagai satu
GitHub Secret:

```powershell
[Convert]::ToBase64String(
  [IO.File]::ReadAllBytes("$PWD\upload-keystore.jks")
) | Set-Content -NoNewline upload-keystore.b64

Get-Content upload-keystore.b64
```

Salin seluruh isi `upload-keystore.b64` ke clipboard:

```powershell
Get-Content upload-keystore.b64 | Set-Clipboard
```

Setelah selesai, hapus file Base64 lokal karena isinya setara dengan keystore
asli:

```powershell
Remove-Item upload-keystore.b64
```

## 3. Daftar GitHub Secrets yang wajib diisi

Buka **Repository → Settings → Secrets and variables → Actions → New repository
secret**, lalu tambahkan:

| Nama Secret | Isi |
|---|---|
| `KEYSTORE_BASE64` | Isi file `upload-keystore.b64` (satu baris, tanpa newline) |
| `KEYSTORE_PASSWORD` | Password keystore (`-storepass` saat membuat keystore) |
| `KEY_ALIAS` | Alias key, misalnya `upload` |
| `KEY_PASSWORD` | Password key (`-keypass`, biasanya sama dengan storepass) |
| `VITE_SUPABASE_URL` | URL project Supabase, mis. `https://xxxx.supabase.co` |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | Publishable/anon key Supabase |

Workflow `release-mobile.yml` akan menulis `VITE_SUPABASE_*` ke `mobile_app/.env`
sebelum build, lalu menghapus keystore dan `.env` dari runner setelah selesai.

> Build lokal tetap aman: bila `KEYSTORE_PATH`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`,
> atau `KEY_PASSWORD` tidak tersedia, `android/app/build.gradle.kts` otomatis
> memakai debug signing. Workflow CI menolak build rilis bila secret belum
> lengkap, sehingga APK debug tidak pernah terbit sebagai rilis.

## 4. Deploy Edge Function webhook

Fungsi berada di `supabase/functions/github-release-hook/`.

```powershell
# Buat secret acak, simpan nilainya untuk dua tempat:
#   - Supabase secrets (GITHUB_WEBHOOK_SECRET)
#   - Webhook GitHub (Secret)
$secret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 48 | ForEach-Object { [char]$_ })
$secret

supabase secrets set GITHUB_WEBHOOK_SECRET=$secret
supabase functions deploy github-release-hook
```

Pastikan `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` sudah tersedia sebagai
secret Edge Function (biasanya sudah otomatis di project Supabase).

Fungsi ini:

1. Menolak request selain `POST`.
2. Memverifikasi header `x-hub-signature-256` dengan HMAC SHA-256 memakai
   `GITHUB_WEBHOOK_SECRET`.
3. Hanya memproses event `release` dengan action `published` (draft/prerelease
   dilewati).
4. Mengambil `tag_name`, catatan rilis, dan URL aset `.apk`.
5. Mengambil `version_code` dari penanda `<!-- version_code: N -->` yang
   ditulis workflow, atau menghitungnya dari tag (`v1.0.1` → `10001`).
6. Melakukan `upsert` ke `app_versions` (konflik pada `platform, version_code`)
   memakai service role key.

## 5. Pengecekan GitHub langsung dan versi sama

Aplikasi membuka `GET /repos/<owner>/<repo>/releases?per_page=20` dan memilih
rilis non-draft/non-prerelease dengan `version_code` tertinggi. Rilis tanpa
asset `.apk` dilewati.

- `version_code` lebih tinggi dari build lokal -> tampilkan dialog.
- `version_code` sama -> tampilkan bila fingerprint rilis berubah (tag, id
  asset APK, URL unduhan, `updated_at`, flag force). Ini mendukung "trigger
  versi sama tapi ada pembaruan", mis. re-upload APK atau edit catatan rilis.
- `version_code` lebih rendah -> abaikan.

Fingerprint dan build baseline disimpan di SharedPreferences. Saat pengguna
memilih **Nanti** atau **Update Sekarang** (untuk pembaruan biasa), rilis
ditandai sebagai sudah ditanggapi. Untuk force update, penandaan ditahan sampai
versi baru terpasang, sehingga dialog tetap muncul bila aplikasi lama belum
di-update.

Repo GitHub default adalah `muhammadsyaiful2601/lapak-jajanan`. Untuk fork/
kustomisasi, setel `GITHUB_REPO=owner/repo` di `.env` atau
`--dart-define=GITHUB_REPO=owner/repo`. Repository sebaiknya publik karena
aplikasi membaca GitHub API tanpa token. Jika privat, pindahkan pengecekan ke
server/Edge Function dan jangan simpan token di aplikasi.

Pemeriksaan terjadi saat app pertama tampil, setiap 6 jam, dan saat app kembali
sebelum foreground. Error jaringan/GitHub diabaikan agar app tetap bisa dibuka.

## 6. Daftarkan webhook di GitHub

Buka **Repository → Settings → Webhooks → Add webhook**:

| Kolom | Nilai |
|---|---|
| Payload URL | `https://<project-ref>.supabase.co/functions/v1/github-release-hook` |
| Content type | `application/json` |
| Secret | nilai `$secret` yang sama dengan `GITHUB_WEBHOOK_SECRET` |
| SSL verification | Enable |
| Which events? | Let me select individual events → centang **Releases** |
| Active | Centang |

`<project-ref>` adalah bagian sebelum `.supabase.co` pada URL project.

Uji dengan **Recent Deliveries → Redeliver** setelah rilis pertama. Respons
sukses berisi JSON seperti:

```json
{
  "ok": true,
  "platform": "android",
  "version_name": "1.0.1",
  "version_code": 2,
  "is_force_update": false,
  "apk_url": "https://github.com/.../app-release.apk"
}
```

## 7. Cara merilis versi baru

1. Naikkan versi di `mobile_app/pubspec.yaml`, misalnya `version: 1.0.1+2`.
   Angka setelah `+` adalah `version_code` yang dibandingkan aplikasi.
2. Commit, lalu buat tag dan push:

   ```powershell
   git add mobile_app/pubspec.yaml
   git commit -m "chore(mobile): bump versi ke 1.0.1+2"
   git tag v1.0.1
   git push origin HEAD
   git push origin v1.0.1
   ```

3. Workflow `Release Mobile APK` berjalan otomatis: build APK, unggah artifact,
   dan publikasikan GitHub Release berisi `app-release.apk`.
4. Aplikasi membaca GitHub Release ini langsung dan menampilkan notifikasi
   bagi pengguna yang build-nya lebih lama. Webhook ke Edge Function
   (`app_versions`) hanya opsional/jalur lama.

Rilis juga bisa dijalankan manual dari **Actions → Release Mobile APK → Run
workflow**. Pada mode manual, nama tag diambil dari versi di `pubspec.yaml`
(`v1.0.1`).

## 8. Update wajib (force update)

Secara default rilis tidak wajib. Untuk memaksa, tambahkan penanda
`<!-- force_update: true -->` pada body rilis sebelum rilis dipublikasikan.
Aplikasi membaca penanda ini langsung dari GitHub. Untuk jalur lama/opsional,
bisa juga mengubah baris rilis di `app_versions`:

```sql
UPDATE public.app_versions
SET is_force_update = TRUE
WHERE platform = 'android' AND version_code = 2;
```

Saat `is_force_update = TRUE`, dialog menggunakan `PopScope(canPop: false)`,
tombol **Nanti** dan tombol tutup disembunyikan, sehingga pengguna hanya bisa
melanjutkan lewat tombol **Update Sekarang**. Untuk force update, aplikasi tidak
menandai rilis sebagai selesai sampai versi baru terpasang, jadi dialog tetap
muncul bila aplikasi lama belum di-update.

## 9. Checklist verifikasi

- [ ] `flutter analyze` bersih di `mobile_app/`.
- [ ] `flutter build apk --release` berhasil lokal (dengan atau tanpa keystore
      rilis).
- [ ] Tag `v*` memicu workflow dan GitHub Release berisi `app-release.apk`.
- [ ] Delivery webhook berwarna hijau (HTTP 200) di GitHub.
- [ ] Baris baru muncul di `app_versions` dengan `version_code` yang benar.
- [ ] Aplikasi versi lama menampilkan dialog update, tombol **Update Sekarang**
      membuka `apk_url`, dan dialog tidak bisa ditutup saat force update.
