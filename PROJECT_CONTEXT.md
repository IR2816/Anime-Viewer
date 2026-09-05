# Konteks Proyek: AnimeTube

## Update v1.22.0 (2026-09-05)

- Koleksi memakai daftar sliver lazy dengan pencarian lokal, filter provider,
  episode baru, dan urutan A–Z. Folder dapat diakses walaupun subscription kosong.
- Swipe dalam folder hanya menghapus keanggotaan folder; Undo tidak boleh
  mengubah subscription utama. Penghapusan folder meminta konfirmasi.
- Undo status episode massal hanya memulihkan ID episode yang terkena aksi.
- Bookmark meneruskan startPosition eksplisit ke WatchScreen, mengungguli smart
  resume. Kemampuan seek tetap bergantung pada akses timeline provider.
- Impor subtitle mengganti kontrol Chewie sambil mempertahankan controller
  video, posisi, dan status putar. Hanya server native yang menerima impor.
- Glass menjadi opaque dan bergaris lebih jelas dalam mode kontras tinggi;
  reduce motion juga menonaktifkan blur. Poster kosong memakai placeholder
  langsung tanpa permintaan gambar.

## Update v1.21.0 (2026-09-03)

- Tracking lokal kini mencakup bookmark posisi per episode, statistik waktu
  tonton, undo untuk perubahan status seluruh seri, serta badge episode baru.
  Badge dihitung hanya ketika snapshot detail yang memang dimuat pengguna
  berubah; fitur ini tidak melakukan polling atau request tambahan.
- Beranda membaca urutan lokal untuk Lanjut Nonton, Pilihan Minggu Ini, dan
  Rilis Terbaru. Tab Anda menyediakan editor drag-and-drop. Root aplikasi juga
  menampilkan dock lanjut nonton dari riwayat terbaru; dock melanjutkan progress
  lokal tetapi provider dapat memuat ulang stream.
- Player native mendukung bookmark waktu, marker rentang recap selain OP/ED,
  dan impor subtitle SRT/VTT lewat document picker Android. Ukuran, delay, dan
  opacity subtitle disimpan melalui `StorageService`; subtitle tidak diunggah.
- Preferensi aksesibilitas baru: kontras tinggi, pengurangan animasi, dan target
  sentuh besar. Schema penyimpanan naik ke versi 3.
- Koleksi menampilkan episode baru dan mendukung swipe hapus + Urungkan.
  Penjadwalan berbasis kondisi tetap memakai `requiresWiFi`; plugin saat ini
  tidak menjamin jadwal jam/charging sehingga UI tidak memalsukan opsi itu.

## Update v1.20.0 (2026-09-02)

- Header utama AnimeTube sekarang konsisten pada keempat tab, termasuk Profil,
  sehingga tab terakhir tidak lagi terlihat terpotong dari identitas aplikasi.
- Smart resume memulai ulang progress di bawah 30 detik, tidak melanjutkan
  episode yang sudah selesai, dan menandai selesai jika sudah melewati 75%
  dengan sisa maksimal dua menit. Perhitungan hanya memakai timeline lokal.
- Detail episode memiliki sleep timer 15/30/60 menit atau berhenti setelah
  episode berakhir. Timer menjeda native player dan mencoba menjeda elemen
  video WebView yang dapat diakses; iframe lintas-origin tetap best-effort.
- Player inline memiliki kunci sentuhan untuk mencegah seek/tap tidak sengaja.
  Detail seri dapat menandai semua episode, menandai sampai episode tertentu,
  atau mereset progress seri melalui satu write `StorageService`.
- Filter riwayat diperjelas menjadi `Lanjut Nonton`. Semua fitur QoL ini tidak
  melakukan polling, prefetch, atau request API tambahan.

## Update v1.19.2 (2026-09-02)

- Detail seri memperbarui daftar setelah kembali dari player. Setiap episode
  menampilkan centang dan `Selesai ditonton`, atau ikon jam beserta
  `Lanjut mm:ss` dan persentase untuk tontonan yang belum selesai.
- Detail episode sengaja tidak menampilkan menit progress: episode selesai
  memakai centang, sedangkan episode yang pernah dibuka tetapi belum selesai
  hanya memakai ikon jam dengan tooltip aksesibel.
- Pembuatan history nol detik ditunggu sebelum layar player selesai loading dan
  penyelesaian playback memicu refresh visual. Semuanya memakai penyimpanan
  lokal dan tidak menambah request API.

## Update v1.19.1 (2026-09-01)

