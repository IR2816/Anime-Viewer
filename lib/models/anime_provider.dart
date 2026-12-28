enum AnimeProviderGroup {
  recommended,
  anime,
  donghua,
  mixed,
  adult,
  unavailable,
}

class AnimeBrowseCategory {
  final String id;
  final String label;
  final String pathTemplate;

  const AnimeBrowseCategory({
    required this.id,
    required this.label,
    required this.pathTemplate,
  });

  bool get supportsPagination => pathTemplate.contains('{page}');

  String path({int page = 1}) =>
      pathTemplate.replaceAll('{page}', page.toString());
}

class AnimeProviderConfig {
  final String id;
  final String name;
  final String shortName;
  final String description;
  final AnimeProviderGroup group;
  final String? homePathTemplate;
  final String? homePaginationPathTemplate;
  final String? searchPathTemplate;
  final String? detailPathTemplate;
  final String? episodePathTemplate;
  final String? schedulePathTemplate;
  final String? genresPathTemplate;
  final String? genrePathTemplate;
  final bool selectable;
  final bool downloadOnly;
  final bool ageRestricted;
  final String? unavailableReason;

  const AnimeProviderConfig({
    required this.id,
    required this.name,
    required this.shortName,
    required this.description,
    required this.group,
    this.homePathTemplate,
    this.homePaginationPathTemplate,
    this.searchPathTemplate,
    this.detailPathTemplate,
    this.episodePathTemplate,
    this.schedulePathTemplate,
    this.genresPathTemplate,
    this.genrePathTemplate,
    this.selectable = true,
    this.downloadOnly = false,
    this.ageRestricted = false,
    this.unavailableReason,
  });

  bool get supportsHome => homePathTemplate != null;
  bool get supportsHomePagination =>
      homePaginationPathTemplate != null ||
      (homePathTemplate?.contains('{page}') ?? false);
  bool get supportsSearch => searchPathTemplate != null;
  bool get supportsStreaming =>
      !downloadOnly &&
      detailPathTemplate != null &&
      episodePathTemplate != null;
  bool get supportsSchedule => schedulePathTemplate != null;
  bool get supportsGenres =>
      genresPathTemplate != null && genrePathTemplate != null;

  String? homePath({int page = 1}) => _resolve(
    page > 1 && homePaginationPathTemplate != null
        ? homePaginationPathTemplate
        : homePathTemplate,
    page: page,
  );

  String? searchPath(String query, {int page = 1}) =>
      _resolve(searchPathTemplate, query: query, page: page);

  String? detailPath(String id) => _resolve(detailPathTemplate, id: id);

  String? episodePath(String id) => _resolve(episodePathTemplate, id: id);

  String? schedulePath() => _resolve(schedulePathTemplate);

  String? genresPath() => _resolve(genresPathTemplate);

  String? genrePath(String slug, {int page = 1}) =>
      _resolve(genrePathTemplate, id: slug, page: page);

  String? _resolve(
    String? template, {
    String? query,
    String? id,
    int page = 1,
  }) {
    if (template == null) return null;
    return template
        .replaceAll('{query}', Uri.encodeComponent(query?.trim() ?? ''))
        .replaceAll('{id}', Uri.encodeComponent(id?.trim() ?? ''))
        .replaceAll('{page}', page.toString());
  }
}

abstract final class AnimeProviders {
  static const fallbackId = 'otakudesu';

