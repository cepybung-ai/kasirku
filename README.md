# KasirKu — Aplikasi Kasir (POS) Mobile

Aplikasi POS untuk Android dan iOS, dibuat dengan Flutter. Data toko disimpan di
database MySQL hosting cPanel Anda, lewat API PHP kecil di folder `server/api`.
Pembaruan aplikasi dibagikan lewat GitHub Releases dan bisa dipasang langsung
dari dalam aplikasi (cukup ketuk "Perbarui" lalu "Instal").

## Fitur

- **Barang**: tambah, ubah, hapus, cari nama/barcode. Ada harga jual dan stok.
- **Kasir**: cari barang, scan barcode (scanner USB/Bluetooth), keranjang, hitung
  kembalian, tombol uang pas dan nominal cepat.
- **Struk**: tampil setelah bayar. Teks struk bisa disalin.
- **Stok otomatis**: dicek dan dikurangi di server saat transaksi tersimpan.
  Aman bila 2 kasir menjual barang yang sama bersamaan.
- **Laporan penjualan harian**: omzet, jumlah transaksi, barang terjual, dan
  riwayat transaksi per tanggal.
- **Multi perangkat**: login dengan akun yang sama di beberapa HP.
- **Pembaruan dalam aplikasi**: saat dibuka, aplikasi memeriksa rilis terbaru di
  GitHub. Kalau ada versi baru, muncul pemberitahuan. Ketuk "Perbarui", APK
  diunduh, lalu installer Android terbuka. Data tidak hilang karena APK baru
  ditandatangani dengan kunci yang sama.

## Struktur folder

```
lib/                         kode aplikasi Flutter
  services/api.dart          akses API PHP (login, barang, checkout, laporan)
  services/updater.dart      cek pembaruan GitHub + unduh + buka installer
  state/store.dart           keadaan aplikasi (sesi, barang, keranjang)
  screens/                   layar: atur server, masuk, kasir, barang, laporan, pengaturan
server/api/                  API PHP untuk cPanel
  config.example.php         contoh konfigurasi -> salin jadi config.php
  schema.sql                 daftar tabel MySQL (dibaca install.php; bisa juga untuk phpMyAdmin)
  install.php                buat tabel + akun admin (jalankan sekali, lalu hapus)
  login.php, logout.php, products.php, checkout.php, sales.php
.github/workflows/release.yml  build APK bertanda tangan + rilis GitHub otomatis
android/, ios/               folder platform
test/                        tes Flutter (keranjang, API, pembaruan, tampilan)
```

## 1. Siapkan database di cPanel (php.id)

1. Login ke cPanel, buka **MySQL Databases**.
2. Buat database, contoh `kasirku_db`.
3. Buat user database, contoh `kasirku_user`, dengan password kuat.
4. Di bagian **Add User To Database**, pilih user dan database tadi, klik
   **Add**, lalu centang **ALL PRIVILEGES**.
5. Catat: nama database, nama user, dan password.

## 2. Unggah API PHP ke cPanel

1. Buka **File Manager**, masuk ke `public_html`.
2. Buat folder `api`.
3. Unggah semua file dari `server/api/` ke folder `api` itu: `_bootstrap.php`,
   `schema.sql`, `login.php`, `logout.php`, `products.php`, `checkout.php`,
   `sales.php`, `install.php`, dan `config.example.php`.
4. Salin `config.example.php` menjadi `config.php` di folder yang sama. Edit isinya:
   - `dsn`: `mysql:host=localhost;dbname=kasirku_db;charset=utf8mb4`
     (ganti `kasirku_db` dengan nama database Anda; bila cPanel memakai host
     lain, misalnya `localhost:3306`, sesuaikan).
   - `user`: `kasirku_user`
   - `pass`: password database
   - `setup_key`: teks acak panjang pilihan Anda
5. Buka di browser: `https://domainanda.com/api/install.php`
   Isi kunci setup, email, dan password akun kasir. Klik **Pasang sekarang**.
   Halaman ini membuat semua tabel (dari `schema.sql`) dan akun admin.
6. **Hapus `install.php`** dari server setelah berhasil.
7. Pastikan PHP yang dipakai versi 8.0 atau lebih baru
   (cPanel > **MultiPHP Manager**). Ekstensi `pdo_mysql` biasanya sudah aktif.

Alamat server untuk aplikasi: `https://domainanda.com/api`.
Kalau memakai subdomain khusus (misalnya `api.domainanda.com` dengan document
root sendiri), alamatnya `https://api.domainanda.com`.

> Catatan: `server/api/config.php` berisi password database. File ini tidak
> boleh diunggah ke GitHub (sudah ada di `.gitignore`).

## 3. Jalankan aplikasi