- Progress player native disimpan lokal setiap sekitar lima detik dan dipaksa
  masuk antrean penyimpanan saat aplikasi menjadi inactive/background, layar
  tonton ditutup, atau episode selesai. Write diserialisasi agar callback yang
  berdekatan tidak mengembalikan progress ke posisi lama.
- Player WebView mengirim posisi dan durasi secara best-effort dari elemen
  `<video>` yang dapat diakses, termasuk saat pause dan pagehide. Iframe
  lintas-origin tetap tidak dapat dibaca; aplikasi menyimpan status
  `Sudah dibuka` tanpa mengarang waktu tontonan.
- Daftar episode seri kini menampilkan `Lanjut mm:ss`, persentase, atau
  `Selesai ditonton`, sedangkan riwayat nol detik dibedakan sebagai
  `Sudah dibuka`. Semua progress tetap lokal dan tidak menambah request API.

## Update v1.19.0 (2026-09-01)

- Download Manager menjadi perpustakaan offline: filter `Offline` menampilkan
  file valid beserta estimasi total ukuran, pencarian global ikut menemukan
  video offline, dan URI `content://` Android diputar langsung di player native
  tanpa request API. Path lama/non-content tetap memakai pembuka file sistem.
- Downloader menerapkan holding queue native dengan 1-3 download bersamaan,
  maksimal satu koneksi aktif per host, serta pemeriksaan sisa ruang minimum
  128-4096 MB. Kebijakan dibaca dari `StorageService` dan dapat diterapkan ulang
  tanpa memanggil API anime. Pengguna dapat menghapus manual semua download
  episode selesai atau mengaktifkan auto-delete opt-in pada progress 90%.
- Mode hemat data memilih kualitas terendah saat kualitas default masih Auto dan
  mengurangi cache gambar memori. Ukuran/bitrate yang tidak diberikan server
  tidak boleh dipalsukan; aplikasi hanya menampilkan ukuran yang benar-benar
  dilaporkan downloader.
- Detail/player terakhir disimpan maksimal tujuh hari. Peluncuran berikutnya
  menawarkan Lanjutkan/Nanti/Hapus sebelum membuka route sehingga tidak ada
  request tersembunyi. Progress player tetap berasal dari riwayat lokal.
- Backup dapat diekspor/impor sebagai `.animetube-backup` melalui Android
  document picker atau tetap melalui clipboard. Bridge membatasi file 8 MB,
  tidak memakai server, dan restore tetap melewati validator `StorageService`.
- Storage memiliki schema version 2 dan migrasi idempotent untuk provider,
  kualitas, concurrency, serta batas ruang. Upgrade APK tidak menghapus data
  lokal lama dan backup tetap memakai envelope kompatibel versi 1.
- Kontrol Putar/Jeda/Berikutnya pada notification/lock screen bersifat opt-in.
  Android meminta izin notification saat fitur benar-benar dipakai; penolakan
  izin tidak mengganggu player. Kontrol memakai channel platform yang sama
  dengan PiP dan hanya aktif untuk native player.
- `integration_test/local_reliability_test.dart` memverifikasi persistence dan
  native bridge tanpa request API. Jalankan pada device/emulator Android,
  jangan menambahkan integration test yang memanggil katalog publik otomatis.

## Update v1.18.0 (2026-08-31)

- Detail seri menampilkan tag metadata lengkap dan filter episode lokal untuk
  Semua, Belum, Berjalan, atau Selesai, pencarian judul/nomor, serta urutan
  lama/terbaru. Detail episode menampilkan provider, kualitas, server, status
  tonton, Like, Simpan, genre, nomor episode, dan tipe sebagai visual cue.
- Koleksi dapat dikelompokkan ke folder lokal melalui tekan lama pada kartu.
  Folder tidak mengubah status Simpan utama dan seluruh identitas tetap
  provider-aware. Pencarian lokal juga memeriksa Like, antrean, dan folder.
- Detail seri sukses disimpan sebagai snapshot lokal terbatas (30 seri,
  maksimal 300 episode per seri) dan dipakai saat jaringan gagal. Snapshot
  tidak memicu request tambahan dan bukan salinan video offline.
- Player native mendukung kecepatan 0.5x-2x, double-tap kiri/kanan untuk mundur
  atau maju 10 detik, gesture vertikal volume/kecerahan Android, marker Skip
  OP/ED lokal per seri, dan dialog countdown sebelum episode berikutnya.
  Gesture progress dan marker OP/ED hanya berlaku pada stream native; iframe
  lintas-origin tidak selalu memberi akses ke timeline.
