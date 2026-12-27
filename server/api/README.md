# KasirKu Cloud — Backend PHP multi-tenant

Backend untuk versi cloud **KasirKu POS** (aplikasi tetap gratis offline; cloud berbayar).
Satu database MySQL dipakai banyak toko, data dipisah lewat `store_id`.

## Konsep

- **Gratis:** aplikasi offline penuh di HP (SQLite), tanpa akun, tanpa server. Backend ini tidak dipakai.
- **Trial cloud:** 14 hari (bisa diubah di `config.php` → `trial_days`), sekali per nomor HP/email/perangkat.
- **Pro:** berbayar per masa aktif (kode lisensi), default 3 bulan/1 tahun (durasi bebas per kode).
- **Masa tenggang:** 7 hari setelah `paid_until` lewat; cloud masih aktif (`grace`).
- **Kedaluwarsa (`expired`):** endpoint cloud menolak dengan `403 {"code":"cloud_expired"}`; aplikasi kembali offline. Data lokal di HP tidak tersentuh.
- **Perangkat:** default 2 per toko untuk trial/Pro; bisa dicabut owner kapan saja. Kode lisensi bisa menimpa `device_limit` bila perlu.
- **Retensi data cloud:** `data_retention_days` (default 180 hari) — pembersihan dilakukan cron terpisah (belum dibuat).

## File

| File | Fungsi |
|---|---|
| `schema.sql` | Skema MySQL/MariaDB (produksi) |
| `schema.sqlite.sql` | Skema SQLite (hanya uji lokal) |
| `_bootstrap.php` | Koneksi DB, autentikasi token, `require_cloud()`, status paket, helper penjualan |
| `install.php` | Membuat semua tabel (pakai `setup_key`, lalu hapus file ini) |
| `trial.php` | Daftar toko + owner + trial 14 hari |
| `login.php` | Login owner (email/HP + password) atau kasir (kode toko + username + PIN) |
| `status.php` | Status paket, tanggal berakhir, daftar perangkat |
| `activate.php` | Tukar kode lisensi jadi perpanjangan cloud |
| `devices.php` | Lihat / cabut perangkat |
| `products.php` | CRUD barang + dukungan sinkron (`uuid`, `since`, soft delete) |
| `checkout.php` | Simpan penjualan, cek & kurangi stok, idempoten per `uuid` |
| `sales.php` | Laporan penjualan per rentang waktu |
| `cashiers.php` | Kelola akun kasir (khusus owner) |
| `admin_codes.php` | Pembuat kode lisensi (`KSK-XXXX-XXXX-XXXX`) lewat browser atau CLI |
| `logout.php` | Cabut token |

## Status paket (`plan.state`)

| State | Aktif? | Keterangan |
|---|---|---|
| `pro` | ya | `paid_until` belum lewat |
| `trial` | ya | dalam `trial_ends_at` |
| `grace` | ya | lewat `paid_until` maks `grace_days` (7 hari) |
| `expired` | tidak | cloud mati, aplikasi tetap jalan offline |

Respons login/status juga berisi `plan.active`, `plan.cloud`, `plan.trial_ends_at`,
`plan.paid_until`, `plan.grace_until`, `plan.device_limit`, `plan.devices_used`, dan `devices`.

## Kode error penting (`code`)

- `cloud_expired` (403) — masa aktif cloud habis.
- `device_limit` (403) — batas perangkat penuh.
- `trial_used` (409) — nomor/email/perangkat sudah pernah trial.
- `already_registered` (409) — nomor/email sudah terdaftar.
- `code_invalid` (404) — kode lisensi salah/sudah dipakai.
- `invalid_credentials` (401), `session_expired` (401), `unauthenticated` (401).
- `barcode_used` (409).
- `forbidden` (403) — butuh role owner.

## Alur trial

```http
POST /trial.php
{"store_name":"Toko A","phone":"0812...","email":"a@toko.id",
 "password":"rahasia","device_id":"uuid-installasi","device_name":"HP A1","platform":"android"}
```

Mengembalikan `token`, `expires_at`, `role`, `user`, `store` (termasuk `code` 6 karakter untuk login kasir),
`plan`, `devices`, `server_time`.

## Alur login

Owner:
```json
{"phone":"0812...","password":"rahasia","device_id":"...","device_name":"HP A2","platform":"android"}
```
(atau pakai `"email"`)

Kasir:
```json
{"store_code":"AB12CD","username":"kasir1","pin":"1234","device_id":"...","device_name":"HP Kasir","platform":"android"}
```

## Aktivasi

`admin_codes.php` (web dengan `setup_key`, atau CLI):
```bash
php admin_codes.php 12m 365 10        # 10 kode paket 12m, aktif 365 hari
php admin_codes.php 3m 90 5 3         # 5 kode 90 hari, batas perangkat jadi 3
```

Pembeli memasukkan kode di aplikasi:
```http
POST /activate.php
Authorization: Bearer <token owner>
{"code":"KSK-XXXX-XXXX-XXXX"}
```

Masa aktif ditambahkan dari `max(sekarang, sisa trial, paid_until)`.

## Sinkronisasi (rencana aplikasi)

- Barang: `POST /products.php` menerima `uuid` dari HP (upsert), `GET /products.php?since=<ISO>`
  mengembalikan perubahan termasuk yang dihapus (`deleted: true`). Karena presisi waktu 1 detik,
  klien sebaiknya meminta `since` = waktu sinkron terakhir dikurangi 1 detik.
- Penjualan: kirim `uuid` transaksi di `POST /checkout.php`; kirim ulang `uuid` yang sama mengembalikan
  transaksi lama tanpa mengurangi stok lagi.
- Stok selalu dihitung server saat checkout; bila stok tidak cukup, server menolak `400` dan aplikasi
  menandai transaksi itu sebagai konflik untuk diselesaikan pemilik.

## Deploy di cPanel

1. Buat database MySQL + user (ALL PRIVILEGES), unggah isi folder `server/api/` ke `public_html/api`.
2. Salin `config.example.php` → `config.php`, isi `db`, `setup_key`, `trial_days`, `grace_days`, dll.
3. Buka `https://domainanda.com/api/install.php`, isi `setup_key`, lalu **hapus `install.php`**.
4. Pastikan HTTPS aktif. `.htaccess` sudah meneruskan header `Authorization` untuk PHP-FPM/CGI
   dan menutup akses langsung ke `config.php`, `schema*.sql`, dan `_bootstrap.php`.
5. Buat kode lisensi lewat `admin_codes.php` (disarankan pindahkan/hapus setelah tidak dipakai) atau CLI.
6. Pertimbangkan izin folder agar `config.php` tidak bisa ditulis web, backup harian database, dan cron
   pembersihan data kedaluwarsa setelah `data_retention_days`.

## Uji lokal

```bash
bash server/tests/api_test.sh
```

Skrip menyalin API ke folder sementara, memakai SQLite, menjalankan `php -S`, lalu menguji 73 skenario:
install, trial + anti-abuse, batas 2 perangkat, isolasi data antar toko, CRUD barang, checkout idempoten,
stok, laporan, kasir, cabut perangkat, expiry, grace, aktivasi kode, logout.

## Belum dikerjakan (tahap berikutnya)

- Aplikasi Flutter: lapisan SQLite lokal, repository offline/cloud, antrean sinkronisasi, UI trial/aktivasi/perangkat.
- Cron pembersihan data cloud setelah retensi habis.
- Payment gateway otomatis (sekarang aktivasi manual lewat kode).
- Rate limit login/trial per IP dan verifikasi email/HP (OTP) bila diperlukan.
