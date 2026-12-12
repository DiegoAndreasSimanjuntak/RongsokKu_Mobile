# RongsokKu Mobile

Aplikasi Flutter untuk menghubungkan warga, pengepul, dan admin dalam proses
penjualan serta penjemputan barang rongsok. Aplikasi menggunakan PHP REST API
sebagai perantara ke MySQL; Flutter tidak mengakses MySQL secara langsung.

## Prasyarat

- Flutter SDK 3.32 atau lebih baru (Dart 3.8+).
- Git.
- Laragon dengan Apache, MySQL, PHP 8.1+, dan ekstensi `pdo_mysql`.
- Android Studio dengan Android SDK dan Android Emulator, atau perangkat Android
  dengan USB debugging aktif.
- VS Code dan ekstensi Flutter/Dart (opsional).

## Setup backend dan database lokal

1. Clone repository, lalu masuk ke folder proyek:

   ```powershell
   git clone https://github.com/DiegoAndreasSimanjuntak/RongsokKu_Mobile.git
   cd RongsokKu_Mobile
   ```

2. Salin folder `backend` proyek ke Laragon, sehingga file API berada di:
   `C:\laragon\www\rongsokku_api\api.php`.
3. Buka Laragon dan klik **Start All**.
4. Buka `http://localhost/phpmyadmin`, pilih **Import**, lalu impor
   `backend/schema.sql`. Skrip membuat database `rongsokku_mobile`, tabel, data
   harga barang, dan data demo. Mengimpor ulang aman dan tidak menggandakan seed.
5. Periksa `backend/config.php`. Default-nya memakai MySQL lokal dengan akun
   `root` dan password kosong. Sesuaikan pengaturan bila kredensial Laragon Anda
   berbeda; `pdo_mysql` harus aktif.
6. Tes API dengan membuka:

   ```text
   http://localhost/rongsokku_api/api.php?resource=materials
   ```

   Respons sukses berisi `{"success":true,"data":[...]}`.

Detail API dan catatan konfigurasi ada di [backend/README.md](backend/README.md).

## Reset database demo

> **Peringatan:** langkah ini menghapus seluruh data di database lokal
> `rongsokku_mobile`, termasuk akun dan transaksi yang dibuat sendiri.

Di phpMyAdmin, buka tab **SQL** dan jalankan:

```sql
DROP DATABASE rongsokku_mobile;
```

Setelah itu impor ulang `backend/schema.sql` melalui tab **Import**. Schema akan
membuat database, 10 tabel, data material, dan seed demo dari awal. Jangan jalankan
perintah ini pada database produksi.

## Install dan jalankan aplikasi

Di terminal pada folder proyek:

```powershell
flutter pub get
flutter emulators
flutter emulators --launch <EMULATOR_ID>
flutter devices
```

Ganti `<EMULATOR_ID>` dengan ID dari `flutter emulators`. Jika belum punya AVD,
buat Android Virtual Device di Android Studio → **Device Manager**.
Tunggu sampai emulator selesai boot dan muncul di `flutter devices` sebagai
perangkat online (bukan `offline`). Gunakan ID yang tampil pada daftar tersebut:

```powershell
flutter run -d <DEVICE_ID>
```

Ganti `<DEVICE_ID>` dengan ID dari `flutter devices`, misalnya `emulator-5554`.
Android Emulator di komputer yang sama memakai alamat API default `10.0.2.2`,
yang meneruskan koneksi ke Laragon di Windows. Pastikan Apache dan MySQL tetap
berjalan.

Jika emulator mengalami masalah grafis, coba:

```powershell
flutter run -d <DEVICE_ID> --no-enable-impeller
```