- Preferensi lokal baru meliputi kualitas stream utama, download hanya Wi-Fi,
  jumlah retry download, countdown episode berikutnya, skala teks, dan Privacy
  Shield Android (`FLAG_SECURE`). Restore backup langsung menerapkan Privacy
  Shield; seluruh preferensi baru ikut backup, sedangkan file download tetap
  spesifik perangkat.
- Pengaturan kualitas/server hanya memengaruhi pemilihan dari data yang sudah
  tersedia. Resolusi `serverId` baru dilakukan saat benar-benar diperlukan,
  sehingga QoL ini tidak menambah polling atau prefetch API.

## Update v1.17.0 (2026-08-30)

- Kartu feed/rilisan terbaru tetap membuka episode secara langsung. Kartu yang
  berasal dari tab Koleksi memakai `openAsSavedSeries` dan membuka detail seri
  tanpa autoplay; video standalone tetap langsung ke player karena tidak
  mempunyai detail seri yang valid.
- State navigasi lokal sekarang menyimpan tab utama, tab Eksplor, kategori
  Beranda, jumlah item infinite-scroll yang sudah dibuka, dan posisi scroll per
  provider melalui `StorageService`. `MaterialApp` juga mempunyai restoration
  scope. Pemulihan state tidak melakukan request tambahan di luar request yang
  memang dibutuhkan layar ketika proses aplikasi dibuat ulang.
- Picture-in-Picture bersifat opt-in melalui tab Anda. `WatchScreen` memberi
  status player aktif ke `PictureInPictureService`; Android 8+ dapat masuk PiP
  otomatis ketika pengguna meninggalkan aplikasi atau secara manual lewat
  tombol Mini Player. Perangkat/platform yang tidak mendukung gagal dengan
  aman dan tidak mengubah playback normal.
- Activity Android memakai `alwaysRetainTaskState` agar berpindah aplikasi dan
  kembali melalui recent apps tidak mereset task Flutter ke halaman root.

## Update v1.16.0 (2026-08-30)

- Autoplay episode berikutnya aktif secara default dan tetap dapat dimatikan
  pengguna dari layar tonton maupun tab Anda.
- Player native mendeteksi akhir durasi, sedangkan player WebView memasang
  bridge lokal `AnimeTubePlayback` untuk elemen video yang dapat diakses.
  Embed lintas-origin yang menyembunyikan video di dalam iframe tetap dapat
  membatasi deteksi; tombol `Berikutnya` disediakan sebagai fallback.
- Saat sebuah episode seri selesai, episode numerik berikutnya diprioritaskan
  sebelum antrean lintas-seri. Perpindahan memakai data episode yang sudah
  termuat sehingga tidak menambah request API.
- Riwayat dapat dihapus per video dari kartu riwayat dan dipulihkan lewat aksi
  `Urungkan`. Operasi ini hanya menggunakan `StorageService`.
- Tab Anda memakai dashboard `Profil Lokal` berbasis Anime Glass dengan
  statistik riwayat, selesai ditonton, tonton nanti, dan antrean. Identitas
  akun/premium palsu dihapus karena aplikasi tidak memakai autentikasi.

## Tujuan

AnimeTube adalah klien Flutter lintas platform untuk menemukan anime, melihat detail dan episode, lalu membuka streaming dari sumber yang disediakan REST API. UI mengikuti pola YouTube dark mode: feed kartu video, shorts shelf, bottom navigation, koleksi, riwayat, serta menu tindakan. Proyek ini bukan server API atau scraper; jangan menambahkan scraping, unduhan media, atau endpoint baru tanpa instruksi eksplisit.

## Menjalankan dan memeriksa

SDK Dart minimum yang dipakai adalah `^3.10.4`, selaras dengan Flutter SDK lokal. Jalankan `flutter pub get`, `flutter run`, `dart format <file-yang-diubah>`, `dart analyze`, lalu `flutter test`. Jangan mengedit folder platform (`android`, `ios`, `web`, `windows`, `linux`, `macos`) kecuali tugas memang spesifik platform.

## Struktur dan alur

| Lokasi | Tanggung jawab |
| --- | --- |
| `lib/main.dart` | Inisialisasi `StorageService`, system UI, dan root `MaterialApp`. |
| `lib/theme/app_theme.dart` | Token visual AnimeTube dan theme dark. |
| `lib/models/anime_model.dart` | Model anime, detail, episode, stream, genre, dan riwayat. |
| `lib/models/anime_provider.dart` | Katalog sumber, template endpoint, capability, status selectable, dan fallback provider. |
| `lib/services/anime_api_service.dart` | Satu-satunya gateway API, cache, dan rate limit. |
| `lib/services/storage_service.dart` | Satu-satunya gateway `SharedPreferences`. |
| `lib/screens/` | Layar dan orkestrasi UI. |
| `lib/widgets/` | Komponen UI reusable. |
| `lib/utils/image_helper.dart` | Normalisasi/proxy URL poster. |

