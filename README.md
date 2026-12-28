# AnimeTube

AnimeTube adalah aplikasi Flutter untuk mencari, menjelajahi, dan menonton anime dari beberapa provider dalam satu aplikasi. Interaksinya tetap familiar seperti aplikasi video modern, dengan identitas visual AnimeTube sendiri: dark navy, aksen coral solid, hierarchy editorial, dan kartu berbasis poster anime. Data katalog dan tautan streaming diperoleh melalui REST API; proyek ini bukan backend maupun scraper.

> [!WARNING]
> API publik memiliki batas **50 request per menit**. AnimeTube memakai batas internal yang lebih aman, yaitu **45 request per 60 detik**, cache lima menit, deduplikasi request, dan fallback cache agar tidak melakukan spam. Jangan menghapus perlindungan ini atau melakukan refresh berulang. Pelanggaran dapat memperoleh tiga peringatan sebelum ban permanen.

## Fitur utama

- Halaman Setelan dengan pencarian lokal, pusat penyimpanan, dan pratinjau laporan masalah aman sebelum disalin.
- Status koleksi manual (Sedang ditonton/Selesai/Ditunda/Berhenti), filter status, serta pengingat backup lokal yang dapat ditunda tujuh hari.
- Perpustakaan offline untuk membaca koleksi/detail tersimpan tanpa API dan membuka video unduhan. Detail tersimpan tidak berarti video sudah diunduh.
- Pusat penyimpanan mengurutkan file terbesar dan menyediakan hapus pilihan dengan konfirmasi. Ukuran berdasarkan laporan downloader, bukan pemindaian kapasitas perangkat.
- Beranda anime ongoing dan completed dengan feed responsif.
- Dua belas sumber streaming yang dapat dipilih: **Otakudesu, Samehadaku, Donghua, Animasu, Anoboy, Oploverz, Anime Indo, Animekuindo, Donghub, Animekompi, Winbu**, dan **Nekopoi (18+, opsional)**.
- Pemilih sumber berbentuk bottom sheet yang dapat dicari, dikelompokkan berdasarkan jenis konten, menampilkan kemampuan tiap sumber, dan tetap nyaman di layar kecil.
- Pencarian terpadu untuk koleksi, history, Like, folder, antrean, video offline, dan hasil provider; request online hanya dibuat setelah tombol Cari ditekan.
- Detail anime, daftar episode, sinopsis, genre, status, dan rekomendasi.
- Pemutaran video di dalam aplikasi melalui native player atau WebView, tergantung jenis URL server.
- Pemilihan server streaming dan melanjutkan posisi terakhir pada stream native.
- Koleksi, Tonton Nanti, Like, dan riwayat tontonan yang tersimpan secara lokal.
- Progress lokal otomatis sekitar setiap lima detik dan saat aplikasi masuk
  background/layar tonton ditutup, dengan status Sudah dibuka, Lanjut mm:ss,
  atau Selesai ditonton. Timeline WebView dicatat jika provider mengeksposnya.
- Detail seri menampilkan posisi terakhir per episode; detail episode memakai
  centang untuk selesai dan ikon jam ringkas untuk tontonan belum selesai.
- Smart resume mengabaikan 30 detik awal, sleep timer dapat menjeda pemutaran,
  dan player inline menyediakan kunci sentuhan untuk mencegah salah tap.
- Status episode dapat diubah massal dari detail seri dan filter `Lanjut
  Nonton` mengumpulkan progress yang belum selesai secara lokal.
- Shelf **Lanjutkan Menonton** tanpa request API tambahan.
- Backup dan restore melalui clipboard JSON atau file `.animetube-backup` Android.
- Download Manager persisten dengan perpustakaan offline, pause/resume/retry, batas concurrency/ruang, cleanup episode selesai, dan pemutaran `content://` di dalam aplikasi.
- Mode hemat data, pemulihan sesi terakhir, Picture-in-Picture, Privacy Shield, dan kontrol media notification Android yang opt-in.
- Bagikan detail episode melalui clipboard.
- Tautan unduhan dapat dibuka di browser atau disalin untuk ADM/downloader lain.
- UI responsif untuk layar kecil dan proxy poster khusus Flutter Web untuk sumber yang terkena CORS.

