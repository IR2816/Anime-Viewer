# Konteks Proyek: AnimeTube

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

Player menyimpan nama server pilihan terakhir per provider melalui `StorageService`. Inisialisasi controller memakai generation token: hasil async dari server lama wajib dibuang ketika URL berubah atau widget ditutup, dan controller native yang gagal/stale wajib di-dispose. Kegagalan main-frame WebView atau error native player dapat memicu percobaan server cadangan yang belum gagal; jangan melakukan probe/ping server di latar belakang. Autoplay episode berikutnya bersifat opt-in, hanya memakai daftar episode yang sudah dimuat, dan status selesai ditentukan pada progress minimal 90%. Konten tanpa `animeSlug` diperlakukan sebagai video standalone, bukan seri palsu.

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

Explore melakukan lazy-load saat tab pertama kali dibuka dan hanya memanggil jadwal/genre bila capability tersebut tersedia pada `AnimeProviderConfig`. Tab yang tidak didukung menampilkan state informatif tanpa fallback ke domain lain. Parser generik menormalisasi envelope list/map dan tetap mempertahankan provider pada setiap item.

Pencarian hanya mengirim request setelah pengguna menekan tombol cari/submit dan membutuhkan minimal dua karakter; perubahan teks hanya memfilter saran lokal dari riwayat serta daftar saran bawaan. Layar pencarian membuka picker sumber yang sama dengan Header/Profile, mencegah respons query lama menimpa query/provider terbaru, menghindari request ulang untuk hasil identik yang masih tampil, dan mendukung penghapusan riwayat per item. Jangan menambahkan pencarian API per-keystroke atau pencarian serentak ke seluruh provider karena boros rate limit.

Feed Beranda memakai infinite scroll hibrida. Sepuluh item dari respons yang sudah tersedia dibuka per batch tanpa request jaringan. Setelah seluruh batch lokal habis, hanya provider dengan `{page}` pada `homePathTemplate` atau `homePaginationPathTemplate` khusus yang boleh meminta halaman berikutnya, satu request pada satu waktu, tanpa prefetch dan tanpa `forceRefresh`. Nekopoi melanjutkan respons Home melalui `/anime/nekopoi/latest-hentai?page={page}` karena endpoint Home-nya sendiri tidak menerima halaman. Provider tanpa pagination Home berhenti secara lokal dan tidak boleh mengulang URL halaman pertama. Respons halaman baru wajib dideduplikasi dengan identitas provider + ID.

`StorageService` adalah singleton `ChangeNotifier`. Key yang dipakai: `yt_subscriptions`, `yt_watch_history` (maksimal 50), `yt_watch_later`, `yt_liked_items`, `yt_selected_provider`, `yt_search_history` (maksimal 20), `yt_adult_content_acknowledged`, timestamp limiter API, status pengakuan peringatan rate limit, path download publik, dan error validasi download per task. Identitas koleksi, Watch Later, riwayat, serta like harus merupakan kombinasi provider + ID. Like baru memakai format `provider::episodeId`; like lama tanpa prefix tetap dibaca sebagai Otakudesu agar preferensi lama aman.

Backup lokal memakai envelope `animetube-local-backup` versi 1 dan dapat disalin/dipulihkan melalui clipboard dari tab Anda. Restore mengganti data lokal setelah konfirmasi, memvalidasi format/versi, membatasi panjang history/search, dan tidak menyertakan credential, cache API, maupun timestamp limiter sementara.

Pada penggunaan pertama, `MainNavigationScreen` menampilkan dialog wajib tentang batas API 50 request per menit, risiko tiga peringatan sebelum ban permanen, serta tautan Telegram dan halaman kontak. Status "Saya Mengerti" disimpan agar dialog tidak berulang.

Pencarian lokal memeriksa Koleksi, Tonton Nanti, dan riwayat sebelum pengguna mengirim pencarian API. Statistik kesehatan provider hanya dibentuk dari request nyata pengguna dan tidak boleh menambah health-check jaringan. Statistik sesi, preferensi server, setting autoplay, metadata Like, dan laporan diagnostik harus tetap lokal; laporan yang disalin tidak boleh memuat token, credential, isi respons API, atau URL stream.

## Konvensi UI dan batasan

- Identitas visual mengikuti [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md): background hitam kebiruan, aksen coral solid, highlight cyan/violet yang terbatas, typography Plus Jakarta Sans, surface bersih, dan poster portrait. Gradient dekoratif dilarang; gradient hanya boleh menjadi scrim gambar untuk keterbacaan. Pola navigasi boleh familiar seperti aplikasi video, tetapi jangan kembali menyalin palet maupun kartu YouTube secara literal.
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
