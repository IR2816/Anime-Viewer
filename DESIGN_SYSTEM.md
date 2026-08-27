# AnimeTube Design System

Dokumen ini menjaga agar tampilan AnimeTube konsisten ketika dikerjakan oleh AI atau kontributor lain. AnimeTube memakai pola interaksi yang familiar dari aplikasi video, tetapi identitas visualnya harus tetap terasa sebagai ruang khusus anime.

## Arah visual

- **Karakter:** clean, modern, sedikit ekspresif, dan tidak penuh ornamen.
- **Dasar:** hitam kebiruan, bukan hitam/abu-abu YouTube murni.
- **Aksen utama:** gradient coral ke violet untuk identitas dan tindakan utama.
- **Aksen sekunder:** cyan untuk status interaktif, progress, dan petunjuk navigasi.
- **Konten utama:** poster portrait. Hindari memaksa poster anime menjadi thumbnail landscape bila tidak diperlukan.
- **Hierarchy:** satu headline kuat, metadata kecil, dan maksimal satu tindakan visual dominan per area.

## Token utama

Seluruh token berada di `lib/theme/app_theme.dart`. Gunakan token tersebut dan jangan menambahkan warna serupa secara acak pada screen.

| Peran | Token |
| --- | --- |
| Background | `AppTheme.ytBackground` |
| Surface | `AppTheme.ytSurface` |
| Elevated surface | `AppTheme.ytSurfaceElevated` |
| Border | `AppTheme.ytBorder` |
| Aksen coral | `AppTheme.ytRed` |
| Aksen violet | `AppTheme.brandPurple` |
| Aksen cyan | `AppTheme.brandCyan` |
| Gradient brand | `AppTheme.brandGradient` |

Nama `yt*` dipertahankan untuk kompatibilitas kode lama, tetapi nilainya sudah menjadi palet AnimeTube.

## Bentuk dan jarak

- Radius kartu utama: 18–22 px.
- Radius kontrol/chip: 12–16 px.
- Padding horizontal layar: 14–16 px.
- Jarak antar-kartu feed: 12 px.
- Border harus tipis; hindari shadow tebal. Shadow hanya dipakai untuk memisahkan elemen penting dari background.
- Gunakan scroll atau layout fleksibel pada layar kecil; jangan menetapkan tinggi konten dinamis tanpa alasan.

## Komponen inti

- Header menampilkan mark gradient AnimeTube, nama produk, sumber aktif, dan pencarian. Hindari ikon fitur palsu atau belum berfungsi.
- Bottom navigation memakai empat destination yang sama: Beranda, Eksplor, Koleksi, dan Anda.
- Kartu feed memakai poster portrait, badge episode, provider, metadata ringkas, dan affordance menuju detail.
- Spotlight memakai poster besar dan ranking visual, bukan meniru YouTube Shorts.
- State loading/error/empty harus memakai palet serta radius yang sama dan tetap memiliki satu aksi pemulihan yang jelas.

## Larangan

- Jangan mengembalikan merah `#FF0000`, background `#0F0F0F`, atau layout kartu YouTube mentah.
- Jangan menambahkan gradient pada setiap komponen; gradient hanya untuk brand mark, selection, dan CTA utama.
- Jangan memakai lebih dari dua warna aksen dalam satu komponen kecil.
- Jangan menyembunyikan provider, episode, atau status penting demi estetika.