## Kusonime: download batch

Kusonime menyediakan katalog terbaru, pencarian dan detail batch, bukan streaming.
Alurnya: pilih seri → pilih kualitas/host → browser unduhan → konfirmasi di
Download Manager. Seri bisa disimpan di Koleksi tanpa membuka episode.
Kualitas yang tidak dicantumkan sumber ditampilkan sebagai belum diketahui.
Untuk URL tanpa ekstensi, pilih format arsip jika diketahui; jika tidak, file
disimpan sebagai `.bin` dan dapat diganti ekstensinya sesuai format asli.
Arsip dibuka dengan aplikasi ekstraksi di perangkat, tidak diputar atau diekstrak
otomatis. Dukungan host tetap bergantung pada redirect, login dan mekanisme host;
salin link tersedia sebagai alternatif. Kategori/genre/season Kusonime belum
diaktifkan. Tidak ada perubahan batas request API.

## Platform

- Android adalah target utama dan mendukung pemutaran native/WebView di dalam aplikasi.
- Flutter Web dapat dijalankan untuk pengembangan, tetapi pemutaran atau gambar dari server tertentu tetap dapat dibatasi oleh CORS dan kebijakan embed milik server sumber.
- Folder platform Flutter lain tersedia dari scaffold proyek, tetapi belum menjadi target pengujian utama.

## Teknologi

- Flutter dan Dart
- `http` untuk REST API
- `video_player` dan `chewie` untuk stream native
- `webview_flutter` untuk halaman/embed video
- `shared_preferences` untuk data lokal
- `cached_network_image` untuk cache poster
- `background_downloader` untuk antrean dan perpustakaan media offline Android

## Persyaratan

- Flutter yang membawa Dart **3.10.4 atau lebih baru** dalam rentang SDK proyek
- Android SDK dan Java 17 untuk build Android
- Chrome untuk menjalankan target Web

Periksa instalasi:

```powershell
flutter doctor
flutter --version
```

## Menjalankan proyek

```powershell
git clone https://github.com/IR2816/Anime-Viewer.git
cd Anime-Viewer
flutter pub get
flutter run
```

Pilih perangkat secara eksplisit bila diperlukan:

```powershell
flutter devices
flutter run -d chrome
```

## Build APK

```powershell
flutter clean
flutter pub get
flutter build apk --release
```

Hasil build berada di:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Build tetap memakai debug signing jika `android/key.properties` tidak tersedia agar pengujian lokal dan CI tetap berjalan. Distribusi resmi wajib menggunakan keystore release milik sendiri.

### Menyiapkan release signing

Jalankan `keytool` secara interaktif agar password tidak masuk shell history:

```powershell
cd android
keytool -genkeypair -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
Copy-Item key.properties.example key.properties
```

Isi password yang diminta ke `android/key.properties`. File `key.properties`, `*.jks`, dan `*.keystore` sudah di-ignore dan tidak boleh di-commit. Simpan salinan keystore serta password di tempat aman; kehilangan keystore dapat membuat pembaruan aplikasi tidak dapat ditandatangani dengan identitas yang sama.

## Struktur proyek

```text
lib/
├── main.dart                  # Inisialisasi aplikasi dan storage
├── models/                    # Model anime, episode, stream, dan riwayat
├── screens/                   # Beranda, eksplor, detail, player, dan library
├── services/
│   ├── anime_api_service.dart # Seluruh akses API, cache, dan rate limiter
│   └── storage_service.dart   # Seluruh penyimpanan lokal
├── theme/                     # Tema dark AnimeTube
├── utils/                     # Helper URL/proxy gambar
└── widgets/                   # Komponen UI reusable
```

Dokumen konteks pengembangan, panduan agen, dan log update disimpan lokal serta tidak disertakan dalam source publik. README ini menjadi panduan publik; dokumen lisensi dan atribusi tetap disertakan.