`main()` memasang penanganan error framework/async dan `ErrorWidget` ramah sebelum membuka `MainNavigationScreen`; error tetap dilaporkan ke console tetapi subtree yang gagal tidak boleh berubah menjadi layar abu-abu kosong. Empat tab pada `IndexedStack` adalah Beranda (`HomeScreen`), Eksplor (`ExploreScreen`), Koleksi (`SubscriptionsScreen`), dan Anda (`LibraryScreen`). Klik konten dari feed, pencarian, eksplor, spotlight, atau rekomendasi harus menuju episode/player: gunakan `directEpisodeId` bila tersedia; untuk item katalog yang hanya mempunyai ID seri, `AnimeDetailScreen(autoPlayFirstEpisode: true)` menyelesaikan detail lalu langsung membuka episode pertama pada daftar API. Item yang dibuka dari Koleksi/Tonton Nanti tetap memakai `AnimeDetailScreen` biasa agar pengguna dapat melihat seri.

`WatchScreen` memuat episode, mencatat riwayat, memilih server bila tersedia, dan memakai video player atau WebView di dalam aplikasi sesuai URL streaming. Detail dan episode selalu dirutekan melalui helper provider-aware pada `AnimeApiService`. Item feed episode membawa `directEpisodeId` untuk player serta tetap mempertahankan `animeId` seri; `WatchScreen` menerima `animeSlug` bila keduanya berbeda. Dengan begitu aksi Simpan menyimpan seri, kartu seri membuka detail dari Koleksi, dan shelf horizontal episode lain menggunakan daftar terpanjang dari respons episode atau detail seri. WebView memasang ad shield best-effort: domain iklan umum, pop-up lintas domain setelah player dimuat, `window.open`, target `_blank` eksternal, dan elemen iklan umum diblokir. Iklan same-origin atau iklan yang menyatu dalam media tidak selalu dapat dipisahkan tanpa merusak stream. Jika server menolak stream/embed, pengguna dapat mencoba server lain atau memuat ulang player; aplikasi tidak membuka tab browser secara otomatis. Untuk native player, posisi dan total durasi disimpan lokal setiap lima detik serta saat halaman ditutup; player melakukan seek ke posisi lokal terakhir dan Beranda menampilkan shelf "Lanjutkan Menonton" tanpa request API tambahan. WebView/iframe tidak selalu mengekspos posisi pemutaran, sehingga hanya tercatat sebagai belum mulai hingga server menyediakan stream native.

Tindakan episode tidak boleh menjadi notifikasi palsu: Like menyimpan status lokal dan menampilkan state aktif, Bagikan menyalin detail episode ke clipboard, serta Simpan menambah/menghapus seri dari Tonton Nanti dengan ID seri yang konsisten. Sheet Unduh bersifat scrollable; mengetuk server secara default membuka Browser In-App + Ad Shield (`InAppBrowserScreen`) agar pengguna dapat melewati shortlink dan menavigasi halaman filehost (Google Drive, Acefile, Sorafile, Pixeldrain, dll.), sedangkan menu sekundernya menyediakan opsi Download Langsung (Direct MP4), browser eksternal, dan salin URL. Memilih tautan server yang hanya memiliki `serverId` dapat melakukan satu request saat pengguna mengetuknya; jangan prefetch semua tautan unduhan.