  static const all = <AnimeProviderConfig>[
    AnimeProviderConfig(
      id: 'otakudesu',
      name: 'Otakudesu',
      shortName: 'OTAKU',
      description: 'Sub Indonesia, jadwal, genre, dan banyak pilihan server.',
      group: AnimeProviderGroup.recommended,
      homePathTemplate: '/anime/home',
      searchPathTemplate: '/anime/search/{query}',
      detailPathTemplate: '/anime/anime/{id}',
      episodePathTemplate: '/anime/episode/{id}',
      schedulePathTemplate: '/anime/schedule',
      genresPathTemplate: '/anime/genre',
      genrePathTemplate: '/anime/genre/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'samehadaku',
      name: 'Samehadaku',
      shortName: 'SAME',
      description: 'Rilis cepat, anime populer, movie, dan jadwal mingguan.',
      group: AnimeProviderGroup.recommended,
      homePathTemplate: '/anime/samehadaku/home',
      searchPathTemplate: '/anime/samehadaku/search?q={query}&page={page}',
      detailPathTemplate: '/anime/samehadaku/anime/{id}',
      episodePathTemplate: '/anime/samehadaku/episode/{id}',
      schedulePathTemplate: '/anime/samehadaku/schedule',
      genresPathTemplate: '/anime/samehadaku/genres',
      genrePathTemplate: '/anime/samehadaku/genres/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'donghua',
      name: 'Donghua',
      shortName: 'DONG',
      description: 'Sumber khusus animasi China dan donghua 3D.',
      group: AnimeProviderGroup.recommended,
      homePathTemplate: '/anime/donghua/home/{page}',
      searchPathTemplate: '/anime/donghua/search/{query}/{page}',
      detailPathTemplate: '/anime/donghua/detail/{id}',
      episodePathTemplate: '/anime/donghua/episode/{id}',
      schedulePathTemplate: '/anime/donghua/schedule',
      genresPathTemplate: '/anime/donghua/genres',
      genrePathTemplate: '/anime/donghua/genres/{id}/{page}',
    ),
    AnimeProviderConfig(
      id: 'animasu',
      name: 'Animasu',
      shortName: 'ANIM',
      description: 'Anime Indonesia dengan katalog, karakter, dan pencarian.',
      group: AnimeProviderGroup.anime,
      homePathTemplate: '/anime/animasu/home?page={page}',
      searchPathTemplate: '/anime/animasu/search/{query}?page={page}',
      detailPathTemplate: '/anime/animasu/detail/{id}',
      episodePathTemplate: '/anime/animasu/episode/{id}',
      schedulePathTemplate: '/anime/animasu/schedule',
      genresPathTemplate: '/anime/animasu/genres',
      genrePathTemplate: '/anime/animasu/genre/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'anoboy',
      name: 'Anoboy',
      shortName: 'ANO',
      description: 'Rilisan anime dan daftar A-Z dengan player sederhana.',
      group: AnimeProviderGroup.anime,
      homePathTemplate: '/anime/anoboy/home?page={page}',
      searchPathTemplate: '/anime/anoboy/search/{query}?page={page}',
      detailPathTemplate: '/anime/anoboy/anime/{id}',
      episodePathTemplate: '/anime/anoboy/episode/{id}',
      genresPathTemplate: '/anime/anoboy/genres',
      genrePathTemplate: '/anime/anoboy/genre/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'oploverz',
      name: 'Oploverz',
      shortName: 'OPL',
      description: 'Anime ongoing dan completed dengan stream serta download.',
      group: AnimeProviderGroup.anime,
      homePathTemplate: '/anime/oploverz/home?page={page}',
      searchPathTemplate: '/anime/oploverz/search/{query}?page={page}',
      detailPathTemplate: '/anime/oploverz/anime/{id}',
      episodePathTemplate: '/anime/oploverz/episode/{id}',
      schedulePathTemplate: '/anime/oploverz/schedule',
    ),
    AnimeProviderConfig(
      id: 'stream',
      name: 'Anime Indo',
      shortName: 'INDO',
      description: 'Feed episode terbaru, anime populer, genre, dan movie.',
      group: AnimeProviderGroup.anime,
      homePathTemplate: '/anime/stream/latest/{page}',
      searchPathTemplate: '/anime/stream/search/{query}',
      detailPathTemplate: '/anime/stream/anime/{id}',
      episodePathTemplate: '/anime/stream/episode/{id}',
      genresPathTemplate: '/anime/stream/genres',
      genrePathTemplate: '/anime/stream/genres/{id}/{page}',
    ),
    AnimeProviderConfig(
      id: 'animekuindo',
      name: 'Animekuindo',
      shortName: 'AKI',
      description: 'Anime terbaru, rating, movie, genre, dan musim.',
      group: AnimeProviderGroup.anime,
      homePathTemplate: '/anime/animekuindo/home?page={page}',
      searchPathTemplate: '/anime/animekuindo/search/{query}?page={page}',
      detailPathTemplate: '/anime/animekuindo/detail/{id}',
      episodePathTemplate: '/anime/animekuindo/episode/{id}',
      schedulePathTemplate: '/anime/animekuindo/schedule',
      genresPathTemplate: '/anime/animekuindo/genres',
      genrePathTemplate: '/anime/animekuindo/genres/{id}',
    ),
    AnimeProviderConfig(
      id: 'donghub',
      name: 'Donghub',
      shortName: 'DHUB',
      description: 'Donghua terbaru, populer, movie, dan jadwal.',
      group: AnimeProviderGroup.donghua,
      homePathTemplate: '/anime/donghub/home',
      searchPathTemplate: '/anime/donghub/search/{query}',
      detailPathTemplate: '/anime/donghub/detail/{id}',
      episodePathTemplate: '/anime/donghub/episode/{id}',
      schedulePathTemplate: '/anime/donghub/schedule',
    ),
    AnimeProviderConfig(
      id: 'animekompi',
      name: 'Animekompi',
      shortName: 'KOMPI',
      description:
          'Anime, donghua, tokusatsu, live action, dan filter lengkap.',
      group: AnimeProviderGroup.mixed,
      homePathTemplate: '/anime/animekompi/home?page={page}',
      searchPathTemplate: '/anime/animekompi/search?q={query}&page={page}',
      detailPathTemplate: '/anime/animekompi/detail/{id}',
      episodePathTemplate: '/anime/animekompi/episode/{id}',
      schedulePathTemplate: '/anime/animekompi/schedule',
      genresPathTemplate: '/anime/animekompi/genres',
      genrePathTemplate: '/anime/animekompi/genre/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'winbu',
      name: 'Winbu',
      shortName: 'WINBU',
      description: 'Anime dan donghua dengan banyak pilihan server.',
      group: AnimeProviderGroup.mixed,
      homePathTemplate: '/anime/winbu/home',
      searchPathTemplate: '/anime/winbu/search?q={query}&page={page}',
      detailPathTemplate: '/anime/winbu/anime/{id}',
      episodePathTemplate: '/anime/winbu/episode/{id}',
      schedulePathTemplate: '/anime/winbu/schedule?day=all',
      genresPathTemplate: '/anime/winbu/genres',
      genrePathTemplate: '/anime/winbu/genre/{id}?page={page}',
    ),
    AnimeProviderConfig(
      id: 'nekopoi',
      name: 'Nekopoi',
      shortName: '18+',
      description:
          'Konten dewasa 18+ dengan katalog, genre, streaming, dan download.',
      group: AnimeProviderGroup.adult,
      homePathTemplate: '/anime/nekopoi/home',
      homePaginationPathTemplate: '/anime/nekopoi/latest-hentai?page={page}',
      searchPathTemplate: '/anime/nekopoi/search?q={query}&page={page}',
      detailPathTemplate: '/anime/nekopoi/detail/{id}',
      episodePathTemplate: '/anime/nekopoi/episode/{id}',
      genresPathTemplate: '/anime/nekopoi/genres',
      genrePathTemplate: '/anime/nekopoi/genre/{id}?page={page}',
      ageRestricted: true,
    ),
    AnimeProviderConfig(
      id: 'kusonime',
      name: 'Kusonime',
      shortName: 'KUSO',
      description: 'Unduhan batch anime. Tidak menyediakan streaming.',
      group: AnimeProviderGroup.anime,
      downloadOnly: true,
      homePathTemplate: '/anime/kusonime/latest?page={page}',
      searchPathTemplate: '/anime/kusonime/search/{query}?page={page}',
      detailPathTemplate: '/anime/kusonime/detail/{id}',
    ),
    AnimeProviderConfig(
      id: 'nimegami',
      name: 'Nimegami',
      shortName: 'NIME',
      description: 'Katalog dan download tanpa endpoint player terpisah.',
      group: AnimeProviderGroup.unavailable,
      selectable: false,
      unavailableReason: 'Belum ada endpoint episode streaming.',
    ),
    AnimeProviderConfig(
      id: 'alqanime',
      name: 'Alqanime',
      shortName: 'ALQA',
      description: 'Katalog anime tanpa endpoint episode pada dokumentasi.',
      group: AnimeProviderGroup.unavailable,
      selectable: false,
      unavailableReason: 'Belum ada endpoint episode streaming.',
    ),
    AnimeProviderConfig(
      id: 'kura',
      name: 'Kuramanime',
      shortName: 'KURA',
      description: 'Endpoint sedang ditandai error oleh penyedia API.',
      group: AnimeProviderGroup.unavailable,
      selectable: false,
      unavailableReason: 'Sumber sedang bermasalah.',
    ),
  ];

