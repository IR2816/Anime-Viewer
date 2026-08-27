# Panduan Agen untuk Anime Viewer

Baca [`PROJECT_CONTEXT.md`](PROJECT_CONTEXT.md) sebelum mengubah kode. Dokumen itu adalah sumber konteks utama proyek ini.

- Proyek ini adalah aplikasi Flutter bernama **AnimeTube**, bukan backend atau scraper. Pertahankan desain dark bergaya YouTube dan teks UI berbahasa Indonesia.
- Gunakan model di `lib/models/`, akses jaringan hanya melalui `AnimeApiService`, dan penyimpanan lokal hanya melalui `StorageService`. Jangan memanggil API atau `SharedPreferences` langsung dari widget/screen.
- Semua provider selectable pada `lib/models/anime_provider.dart` harus selalu diteruskan bersama data anime/episode. ID dari provider berbeda tidak boleh dianggap identik; jangan hardcode ulang daftar provider di screen.
- Jangan mengubah `baseUrl`, jalur endpoint, batas 45 request/60 detik, atau TTL cache 5 menit tanpa permintaan eksplisit dan verifikasi API.
- Sebelum selesai, jalankan `dart format` pada file Dart yang berubah lalu `dart analyze`; jalankan `flutter test` jika perubahan dapat diuji.
- Hindari refactor besar, state-management package baru, autentikasi, pembayaran, scraping, unduhan media, atau perubahan platform kecuali diminta secara tegas.

Saat mengubah perilaku, perbarui `PROJECT_CONTEXT.md` bila arsitektur/kontrak berubah dan tambahkan catatan ke log update.