Download Manager Android memakai `background_downloader` tetapi seluruh enqueue dan kontrol task tetap diekspos melalui `AnimeApiService`; screen tidak boleh membuat request media langsung. Alur download langsung diawali dialog konfirmasi AnimeTube yang menampilkan judul, kualitas, provider, dan lokasi simpan, dilanjutkan indikator pemrosesan serta dialog sukses dengan akses ke Download Manager. `AnimeApiService` adalah satu-satunya listener stream native downloader dan meneruskan event melalui stream broadcast; screen tidak boleh mendengarkan `FileDownloader().updates` langsung karena stream plugin hanya mendukung satu listener. `DownloadsScreen` memiliki ringkasan download aktif, kontrol massal Jeda/Lanjutkan, filter Semua/Aktif/Selesai/Masalah, validasi metadata rusak, pemulihan database lokal saat aplikasi kembali dari background, dan akses cepat dari `YtHeader`. Task disimpan persisten pada group `animetube_media`, mendukung progress langsung beserta ukuran/kecepatan/estimasi, notifikasi, pause/resume, cancel, dua kali retry otomatis, retry manual sebagai task baru untuk kegagalan final, dan buka file. Antrean aktif dengan kombinasi provider + episode + kualitas yang sama ditolak agar ketukan berulang tidak membuat duplikat. Semua filter dan ringkasan hanya membaca database lokal dan tidak memakai request API anime. Status HTTP selesai belum cukup untuk menyatakan video valid: respons MIME HTML/XHTML/JSON ditandai sebagai masalah, tidak boleh dipindahkan atau diputar, dan error validasinya disimpan lokal per task agar bertahan setelah restart. Setelah lolos validasi, file otomatis dipindahkan dari staging privat ke shared storage `Download/AnimeTube`; kegagalan pemindahan tidak boleh dibiarkan sebagai loading tanpa akhir dan harus menawarkan aksi Pindahkan ulang. Bila aplikasi dihentikan OS, pemindahan diselesaikan saat update background diproses pada peluncuran berikutnya. Path publik dan error validasi disimpan lokal melalui `StorageService`, tidak dimasukkan backup karena spesifik perangkat, serta dipakai oleh aksi Buka/Hapus. Android 9 dan lebih lama memakai izin write storage terbatas `maxSdkVersion=28`; Android modern memakai scoped storage. URL hanya diselesaikan setelah tindakan eksplisit pengguna. Download in-app tidak tersedia pada Flutter Web. Playlist `.m3u8` ditolak karena background downloader hanya akan menyimpan manifest, bukan merangkai segmen video; gunakan browser/downloader HLS. Tautan tanpa ekstensi lain dianggap `.mp4`; MIME kosong atau `application/octet-stream` tetap diterima untuk kompatibilitas filehost yang tidak mengirim tipe spesifik.

`InAppBrowserScreen` adalah browser terbatas untuk alur download dengan Ad Shield khusus. Browser memblokir hostname iklan terkenal dan elemen iklan umum, tetapi mempertahankan redirect HTTP(S), form, serta `window.open` yang sah dengan mengarahkannya ke tab WebView yang sama. JavaScript channel `AdmDownloadChannel` menangkap tautan dari anchor, tombol, atribut download, Google Drive `#uc-download-link`, form, dan `window.open`. Kandidat file seperti `.mp4`, `.mkv`, `export=download`, `confirm=`, `drive.google.com/uc`, dan `usercontent.google.com` memunculkan dialog dengan pilihan Download di AnimeTube atau Salin untuk ADM; teks tombol saja tidak boleh menjadikan halaman shortlink sebagai file. Navigasi otomatis/redirect hanya boleh memunculkan dialog setelah channel `AdmNavigationChannel` mencatat interaksi pengguna baru-baru ini. Tombol sticky Tangkap Unduhan menyediakan fallback manual. Halaman berbagi Pixeldrain `/u/{id}` dinormalisasi secara lokal menjadi endpoint `/api/file/{id}?download`, termasuk ketika tombol situs hanya memicu JavaScript dan tidak melakukan navigasi WebView. Enqueue dari browser membawa header `Referer` halaman aktif tanpa menambah request API anime. Sniffer bersifat best-effort: URL `blob:`, alur POST, atau tautan yang memerlukan cookie sesi dapat tetap membutuhkan browser/ADM eksternal.

Detail episode memakai badge provider/kualitas/server, judul dengan hierarki kuat, kartu seri yang tidak menampilkan jumlah episode `0`, tindakan horizontal yang aman di layar kecil, dan kartu "Tentang Episode" yang mengambil skor, status, sinopsis, serta genre dari `AnimeDetail`. Jika detail sudah selesai dimuat tetapi rekomendasi kosong, tampilkan empty state, bukan loading tanpa akhir.

Player menyimpan nama server pilihan terakhir per provider melalui `StorageService`. Inisialisasi controller memakai generation token: hasil async dari server lama wajib dibuang ketika URL berubah atau widget ditutup, dan controller native yang gagal/stale wajib di-dispose. Kegagalan main-frame WebView atau error native player dapat memicu percobaan server cadangan yang belum gagal; jangan melakukan probe/ping server di latar belakang. Autoplay episode berikutnya aktif secara default tetapi dapat dimatikan, hanya memakai daftar episode yang sudah dimuat, dan status selesai ditentukan pada progress minimal 90%. Konten tanpa `animeSlug` diperlakukan sebagai video standalone, bukan seri palsu. Fullscreen native mengunci `landscapeLeft/landscapeRight` melalui konfigurasi Chewie. WebView menyuntikkan `fullscreenBridgeScript` dan menerima event melalui channel `AnimeTubeFullscreen`; keluar fullscreen, mengganti controller, atau menutup widget wajib mengembalikan orientasi ke `portraitUp` agar halaman lain tidak tertinggal landscape.