  static List<AnimeProviderConfig> get selectable =>
      all.where((provider) => provider.selectable).toList(growable: false);

  static AnimeProviderConfig byId(String id) =>
      all.firstWhere((provider) => provider.id == id, orElse: () => all.first);

  static bool isSelectable(String id) =>
      all.any((provider) => provider.id == id && provider.selectable);

  static List<AnimeBrowseCategory> browseCategoriesFor(String provider) {
    return switch (provider) {
      'otakudesu' => const [
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/ongoing-anime?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/complete-anime?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'all',
          label: 'Semua Anime',
          pathTemplate: '/anime/unlimited',
        ),
      ],
      'samehadaku' => const [
        AnimeBrowseCategory(
          id: 'recent',
          label: 'Terbaru',
          pathTemplate: '/anime/samehadaku/recent?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/samehadaku/ongoing?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/samehadaku/completed?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Populer',
          pathTemplate: '/anime/samehadaku/popular?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/samehadaku/movies?page={page}',
        ),
      ],
      'donghua' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/donghua/latest/{page}',
        ),
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/donghua/ongoing/{page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/donghua/completed/{page}',
        ),
      ],
      'animasu' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/animasu/latest?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Populer',
          pathTemplate: '/anime/animasu/popular?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/animasu/ongoing?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/animasu/completed?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/animasu/movies?page={page}',
        ),
      ],
      'anoboy' => const [
        AnimeBrowseCategory(
          id: 'az',
          label: 'Daftar A–Z',
          pathTemplate: '/anime/anoboy/az-list?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'catalog',
          label: 'Semua Anime',
          pathTemplate: '/anime/anoboy/list?page={page}',
        ),
      ],
      'oploverz' => const [
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/oploverz/ongoing?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/oploverz/completed?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'catalog',
          label: 'Semua Anime',
          pathTemplate: '/anime/oploverz/list?page={page}',
        ),
      ],
      'stream' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/stream/latest/{page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Populer',
          pathTemplate: '/anime/stream/popular',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/stream/movie/{page}',
        ),
        AnimeBrowseCategory(
          id: 'catalog',
          label: 'Daftar A–Z',
          pathTemplate: '/anime/stream/list',
        ),
      ],
      'animekuindo' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/animekuindo/latest?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Top Rating',
          pathTemplate: '/anime/animekuindo/popular?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/animekuindo/movie?page={page}',
        ),
      ],
      'donghub' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/donghub/latest?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Populer',
          pathTemplate: '/anime/donghub/popular?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/donghub/movie?page={page}',
        ),
      ],
      'animekompi' => const [
        AnimeBrowseCategory(
          id: 'latest',
          label: 'Terbaru',
          pathTemplate: '/anime/animekompi/terbaru?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'donghua',
          label: 'Donghua',
          pathTemplate: '/anime/animekompi/donghua?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'live-action',
          label: 'Live Action',
          pathTemplate: '/anime/animekompi/live-action?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'tokusatsu',
          label: 'Tokusatsu',
          pathTemplate: '/anime/animekompi/tokusatsu?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'movie',
          label: 'Movie',
          pathTemplate: '/anime/animekompi/movie?page={page}',
        ),
      ],
      'winbu' => const [
        AnimeBrowseCategory(
          id: 'anime-donghua',
          label: 'Anime & Donghua',
          pathTemplate: '/anime/winbu/animedonghua?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'ongoing',
          label: 'Sedang Tayang',
          pathTemplate: '/anime/winbu/ongoing?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'completed',
          label: 'Sudah Tamat',
          pathTemplate: '/anime/winbu/completed?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'popular',
          label: 'Populer',
          pathTemplate: '/anime/winbu/populer?page={page}',
        ),
      ],
      'nekopoi' => const [
        AnimeBrowseCategory(
          id: 'series',
          label: 'Semua Seri',
          pathTemplate: '/anime/nekopoi/hentai-list',
        ),
        AnimeBrowseCategory(
          id: 'latest_hentai',
          label: 'Hentai Terbaru',
          pathTemplate: '/anime/nekopoi/latest-hentai?page={page}',
        ),
        AnimeBrowseCategory(
          id: 'latest_jav',
          label: 'JAV / 3D Terbaru',
          pathTemplate: '/anime/nekopoi/latest-jav?page={page}',
        ),
        AnimeBrowseCategory(
          id: '3d_hentai',
          label: '3D Hentai',
          pathTemplate: '/anime/nekopoi/category/3d-hentai',
        ),
        AnimeBrowseCategory(
          id: 'jav_cosplay',
          label: 'JAV Cosplay',
          pathTemplate: '/anime/nekopoi/category/jav-cosplay',
        ),
      ],
      _ => const [],
    };
  }
}