Pasang Flutter SDK (lihat <https://docs.flutter.dev/get-started/install>), lalu
dari folder ini:

```bash
flutter pub get
flutter run            # dengan HP Android tersambung (USB debugging aktif)
```

Tes dan analisis kode:

```bash
flutter analyze
flutter test
```

Pemakaian pertama di HP:

1. Buka aplikasi. Isi **Alamat server** (`https://domainanda.com/api`), simpan.
2. Masuk dengan email dan password dari langkah 2 nomor 5.
3. Tambah barang di menu **Barang**, lalu mulai jual di menu **Kasir**.

HP kedua: pasang APK yang sama, isi alamat server yang sama, masuk dengan akun
yang sama.

## 4. GitHub, tanda tangan APK, dan pembaruan lewat notifikasi

Pembaruan dalam aplikasi membaca **rilis terbaru** dari repo GitHub Anda.
Karena itu repo harus **public** (jangan simpan file rahasia di repo ini;
`config.php`, keystore, dan `key.properties` sudah diabaikan oleh `.gitignore`).

### 4a. Unggah ke GitHub

Buat repo kosong di GitHub, misalnya `kasirku`, lalu dari folder ini:

```bash
git init
git add .
git commit -m "Versi pertama KasirKu"
git branch -M main
git remote add origin https://github.com/USERNAME/kasirku.git
git push -u origin main
```

Ganti `USERNAME` dengan akun GitHub Anda. Lalu buka
`lib/services/updater.dart`, ganti `kGithubRepo = 'USERNAME/kasirku'` dengan
repo Anda, commit, dan push lagi.

### 4b. Buat kunci tanda tangan (sekali saja)

Semua versi APK harus ditandatangani dengan kunci yang sama supaya bisa
menimpa versi lama tanpa uninstall. Buat di komputer Anda:

```bash
keytool -genkeypair -v -keystore keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias kasirku
```

(`keytool` ada di dalam Java JDK 17. Catat password yang Anda isi.)

Simpan `keystore.jks` di tempat aman. Kalau file ini hilang, pengguna harus
uninstall aplikasi untuk memasang versi baru.

Ubah keystore menjadi teks base64:

- Linux: `base64 -w0 keystore.jks > keystore.txt`
- macOS: `base64 -i keystore.jks -o keystore.txt`
- Windows PowerShell:
  `[Convert]::ToBase64String([IO.File]::ReadAllBytes("keystore.jks")) | Set-Content keystore.txt`

### 4c. Isi secret di GitHub

Di repo GitHub: **Settings > Secrets and variables > Actions > New repository secret**.
Buat empat secret:

| Nama | Isi |
| --- | --- |
| `KEYSTORE_BASE64` | seluruh isi `keystore.txt` |
| `KEYSTORE_PASSWORD` | password keystore |
| `KEY_ALIAS` | `kasirku` |
| `KEY_PASSWORD` | password key (biasanya sama dengan password keystore) |

### 4d. Rilis versi baru

1. Naikkan versi di `pubspec.yaml`, contoh `version: 1.0.1+2` (angka setelah `+`
   harus selalu naik). Versi yang tampil di aplikasi dan dipakai untuk cek
   pembaruan dibaca otomatis dari nilai `version:` di `pubspec.yaml`, jadi
   tidak ada angka versi lain yang perlu diubah di kode.
2. Commit, lalu buat tag dan push:

```bash
git add .
git commit -m "Rilis 1.0.1"
git tag v1.0.1
git push
git push --tags
```

GitHub Actions otomatis menjalankan analisis kode, tes, build APK bertanda
tangan, lalu membuat **Release** `v1.0.1` berisi file `kasirku.apk`.
Progresnya bisa dilihat di tab **Actions**.

### 4e. Pembaruan di HP

- APK rilis pertama dipasang sekali (unduh `kasirku.apk` dari halaman Releases,
  atau dari build lokal `flutter build apk --release` bila `android/key.properties`
  sudah ada).
- Saat ada rilis baru, ketika aplikasi dibuka muncul pemberitahuan
  "Pembaruan tersedia". Ketuk **Perbarui** → APK diunduh → installer Android
  terbuka → ketuk **Instal**. Selesai, tanpa mengunduh ulang dari awal.
- Pemeriksaan juga bisa dilakukan manual dari **Pengaturan > Periksa pembaruan**.
- Pertama kali update, Android mungkin meminta izin **Instal aplikasi tidak
  dikenal** untuk KasirKu. Aktifkan sekali saja.
- Android selalu menampilkan tombol konfirmasi **Instal**; aplikasi biasa tidak
  bisa memasang pembaruan tanpa izin itu.

## Catatan penting

- Aplikasi butuh internet. Tanpa internet, transaksi tidak bisa disimpan (belum
  ada mode offline).
- Kalau aplikasi menampilkan "Sesi berakhir", masuk lagi dengan akun yang sama.
  Sesi berlaku 90 hari (bisa diubah di `config.php`).
- Harga dan total selalu dihitung ulang di server saat checkout.
- Barcode scanner mode HID (USB/Bluetooth) langsung bisa dipakai: letakkan kursor
  di kolom pencarian Kasir, scan, barang langsung masuk keranjang.
- Cetak struk ke printer thermal belum ada di versi ini. Struk bisa dilihat di
  layar atau disalin.
- Membangun APK di komputer tanpa `android/key.properties` akan memakai kunci
  debug. APK debug tidak bisa menimpa APK rilis dari GitHub.