Tracking pintar tetap lokal: detail seri menghitung jumlah episode selesai dari riwayat provider-aware, pengguna dapat menandai episode selesai/belum ditonton secara manual, dan status tersebut memakai kontrak `WatchHistoryItem` yang sama dengan progress player. Antrean Putar Berikutnya disimpan sebagai `AnimeItem` yang wajib memiliki `directEpisodeId`; identitasnya adalah provider + episode ID. Pengguna dapat menambah/menghapus dari Watch/Detail, mengubah urutan di tab Anda, dan autoplay memprioritaskan antrean sebelum episode seri berikutnya. Membaca atau mengubah tracking/antrean tidak boleh membuat request API.

## Provider dan kontrak data

Provider selectable: `otakudesu`, `samehadaku`, `donghua`, `animasu`, `anoboy`, `oploverz`, `stream`, `animekuindo`, `donghub`, `animekompi`, `winbu`, dan `nekopoi`. Sumber tersimpan pada `yt_selected_provider` dan selalu divalidasi melalui `AnimeProviders`; nilai lama/tidak dikenal kembali ke `otakudesu`. Semua `AnimeItem`, `AnimeDetail`, `EpisodeItem`, `EpisodeStreamData`, dan `WatchHistoryItem` membawa field `provider`; field itu wajib diteruskan antar-screen dan saat disimpan. `animeId` maupun `episodeId` hanya unik dalam provider-nya.

Nekopoi adalah provider opsional khusus konten dewasa. Provider ini hanya muncul saat dipilih manual, diberi label `18+`, dan pemilihan pertama membutuhkan pengakuan usia yang disimpan lokal melalui `StorageService`. Item feed/search tanpa `series_slug` yang diketahui merupakan episode atau video standalone ditandai `directEpisodeId`; kartu langsung membuka endpoint episode, sedangkan item yang mempunyai `series_slug` tetap membuka detail seri. Jika item lama/tidak terklasifikasi gagal dimuat melalui endpoint detail, `AnimeDetailScreen` otomatis beralih satu kali ke `WatchScreen` dengan slug yang sama; tidak ada retry loop. Server streaming dan grup download Nekopoi dinormalisasi secara terpisah agar tautan download tidak muncul sebagai pilihan player.

| Provider | Home | Detail | Episode |
| --- | --- | --- | --- |
| Otakudesu | `/anime/home` | `/anime/anime/{slug}` | `/anime/episode/{slug}` |
| Samehadaku | `/anime/samehadaku/home` | `/anime/samehadaku/anime/{id}` | `/anime/samehadaku/episode/{id}` |
| Donghua | `/anime/donghua/home/{page}` | `/anime/donghua/detail/{slug}` | `/anime/donghua/episode/{slug}` |
| Animasu | `/anime/animasu/home` | `/anime/animasu/detail/{slug}` | `/anime/animasu/episode/{slug}` |
| Anoboy | `/anime/anoboy/home` | `/anime/anoboy/anime/{slug}` | `/anime/anoboy/episode/{slug}` |
| Oploverz | `/anime/oploverz/home` | `/anime/oploverz/anime/{slug}` | `/anime/oploverz/episode/{slug}` |
| Anime Indo | `/anime/stream/latest/{page}` | `/anime/stream/anime/{slug}` | `/anime/stream/episode/{slug}` |
| Animekuindo | `/anime/animekuindo/home` | `/anime/animekuindo/detail/{slug}` | `/anime/animekuindo/episode/{slug}` |
| Donghub | `/anime/donghub/home` | `/anime/donghub/detail/{slug}` | `/anime/donghub/episode/{slug}` |
| Animekompi | `/anime/animekompi/home` | `/anime/animekompi/detail/{slug}` | `/anime/animekompi/episode/{slug}` |
| Winbu | `/anime/winbu/home` | `/anime/winbu/anime/{id}` | `/anime/winbu/episode/{id}` |
| Nekopoi (18+) | `/anime/nekopoi/home` | `/anime/nekopoi/detail/{slug}` | `/anime/nekopoi/episode/{slug}` |

Base URL saat ini adalah `https://www.sankavollerei.web.id`. Perubahan endpoint atau parser harus divalidasi terhadap respons API nyata.

## Aturan jaringan dan penyimpanan

