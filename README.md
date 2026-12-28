<div align="center">

<img src="assets/images/Icon.jpg" alt="AnimeTube Logo" width="112" />

# AnimeTube

**Klien Flutter modern untuk menjelajahi, melacak, menonton, dan mengunduh anime dari 13 provider dalam satu aplikasi.**

![Flutter](https://img.shields.io/badge/Flutter-3.47%2B-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%3E%3D3.10.4-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Web-3DDC84?logo=android&logoColor=white)
![Version](https://img.shields.io/badge/Version-1.24.0%2B35-FF4D6D)

</div>

---

AnimeTube menggunakan antarmuka gelap bergaya editorial dengan aksen coral solid, navigasi cepat, dan tata letak berbasis poster. Seluruh data katalog serta tautan streaming diperoleh melalui REST API pihak ketiga — proyek ini **bukan** backend maupun scraper, dan tidak menyimpan akun atau data pengguna di cloud.

> [!WARNING]
> API publik memiliki batas resmi **30 request per menit** (3 peringatan sebelum **ban permanen**). AnimeTube menerapkan pelindung internal **26 request per 60 detik**, antrean FIFO maksimal 2 request aktif, deduplikasi request in-flight, cache TTL 5 menit, dan cooldown otomatis saat HTTP `429`. Jangan menghapus atau melewati mekanisme ini.

## Daftar Isi

- [Fitur Utama](#fitur-utama)
- [Daftar Provider](#daftar-provider)
- [Download Batch & Browser Aman](#download-batch--browser-aman)
- [Integrasi Informasi MyAnimeList (Jikan)](#integrasi-informasi-myanimelist-jikan)
- [Menjalankan Proyek](#menjalankan-proyek)
- [Build APK & Release Signing](#build-apk--release-signing)
- [Struktur Proyek](#struktur-proyek)
- [Arsitektur & Penyimpanan Lokal](#arsitektur--penyimpanan-lokal)
- [Troubleshooting](#troubleshooting)
- [API & Kontak Penyedia](#api--kontak-penyedia)
- [Kredit & Catatan Legal](#kredit--catatan-legal)

## Fitur Utama

### Penjelajahan & Pencarian
- **Beranda editorial responsif** dengan banner sorotan, filter kategori, shelf **Lanjutkan Menonton**, dan shelf **Pilihan Minggu Ini** dengan aksen peringkat 1–3.
- **13 provider yang dapat dipilih** melalui bottom sheet yang dapat dicari, dikelompokkan berdasarkan jenis konten, dan menampilkan kemampuan tiap sumber.
- **Pencarian terkait instan (0 request API saat mengetik)** yang menggabungkan riwayat pencarian, Koleksi, Tonton Nanti, Riwayat, file offline, dan kata kunci populer dengan pemeringkatan relevansi serta highlight kata kunci.
- Kartu aksi cepat **`Cari langsung`** dan tombol pintas **`Info MAL`** sehingga pengguna tidak harus memilih mode terlebih dahulu.
- Tab **Eksplor** dengan Kategori, Genre, dan Jadwal Rilis mingguan yang dimuat secara lazy sesuai kebutuhan.

### Pemutaran & Tracking Lokal
- **Pemutar di dalam aplikasi** menggunakan native player (`video_player` + `chewie`, dengan opsi backend eksperimental `media_kit` di Android) dan WebView embed untuk server iframe.
- **Smart resume** yang menyimpan progress otomatis setiap ~5 detik, mengabaikan 30 detik awal, dan melanjutkan posisi terakhir pada stream native.
- **Sleep timer**, **kunci sentuhan player**, **autoplay episode berikutnya** dengan countdown, **Skip OP/Recap/ED** lokal per seri, serta **impor subtitle SRT/VTT** Android.
- **Koleksi, Tonton Nanti, Folder Koleksi, Antrean Putar, Like, Bookmark waktu, dan status manual** (`Sedang ditonton`, `Selesai`, `Ditunda`, `Berhenti`) yang seluruhnya tersimpan lokal.
- **Backup & Restore lokal** melalui file `.animetube-backup` (Android) atau salin/tempel JSON, lengkap dengan pengingat backup berkala.

### Performa, Privasi & Aksesibilitas
- **Optimasi koneksi API**: batas aman 26 req/60 detik, antrean FIFO (maks 2 request aktif), deduplikasi in-flight, pembatalan koneksi via `AbortableRequest` saat timeout, batas ukuran cache memori, dan dukungan fallback cache/snapshot detail saat offline.
- **Perpustakaan offline** & **Pusat Penyimpanan** untuk melihat ukuran data lokal/video dan menghapus file pilihan dengan aman.
- **Mode hemat data**, **Picture-in-Picture**, **Privacy Shield** (`FLAG_SECURE`), **kontrol media notification opt-in**, **kontras tinggi**, **pengurangan animasi**, dan target sentuh ramah aksesibilitas.

## Daftar Provider

| Provider | Kategori | Kemampuan Utama |
| --- | --- | --- |
| **Otakudesu** | Rekomendasi | Streaming, Pencarian, Jadwal, Genre, Server |
| **Samehadaku** | Rekomendasi | Streaming, Pencarian, Jadwal, Genre, Movie |
| **Donghua** | Rekomendasi | Streaming, Pencarian, Jadwal, Genre, Pagination |
| **Animasu** | Anime | Streaming, Pencarian, Jadwal, Genre |
| **Anoboy** | Anime | Streaming, Pencarian, Daftar A–Z, Genre |
| **Oploverz** | Anime | Streaming, Pencarian, Jadwal |
| **Anime Indo** | Anime | Streaming, Pencarian, Populer, Movie, Genre |
| **Animekuindo** | Anime | Streaming, Pencarian, Jadwal, Top Rating, Genre |
| **Donghub** | Donghua | Streaming, Pencarian, Populer, Movie, Jadwal |
| **Animekompi** | Campuran | Streaming, Anime/Donghua/Tokusatsu/Live Action, Genre |
| **Winbu** | Campuran | Streaming, Anime & Donghua, Jadwal, Genre |
| **Nekopoi (18+)** | Dewasa (Opsional) | Membutuhkan konfirmasi usia 18+ sebelum diaktifkan |
| **Kusonime** | Download Batch | Katalog, Pencarian, Detail & Link Batch (non-streaming) |

> **Catatan:** Kuramanime (`kura`) saat ini ditandai error oleh penyedia API sehingga dinonaktifkan dari pilihan pengguna. Identitas setiap item selalu menggunakan kombinasi **provider + ID** agar data antar sumber tidak pernah tercampur.

## Download Batch & Browser Aman

- **Download Manager persisten (Android 8+)** dengan core adaptasi **AB Download Manager** untuk antrean FIFO, pause/resume/retry, batas concurrency/ruang kosong, filter status, dan pemutaran file `content://` langsung di aplikasi.
- **Browser Aman AnimeTube (`InAppBrowserScreen`)**:
  - **Ad Shield & Anti-Malware**: memblokir domain iklan/pop-up umum serta ekstensi file berisiko malware (`.apk`, `.xapk`, `.apks`, `.exe`, `.msi`, `.bat`, `.cmd`, `.scr`, `.sh`, `.jar`, `.dmg`, `.pkg`, `.deb`, `.rpm`, `.vbs`, `.ps1`, `.hta`).
  - **Indikator keamanan HTTPS/HTTP** beserta hostname aktif dan tombol navigasi **Kembali / Maju**.
  - **Aman terhadap halaman shortlink**: grabber otomatis hanya memicu dialog konfirmasi untuk pola URL file/unduhan nyata (bukan teks tombol semata), tidak pernah mengunduh diam-diam, dan selalu memvalidasi MIME pasca-unduh agar respons halaman HTML tidak dianggap file video/arsip.
- **Kebebasan memilih browser**: setiap kartu host batch dan AppBar browser terintegrasi menyediakan tombol cepat **`Buka di browser pilihan`** (eksternal) dan **`Salin link host`** (misalnya untuk ADM).
- File batch yang tidak memiliki ekstensi jelas disimpan sebagai `.bin` dan tidak ditebak sebagai `.mp4`. Arsip dibuka menggunakan aplikasi ekstraksi di perangkat (tidak diekstrak otomatis).

## Integrasi Informasi MyAnimeList (Jikan)

AnimeTube memisahkan sumber streaming dari sumber informasi anime. **Jikan REST API v4** (`https://api.jikan.moe/v4`) digunakan **secara on-demand** khusus untuk menampilkan:
- metadata resmi MyAnimeList (skor, peringkat, popularitas, studio, status, jumlah episode),
- sinopsis lengkap & trailer resmi YouTube,
- daftar karakter & pengisi suara Jepang (*seiyuu*),
- daftar lagu opening & ending.

Request Jikan memiliki cache independen 30 menit, deduplikasi in-flight, antrean FIFO maksimal 2 request aktif, pembatalan koneksi saat timeout, dan cooldown otomatis saat HTTP `429`.

## Platform

- **Android** (target utama, min API 26 untuk mesin download AB): mendukung pemutaran native/WebView, Download Manager persisten, PiP, subtitle lokal, dan scoped storage `Download/AnimeTube`.
- **Flutter Web**: dapat dijalankan untuk pengembangan dan browsing, tetapi sebagian poster atau iframe streaming dapat dibatasi oleh kebijakan CORS/embed dari server sumber.

## Persyaratan

- Flutter yang membawa Dart **`>=3.10.4 <4.0.0`** (CI/pengujian menggunakan Flutter 3.47.4 / Dart 3.13.3)
- Android SDK & Java 17 untuk build Android
- Chrome untuk menjalankan target Web

```powershell
flutter doctor
flutter --version
```

## Menjalankan Proyek

```powershell
git clone https://github.com/IR2816/Anime-Viewer.git
cd Anime-Viewer
flutter pub get
flutter run
```

Untuk memilih perangkat tertentu (misalnya Chrome):

```powershell
flutter devices
flutter run -d chrome
```

## Build APK & Release Signing

```powershell
flutter clean
flutter pub get
flutter build apk --release
```

Hasil build berada di `build/app/outputs/flutter-apk/app-release.apk`.

Jika `android/key.properties` belum tersedia, build akan memakai debug signing untuk kebutuhan pengujian lokal/CI. Untuk distribusi resmi, siapkan keystore milik sendiri:

```powershell
cd android
keytool -genkeypair -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
Copy-Item key.properties.example key.properties
```

> File `android/key.properties`, `android/local.properties`, `*.jks`, `*.keystore`, dan `.env*` sudah masuk `.gitignore` dan **tidak boleh** di-commit.

## Struktur Proyek

```text
lib/
├── main.dart                  # Inisialisasi aplikasi, storage, dan tema
├── models/                    # Model anime, provider, batch, status, dan Jikan
├── screens/                   # Beranda, eksplor, cari, detail, player, browser, download, setelan
├── services/
│   ├── anime_api_service.dart # Satu-satunya gateway API, Jikan, cache, limiter, & downloader
│   ├── api_request_queue.dart # Antrean FIFO untuk membatasi request paralel
│   ├── ab_download_service.dart # Bridge ke core AB Download Manager Android
│   ├── storage_service.dart   # Penyimpanan lokal (SharedPreferences + cache snapshot Drift)
│   └── ...                    # PiP, backup file, subtitle, backend player
├── theme/                     # Token warna, tipografi, dan transisi halaman
├── utils/                     # Ad Shield/anti-malware, proxy gambar, urutan episode, diagnostik
└── widgets/                   # Kartu anime, shelf, filter, modal Jikan, batch view, navigasi
```

## Arsitektur & Penyimpanan Lokal

- Widget/screen hanya mengakses jaringan melalui `AnimeApiService` dan penyimpanan lokal melalui `StorageService`.
- Semua data lokal (Koleksi, Tonton Nanti, Riwayat, Bookmark, Like, Folder, Antrean, Preferensi, serta path publik unduhan) tersimpan **hanya di perangkat**.
- Snapshot detail seri (maksimal 30 seri) disimpan melalui **Drift (SQLite)** agar dapat dibaca saat offline tanpa menambah request API.
- Backup/Restore melalui tab **Anda → Cadangkan & Pulihkan** tidak menyertakan credential, cache API, URL stream, timestamp limiter, maupun file video.

### Pemeriksaan Sebelum Commit

```powershell
dart format lib test
dart analyze
flutter test
flutter build apk --release
```

GitHub Actions menjalankan format check, analyze, test, dan debug APK build pada setiap push/PR ke `main`.

## Troubleshooting

- **Poster gagal muncul di Chrome:** sebagian host tidak mengirim header CORS. Aplikasi memakai proxy khusus hanya pada target Web; Android memuat gambar langsung.
- **Video Web gagal dimuat:** kebijakan embed/CORS berasal dari server sumber. Coba server lain atau gunakan aplikasi Android.
- **Cache Gradle/Kotlin terkunci:** tutup proses build lain lalu jalankan `flutter clean && flutter pub get && flutter build apk --release`.
- **Terkena limit `429`:** tunggu countdown cooldown selesai; hindari refresh berulang dalam waktu singkat.

## API & Kontak Penyedia

- **API Katalog & Streaming:** `https://www.sankavollerei.web.id`
- **API Informasi Anime:** `https://api.jikan.moe/v4` (MyAnimeList)

Jika terkena ban atau membutuhkan whitelist pada API katalog:
- Telegram: [@OnlySankaaa](https://t.me/OnlySankaaa)
- Kontak: [sankavollerei.web.id/about](https://www.sankavollerei.web.id/about)

## Kredit & Catatan Legal

### Mesin Download Android
Core download Android diadaptasi dari **[AB Download Manager](https://github.com/amir1376/ab-download-manager)** oleh **amir1376 dan para kontributor** (Apache License 2.0). Sumber, lisensi, dan catatan adaptasi tersedia di `third_party/ab_download_manager` serta **Setelan → Kredit Download Manager**. AnimeTube bukan produk resmi maupun afiliasi AB Download Manager.

### Library Open Source Utama
- [Flutter Animations](https://github.com/flutter/packages/tree/main/packages/animations) — transisi halaman dengan dukungan kurangi animasi.
- [Cached Network Image](https://github.com/Baseflow/flutter_cached_network_image) — cache poster dengan batas ukuran decode gambar berbasis DPR.
- [Flutter Sticky Header](https://github.com/letsar/flutter_sticky_header) — pengelompokan tanggal di Download Manager.
- [Drift](https://github.com/simolus3/drift) — cache snapshot detail seri SQLite lokal.
- [media_kit](https://github.com/media-kit/media-kit) & `video_player_media_kit` — backend pemutar Android opsional/eksperimental (binary `default`, bukan `encoders-gpl`).
- [background_downloader](https://pub.dev/packages/background_downloader) — kompatibilitas record lama, izin, publikasi scoped storage, dan platform non-Android.

Seluruh lisensi package dapat dilihat langsung di **Setelan → Lisensi open source**.

---

*AnimeTube hanya bertindak sebagai klien untuk data dan tautan pihak ketiga. Seluruh hak cipta konten, poster, dan media dimiliki oleh pemiliknya masing-masing. Pengguna bertanggung jawab mematuhi hukum dan ketentuan layanan yang berlaku di wilayahnya.*