## Arsitektur dan aturan penting

- Widget dan screen tidak boleh memanggil REST API secara langsung; semua jaringan melalui `AnimeApiService`.
- Widget dan screen tidak boleh memakai `SharedPreferences` secara langsung; semua data lokal melalui `StorageService`.
- Identitas data selalu berupa kombinasi **provider + ID**. ID dari provider berbeda tidak boleh dianggap sebagai item yang sama.
- Aplikasi hanya mengaktifkan sumber yang memiliki rantai Home/Search/Detail/Episode yang dapat dinormalisasi. Provider 18+ hanya dapat dipilih manual, dilabeli dengan jelas, dan membutuhkan konfirmasi usia pada pemilihan pertama.
- Jangan mengubah base URL, endpoint, batas 45 request/60 detik, atau TTL cache lima menit tanpa verifikasi API.
- Jangan melakukan prefetch semua link download. URL server di-resolve hanya ketika dipilih pengguna.
- Respons `429` mengaktifkan cooldown sesuai `Retry-After`, sedangkan refresh manual URL yang sama dibatasi minimal lima detik.

## Data yang disimpan lokal

AnimeTube tidak memiliki akun atau sinkronisasi cloud. Berikut data yang disimpan pada perangkat:

- provider terakhir yang dipilih;
- Koleksi dan Tonton Nanti;
- Like episode;
- riwayat pencarian;
- riwayat dan progress tontonan;
- status bahwa peringatan rate limit sudah dibaca.
- status pengakuan usia untuk provider konten dewasa.
- folder koleksi, antrean putar, bookmark waktu, marker OP/recap/ED, serta preferensi player/download;
- badge episode baru tanpa polling, statistik lokal, dock lanjut nonton, dan urutan Beranda;
- impor subtitle SRT/VTT Android serta mode aksesibilitas;
- route detail/player terakhir selama maksimal tujuh hari;
- metadata/path lokal Download Manager—file videonya tetap berada di `Download/AnimeTube` dan tidak masuk backup.

Menghapus data aplikasi akan menghapus seluruh data lokal tersebut.

Untuk memindahkan data, buka tab **Anda → Cadangkan & Pulihkan**. Pada Android, simpan/pilih file `.animetube-backup`; clipboard JSON tetap tersedia sebagai fallback lintas-platform. Backup tidak berisi password, credential, cache API, URL stream, atau file video.

## Pemeriksaan sebelum commit

```powershell
dart format lib test
dart analyze
flutter test
flutter build apk --release
```

GitHub Actions menjalankan format check, analyze, test, dan debug APK build pada setiap push atau pull request ke `main`. APK debug tersedia sebagai artifact selama tujuh hari dan tidak dimasukkan ke source Git. Dependabot memeriksa dependency Pub setiap minggu dan GitHub Actions setiap bulan.

## Troubleshooting

### Versi Dart tidak cocok

Gunakan Flutter yang menyediakan Dart sesuai constraint pada `pubspec.yaml`. Periksa dengan `flutter --version`, lalu jalankan kembali `flutter pub get`.

### Poster gagal muncul di Chrome

Sebagian host poster tidak mengirim header CORS. AnimeTube memakai proxy gambar hanya pada Web untuk host yang diketahui bermasalah. Android menggunakan URL gambar asli dan tidak tunduk pada CORS browser.

### Video Web membuka atau gagal dimuat

Server streaming dapat melarang iframe, CORS, atau embed lintas origin. Coba server lain. Kondisi ini berasal dari kebijakan server sumber dan tidak selalu dapat diperbaiki dari Flutter Web; Android adalah target yang disarankan.

### Gradle/R8 atau cache Kotlin terkunci

Tutup build lain yang masih berjalan, lalu jalankan:

```powershell
flutter clean
flutter pub get
flutter build apk --release
```

## API dan kontak penyedia

API: `https://www.sankavollerei.web.id`