`AnimeApiService` adalah singleton `ChangeNotifier`. Semua GET melewati `_fetchJson`: timeout 15 detik, cache memori TTL 5 menit, deduplikasi request in-flight berdasarkan URL, stale-cache fallback saat jaringan gagal, serta pelindung maksimal 45 request dalam jendela 60 detik. Timestamp limiter disimpan melalui `StorageService` agar restart aplikasi tidak mereset jendela. Ketika slot aman habis, request tetap berada di gate sebelum jaringan dan `MainNavigationScreen` menampilkan dialog non-dismissible dengan countdown sampai slot berikutnya tersedia; interaksi pengguna ditahan selama gate aktif. HTTP 429 memakai gate countdown berdasarkan `Retry-After` tanpa mengulang request gagal, dan refresh manual URL yang sama memiliki cooldown lima detik. Gunakan `forceRefresh: true` hanya untuk aksi refresh pengguna; jangan gunakan `http` langsung dari widget/screen.

Endpoint `/anime/schedule` saat ini mengirim `data` langsung sebagai list dengan key `anime_list`; parser tetap menerima format lama `data.scheduleList` dan `animeList`. Parser model wajib menormalisasi nested `Map`, melewati entry list yang rusak, serta meng-clamp angka progress/durasi lokal agar satu entry provider atau backup yang cacat tidak menggagalkan seluruh layar. Parser jadwal/genre wajib memvalidasi tipe envelope sebelum indexing agar perubahan API menghasilkan pesan ramah, bukan raw type exception. Error jadwal dan genre ditampilkan per-tab sehingga satu endpoint tidak mematikan endpoint lain.

Explore memiliki tab Kategori, Genre, dan Jadwal. Kategori provider didefinisikan terpusat melalui `AnimeProviders.browseCategoriesFor`, bukan di screen; endpoint baru hanya dipanggil setelah pengguna memilih kategori dan halaman lanjutan hanya dimuat lewat tombol eksplisit. Genre dan Jadwal benar-benar lazy: masing-masing baru melakukan request ketika tab tersebut dipilih dan capability tersedia pada `AnimeProviderConfig`. Genre/kategori berpagination menawarkan tombol muat halaman berikutnya, melakukan deduplikasi provider + ID, dan tidak prefetch. Tab yang tidak didukung menampilkan state informatif tanpa fallback ke domain lain. Parser generik menormalisasi envelope list/map dan tetap mempertahankan provider pada setiap item.

Kategori Nekopoi mencakup Semua Seri (`hentai-list`), Hentai Terbaru, JAV/3D Terbaru, 3D Hentai, dan JAV Cosplay. Respons nyata `hentai-list` mengirim seluruh katalog sekaligus sehingga kategori itu tidak boleh menawarkan pagination palsu. Respons kategori episode/JAV/3D wajib diberi label section saat dinormalisasi agar video standalone membawa `directEpisodeId` dan langsung membuka player. Kategori Winbu dibatasi pada rantai detail anime/donghua yang sudah didukung; jangan menampilkan Film/Series sebelum routing detail tipe tersebut tersedia.

Pencarian hanya mengirim request setelah pengguna menekan tombol cari/submit dan membutuhkan minimal dua karakter; perubahan teks hanya memfilter saran lokal dari riwayat serta daftar saran bawaan. Layar pencarian membuka picker sumber yang sama dengan Header/Profile, mencegah respons query lama menimpa query/provider terbaru, menghindari request ulang untuk hasil identik yang masih tampil, dan mendukung penghapusan riwayat per item. Jangan menambahkan pencarian API per-keystroke atau pencarian serentak ke seluruh provider karena boros rate limit.

Feed Beranda memakai infinite scroll hibrida. Sepuluh item dari respons yang sudah tersedia dibuka per batch tanpa request jaringan. Setelah seluruh batch lokal habis, hanya provider dengan `{page}` pada `homePathTemplate` atau `homePaginationPathTemplate` khusus yang boleh meminta halaman berikutnya, satu request pada satu waktu, tanpa prefetch dan tanpa `forceRefresh`. Nekopoi melanjutkan respons Home melalui `/anime/nekopoi/latest-hentai?page={page}` karena endpoint Home-nya sendiri tidak menerima halaman. Provider tanpa pagination Home berhenti secara lokal dan tidak boleh mengulang URL halaman pertama. Respons halaman baru wajib dideduplikasi dengan identitas provider + ID.

`StorageService` adalah singleton `ChangeNotifier`. Key yang dipakai mencakup schema version, koleksi, folder koleksi, riwayat (maksimal 50), bookmark waktu (maksimal 200), Watch Later, antrean, Like beserta metadata, provider aktif, riwayat pencarian (maksimal 20), pengakuan konten dewasa/rate limit, state navigasi/route terakhir, urutan Beranda, badge episode baru, preferensi player/subtitle/download/data saver/aksesibilitas/privasi/media notification, marker OP/recap/ED, snapshot detail, path download publik, dan error validasi per task. Identitas koleksi, Watch Later, antrean, riwayat, bookmark, folder, snapshot, marker, serta like harus merupakan kombinasi provider + ID. Like baru memakai format `provider::episodeId`; like lama tanpa prefix tetap dibaca sebagai Otakudesu agar preferensi lama aman.

