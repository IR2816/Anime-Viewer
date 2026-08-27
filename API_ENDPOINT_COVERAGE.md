# Cakupan API AnimeTube

Dokumen ini mencatat bagaimana endpoint pada daftar API penyedia dipakai oleh AnimeTube. Menambahkan endpoint ke katalog tidak berarti aplikasi memanggil semuanya sekaligus. Aplikasi hanya meminta data untuk sumber dan layar yang sedang dipilih, memakai cache lima menit, deduplikasi in-flight, serta batas lokal 45 request per 60 detik.

## Sumber streaming aktif

| ID | Nama UI | Home | Search | Detail | Episode | Jadwal | Genre |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `otakudesu` | Otakudesu | Ya | Ya | Ya | Ya | Ya | Ya |
| `samehadaku` | Samehadaku | Ya | Ya | Ya | Ya | Ya | Ya |
| `donghua` | Donghua | Ya | Ya | Ya | Ya | Ya | Ya |
| `animasu` | Animasu | Ya | Ya | Ya | Ya | Ya | Ya |
| `anoboy` | Anoboy | Ya | Ya | Ya | Ya | Tidak | Ya |
| `oploverz` | Oploverz | Ya | Ya | Ya | Ya | Ya | Tidak |
| `stream` | Anime Indo | Latest | Ya | Ya | Ya | Tidak | Ya |
| `animekuindo` | Animekuindo | Ya | Ya | Ya | Ya | Ya | Ya |
| `donghub` | Donghub | Ya | Ya | Ya | Ya | Ya | Tidak |
| `animekompi` | Animekompi | Ya | Ya | Ya | Ya | Ya | Ya |
| `winbu` | Winbu | Anime saja | Anime saja | Ya | Ya | Ya | Ya |
| `nekopoi` | Nekopoi (18+) | Ya, tanpa feed JAV | Ya | Ya | Ya | Tidak | Ya |

Winbu juga memiliki film, series, TV show, dan konten lain. Versi saat ini sengaja menyaring hasil ke tipe anime/donghua karena model navigasi detail AnimeTube belum membawa tipe route Winbu. Descriptor `post`, `nume`, dan `type` dari episode Winbu diteruskan ke `/anime/winbu/server` hanya setelah pengguna memilih server.

Nekopoi tersedia sebagai sumber manual berlabel `18+` dan membutuhkan konfirmasi usia pada pemilihan pertama. Home memakai `/anime/nekopoi/home`, tetapi bagian `latest_jav` sengaja tidak ditampilkan karena item tersebut tidak mengikuti kontrak detail seri/episode yang sama. Endpoint pencarian, genre, detail, episode, stream, dan download aktif; link download dipisahkan dari pilihan server player.

## Endpoint tambahan

Endpoint ongoing, completed, popular, movie, A-Z, season, studio, status, type, advanced filter, batch, dan download pada dokumen tetap tercatat sebagai kemampuan API, tetapi tidak diprefetch. Home memakai satu endpoint per pergantian sumber; Search hanya berjalan saat submit; jadwal dan genre baru dimuat ketika tab Explore dibuka. Strategi ini mencegah satu pembukaan aplikasi menghasilkan puluhan request.

## Sumber belum kompatibel

| Sumber | Status | Alasan |
| --- | --- | --- |
| Kusonime | Nonaktif | Fokus detail/download dan tidak memiliki endpoint streaming episode. |
| Nimegami | Nonaktif | Detail berisi grup download, tetapi dokumentasi tidak menyediakan endpoint episode player terpisah. |
| Alqanime | Nonaktif | Dokumentasi tidak mencantumkan endpoint episode streaming. |
| Kuramanime | Nonaktif | Ditandai `error` pada dokumentasi dan endpoint watch dapat memerlukan 15–30 detik. |

Sumber nonaktif tetap terlihat pada picker sebagai informasi, tetapi tidak dapat dipilih dan tidak menghasilkan request.

## Aturan pengembangan

1. Tambahkan atau ubah sumber hanya melalui `lib/models/anime_provider.dart`.
2. Semua payload harus dinormalisasi di `AnimeApiService`; screen tidak boleh membaca JSON mentah atau memanggil HTTP langsung.
3. Pertahankan kombinasi `provider + ID` pada anime, episode, koleksi, like, dan riwayat.
4. Validasi endpoint nyata secara bertahap dan jangan menguji seluruh endpoint dalam burst.
5. Jangan menjalankan pencarian seluruh sumber secara paralel atau prefetch semua server/download.