Jika terkena ban atau membutuhkan whitelist, hubungi penyedia API:

- Telegram: [@OnlySankaaa](https://t.me/OnlySankaaa)
- Kontak: [sankavollerei.web.id/about](https://www.sankavollerei.web.id/about)

Gunakan API dengan bijak. Hindari spam, automation agresif, dan refresh berulang yang dapat mengganggu pengguna lain.

## Catatan legal

### Integrasi UI, penyimpanan, dan player (v1.24)

- [Flutter Animations](https://github.com/flutter/packages/tree/main/packages/animations):
  transisi halaman, dengan dukungan kurangi animasi.
- [Cached Network Image / Baseflow](https://github.com/Baseflow/flutter_cached_network_image):
  cache poster yang sudah digunakan, kini dengan batas ukuran decode gambar.
- [Flutter Sticky Header / Romain Rastel](https://github.com/letsar/flutter_sticky_header):
  kelompok tanggal di Download Manager. Progres diperbarui per kartu.
- [Drift / Simon Binder dan kontributor](https://github.com/simolus3/drift):
  cache detail seri SQLite lokal dengan migrasi satu kali. Ini tahap pertama;
  riwayat, koleksi, dan bookmark belum dipindahkan ke database baru.
- [media_kit](https://github.com/media-kit/media-kit), Hitesh Kumar Saini dan
  kontributor, dengan adapter `video_player_media_kit` oleh Abdelaziz Mahdy:
  pilihan backend Android eksperimental di **Setelan → Pemutaran**.
  Default tetap player lama; perubahan membutuhkan tutup penuh/buka ulang.
  Player iframe tidak diganti. Backend native menambah ukuran APK dan perlu
  uji codec, seek, fullscreen, subtitle, dan PiP di perangkat.

Lisensi package tersedia di **Setelan → Lisensi open source**. Binary player
Android berasal dari [build libmpv upstream](https://github.com/media-kit/libmpv-android-video-build),
varian `default`; bukan varian `encoders-gpl`. Integrasi tidak menyiratkan
afiliasi atau endorsement oleh pembuat proyek-proyek tersebut.

Toolchain yang diuji: **Flutter 3.47.4 / Dart 3.13.3**. Optimasi ini tidak menambah
polling/prefetch API katalog dan tidak mengubah limiter. Klaim FPS atau playback
lebih lancar harus berdasarkan pengujian perangkat, bukan sekadar penambahan library.

### Kredit mesin download Android

Core download Android diadaptasi dari **[AB Download Manager](https://github.com/amir1376/ab-download-manager)**
oleh **amir1376 dan para kontributor**, berlisensi Apache License 2.0.
Sumber yang digunakan tersedia di `third_party/ab_download_manager`, beserta
lisensi dan catatan adaptasi. Kredit juga tersedia di **Setelan → Kredit Download Manager**.
AnimeTube bukan produk resmi atau afiliasi AB Download Manager.

Integrasi membutuhkan Android 8+. Unduhan baru memakai core AB; package lama
dipertahankan untuk kompatibilitas record, file, izin dan platform non-Android.
Unduhan parsial mesin lama tidak diklaim kompatibel: pemindahan memerlukan
konfirmasi mulai ulang. File selesai tidak dihapus oleh migrasi.

Core telah diuji pause/resume menggunakan server lokal. Foreground service,
notifikasi, scoped storage dan provider nyata tetap perlu uji perangkat Android.
Fitur AB desktop seperti scheduler, ekstensi browser, dan seluruh opsi multi-koneksi
tidak otomatis tersedia. Setelah proses aplikasi dimatikan, unduhan dipulihkan
dalam keadaan dijeda dan dilanjutkan lewat tindakan pengguna.

AnimeTube hanya bertindak sebagai klien untuk data dan tautan yang diberikan pihak ketiga. Hak cipta konten, poster, dan media tetap dimiliki oleh pemiliknya masing-masing. Pengguna bertanggung jawab mematuhi hukum dan ketentuan layanan yang berlaku di wilayahnya.