Backup lokal memakai envelope `animetube-local-backup` versi 1 dan dapat disalin/dipulihkan melalui clipboard atau file `.animetube-backup` dari tab Anda. File Android dibaca/ditulis melalui document picker dengan batas 8 MB. Restore mengganti data lokal setelah konfirmasi, memvalidasi format/versi, membatasi panjang history/search/folder, dan tidak menyertakan credential, cache API, snapshot detail, file download, route sementara, maupun timestamp limiter.

Pada penggunaan pertama, `MainNavigationScreen` menampilkan dialog wajib tentang batas API 50 request per menit, risiko tiga peringatan sebelum ban permanen, serta tautan Telegram dan halaman kontak. Status "Saya Mengerti" disimpan agar dialog tidak berulang.

Pencarian lokal memeriksa Koleksi, Tonton Nanti, dan riwayat sebelum pengguna mengirim pencarian API. Statistik kesehatan provider hanya dibentuk dari request nyata pengguna dan tidak boleh menambah health-check jaringan. Statistik sesi, preferensi server, setting autoplay, metadata Like, dan laporan diagnostik harus tetap lokal; laporan yang disalin tidak boleh memuat token, credential, isi respons API, atau URL stream.

## Konvensi UI dan batasan

- Identitas visual mengikuti [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md): background hitam kebiruan, aksen coral solid, highlight cyan/violet yang terbatas, typography Plus Jakarta Sans, surface Anime Glass, dan poster portrait. `AnimeGlassSurface` memberi translucency/blur konsisten; blur nyata dibatasi pada chrome/panel penting, sedangkan list panjang memakai tint tanpa blur demi performa. Gradient dekoratif dilarang; gradient hanya boleh menjadi scrim gambar untuk keterbacaan. Pola navigasi boleh familiar seperti aplikasi video, tetapi jangan kembali menyalin palet maupun kartu YouTube secara literal.
- Gunakan warna dari `AppTheme`, bahasa Indonesia, dan `ImageHelper.getProxiedUrl` beserta placeholder/error untuk poster. Pada Flutter Web, helper tersebut mem-proxy poster Otakudesu yang tidak mengirim header CORS.
- Ikon launcher Android dibuat dari `assets/images/Icon.jpg`, tersedia sebagai legacy icon seluruh density serta adaptive/round icon Android 8+. Splash memakai latar dark dan logo yang sama. Jika gambar sumber berubah, regenerasi seluruh resource launcher dan splash agar hasil build konsisten.
- Nama launcher Android adalah AnimeTube. Release signing membaca `android/key.properties` bila tersedia; file credential dan keystore wajib tetap di-ignore. Tanpa file tersebut build memakai debug signing hanya untuk pengujian/CI.
- Setelah operasi async, periksa `mounted` sebelum `setState` atau memakai `context`.
- Layar berbasis API harus memiliki loading, error, empty state, dan retry yang sesuai. Gunakan `Wrap`, `Expanded`, atau scroll ketika dialog/toolbar berisi beberapa aksi agar layar kecil tidak overflow. `YtHeader` beralih ke kontrol provider ringkas dan menyembunyikan Cast pada lebar kurang dari 420 px.
- Picker sumber berada di `provider_picker_sheet.dart`: searchable, grouped, menunjukkan capability, menonaktifkan sumber yang tidak kompatibel, dan tidak boleh menjalankan request hanya untuk menampilkan daftar.
- Provider dengan `ageRestricted: true` wajib meminta konfirmasi 18+ sebelum pemilihan pertama dan tidak boleh diaktifkan otomatis tanpa pengakuan lokal/backup yang valid.
- Beberapa tombol sekarang hanya `SnackBar`; jangan mempromosikannya sebagai fitur yang sudah benar-benar berjalan.
- CI menjalankan format check, analyze, test, dan debug APK build. Pertahankan test fixture parser API dan round-trip backup bila mengubah kontraknya.

## Checklist perubahan

1. Pastikan data provider tidak tercampur.
2. Format Dart yang diubah dan jalankan `dart analyze`.
3. Jalankan `flutter test` bila perubahan bisa diuji tanpa perangkat.
4. Perbarui dokumen ini jika struktur, kontrak, atau batasan berubah.