Untuk perangkat Android fisik, gunakan alamat IP LAN komputer dan pastikan
ponsel serta komputer berada pada jaringan yang sama:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20/rongsokku_api/api.php
```

Ganti `192.168.1.20` dengan IP komputer Anda dan izinkan koneksi Apache pada
Windows Firewall. Jangan gunakan `localhost` dari ponsel karena itu menunjuk ke
ponsel sendiri.

## Akun demo

Impor `backend/schema.sql` terlebih dahulu. Pada layar **Masuk**, ketuk akun demo
untuk mengisi kredensial dan masuk:

| Peran | Email | Kata sandi |
| --- | --- | --- |
| Warga | `demo.warga@rongsokku.test` | `Demo12345!` |
| Pengepul | `demo.pengepul@rongsokku.test` | `Demo12345!` |
| Pengepul (Lapak Berkah) | `demo.pengepul2@rongsokku.test` | `Demo12345!` |
| Pengepul (Mandiri Adiarsa) | `demo.pengepul3@rongsokku.test` | `Demo12345!` |
| Pengepul (antrean verifikasi) | `demo.verifikasi@rongsokku.test` | `Demo12345!` |
| Admin | `demo.admin@rongsokku.test` | `Demo12345!` |

Seed juga menyediakan alamat, permintaan, transaksi, top-up, sengketa, dan satu
pendaftaran pengepul untuk antrean verifikasi admin. Tiga lapak demo yang
terverifikasi memiliki kategori, jarak, rating, dan harga beli berbeda agar
warga dapat membandingkan pilihan. Aktivitas saldo dan transaksi contoh hanya
terikat pada akun pengepul demo utama. Akun pengepul demo tambahan dan pengepul
yang baru didaftarkan memiliki data sendiri dan saldo awal nol.

Akun ini untuk pengembangan lokal/kuliah. Jangan gunakan kredensial demo untuk
deployment publik.

## Hot reload dan validasi

Saat `flutter run` masih berjalan, tekan `r` di terminal untuk hot reload, `R`
untuk hot restart, dan `q` untuk menghentikan sesi. Pemeriksaan statis:

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

Dengan Laragon/MySQL aktif dan schema sudah diimpor, jalankan smoke test API:

```powershell
php backend\tests\api_smoke.php http://localhost/rongsokku_api/api.php
```

URL juga dapat diberikan lewat environment variable `RONGSOKKU_API_URL`.

## Masalah umum

| Masalah | Solusi |
| --- | --- |
| API mengembalikan kesalahan database | Pastikan Apache/MySQL aktif, `pdo_mysql` terpasang, `schema.sql` sudah diimpor ke `rongsokku_mobile`, dan `config.php` memakai database/kredensial yang benar. |
| API bisa dibuka di browser komputer, tetapi gagal dari emulator | Untuk Android Emulator gunakan URL `10.0.2.2`; pastikan Apache aktif dan izin internet ada. |
| `emulator-5554` offline | Tunggu emulator selesai boot, lalu cek `flutter devices` sebelum menjalankan `flutter run`. |
| Aplikasi terbuka di Windows, bukan emulator | Jalankan dengan `-d <ID-DEVICE>` dari hasil `flutter devices`. |
| Dependency atau error merah setelah clone | Jalankan `flutter pub get`. |
| Gradle gagal mengunduh dependency | Periksa koneksi internet, proxy, dan DNS, lalu ulangi build. |

## Teknologi dan fitur

- Flutter dan Dart.
- PHP REST API dengan PDO.
- MySQL/MariaDB untuk akun, barang, alamat, lapak, permintaan, transaksi,
  top-up, dan sengketa.
- Alur warga, pengepul, dan admin: pengajuan, penjemputan, timbang,
  konfirmasi, sengketa, dan pengelolaan data.
- Permintaan terbuka, perbandingan lapak, histori harga, statistik, dan
  rekam jejak pengepul.
- Pengguna dapat mengingat email masuk saja; kata sandi dan token sesi tidak
  disimpan di preferensi lokal.
- Dampak CO₂ dan kesetaraan serapan pohon adalah estimasi berdasarkan faktor
  tetap, bukan pengukuran emisi aktual.

## Batasan pengembangan

- Peta pada form alamat dan layar timbang masih berupa simulasi; aplikasi belum
  membuka layanan peta atau memperoleh koordinat GPS.
- Fitur lupa kata sandi belum tersedia.
- Akun demo dan konfigurasi Laragon hanya untuk pengembangan lokal. Jangan
  mengekspos server, kredensial, CORS permisif, atau HTTP tanpa TLS ke publik.
