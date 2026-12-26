# Panduan Lanjut di Termux dengan opencode

Ringkasan langkah. Detail lengkap ada di `README.md`.

## 1. Siapkan Termux

```bash
pkg install unzip git
flutter --version    # Flutter harus sudah terpasang di Termux
```

## 2. Ekstrak dan mulai projek

Letakkan `kasirku-proyek.zip` di folder kerja Termux, lalu:

```bash
unzip kasirku-proyek.zip -d kasirku-proyek
cd kasirku-proyek
git init
git branch -M main
flutter pub get
flutter analyze
flutter test
```

Buka opencode di folder itu:

```bash
opencode
```

## 3. Siapkan cPanel (php.id)

1. Buat database dan user database di **MySQL Databases**.
2. Tambahkan user ke database dengan **ALL PRIVILEGES**.
3. Unggah semua file `server/api/` ke folder `public_html/api` lewat **File Manager**.
4. Salin `config.example.php` menjadi `config.php`, lalu isi `dsn`, `user`, `pass`, dan `setup_key`.
5. Buka `https://domainanda.com/api/install.php`, isi kunci setup, email, dan password kasir.
6. Hapus `install.php` dari server.
7. Pastikan PHP versi 8.0 atau lebih baru.

Alamat server untuk aplikasi: `https://domainanda.com/api`.

## 4. Uji di HP

```bash
flutter run
```

Isi alamat server, masuk dengan akun kasir, lalu coba menu **Barang** dan **Kasir**.

## 5. GitHub dan rilis APK

1. Repo GitHub: `https://github.com/cepybung-ai/kasirku` (public).
2. `kGithubRepo` di `lib/services/updater.dart` sudah berisi `cepybung-ai/kasirku`.
3. Push kode:

```bash
git add .
git commit -m "Versi pertama KasirKu"
git remote add origin https://github.com/cepybung-ai/kasirku.git
git push -u origin main
```

4. Buat keystore sekali saja (butuh Java/keytool; bisa dijalankan di PC):

```bash
keytool -genkeypair -v -keystore keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias kasirku
```

5. Ubah keystore ke base64:

```bash
base64 -w0 keystore.jks > keystore.txt
```

6. Simpan `keystore.jks` di tempat aman. Jangan unggah ke GitHub.
7. Di GitHub, buka **Settings > Secrets and variables > Actions**, lalu isi empat secret:

| Nama | Isi |
| --- | --- |
| `KEYSTORE_BASE64` | isi `keystore.txt` |
| `KEYSTORE_PASSWORD` | password keystore |
| `KEY_ALIAS` | `kasirku` |
| `KEY_PASSWORD` | password key |

8. Untuk rilis versi baru, naikkan `version:` di `pubspec.yaml`, contoh `1.0.1+2`.
9. Commit, buat tag, lalu push:

```bash
git add .
git commit -m "Rilis 1.0.1"
git tag v1.0.1
git push
git push --tags
```

GitHub Actions menjalankan analyze, tes, build APK, lalu membuat Release `v1.0.1` berisi `kasirku.apk`.

## 6. Pembaruan di HP

1. Pasang `kasirku.apk` dari halaman Releases sekali saja.
2. Saat ada versi baru, buka aplikasi dan ketuk **Perbarui**.
3. Ketuk **Instal** saat installer Android muncul.
4. Bila diminta, aktifkan izin **Instal aplikasi tidak dikenal** untuk KasirKu.

## Catatan

- Jangan commit `server/api/config.php`, `android/key.properties`, atau file keystore.
- Build APK sebaiknya lewat GitHub Actions, karena Termux tidak punya Android SDK lengkap.
- Versi aplikasi dibaca otomatis dari `pubspec.yaml`.
