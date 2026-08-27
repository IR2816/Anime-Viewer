import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../widgets/continue_watching_shelf.dart';
import '../widgets/yt_filter_chips.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/shorts_shelf.dart';
import '../widgets/shimmer_loading.dart';

class HomeScreen extends StatefulWidget {
  final String provider;

  const HomeScreen({super.key, required this.provider});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _apiService = AnimeApiService();
  final _storage = StorageService();

  bool _isLoading = true;
  String? _errorMessage;

  List<AnimeItem> _ongoingList = [];
  List<AnimeItem> _completedList = [];
  List<AnimeItem> _filteredList = [];
  List<AnimeItem> _shortsList = [];
  int _loadGeneration = 0;
  int _categoryGeneration = 0;

  List<String> get _categories {
    if (widget.provider == 'samehadaku') {
      return const ['Semua', 'Ongoing', 'Completed', 'Populer'];
    }
    if (widget.provider == 'donghua') {
      return const ['Semua', 'Populer'];
    }
    if (widget.provider != 'otakudesu') {
      return const ['Semua', 'Terbaru', 'Lainnya', 'Populer'];
    }
    return const [
      'Semua',
      'Ongoing',
      'Completed',
      'Populer',
      'Action',
      'Isekai',
      'Romance',
      'Fantasy',
      'Comedy',
      'Sci-Fi',
    ];
  }

  String _selectedCategory = 'Semua';

  @override
  void initState() {
    super.initState();
    _storage.addListener(_onLocalDataChanged);
    _fetchHomeData();
  }

  @override
  void dispose() {
    _loadGeneration++;
    _categoryGeneration++;
    _storage.removeListener(_onLocalDataChanged);
    super.dispose();
  }

  void _onLocalDataChanged() {
    if (mounted) setState(() {});
  }

  List<WatchHistoryItem> get _continueWatching {
    final result = <WatchHistoryItem>[];
    final seenSeries = <String>{};
    for (final item in _storage.getHistory()) {
      if (item.progress <= 0 || item.isCompleted) continue;
      final key = '${item.provider}::${item.animeId}';
      if (seenSeries.add(key)) result.add(item);
      if (result.length == 8) break;
    }
    return result;
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _loadGeneration++;
      _categoryGeneration++;
      _selectedCategory = 'Semua';
      _fetchHomeData();
    }
  }

  Future<void> _fetchHomeData({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    final provider = widget.provider;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _apiService.getHomeForProvider(
        provider,
        forceRefresh: forceRefresh,
      );
      if (!mounted ||
          generation != _loadGeneration ||
          provider != widget.provider) {
        return;
      }
      setState(() {
        _ongoingList = result['primary'] ?? [];
        _completedList = result['secondary'] ?? [];
        _shortsList = result['featured'] ?? [];
        _applyFilter(_selectedCategory);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted &&
          generation == _loadGeneration &&
          provider == widget.provider) {
        setState(() {
          _isLoading = false;
          _errorMessage = AnimeApiService.readableError(e);
        });
      }
    }
  }

  void _onSelectCategory(String cat) async {
    final generation = ++_categoryGeneration;
    final provider = widget.provider;
    setState(() => _selectedCategory = cat);

    if (cat == 'Semua' ||
        cat == 'Ongoing' ||
        cat == 'Terbaru' ||
        cat == 'Completed' ||
        cat == 'Lainnya' ||
        cat == 'Populer') {
      _applyFilter(cat);
      return;
    }

    // Otherwise fetch by genre
    setState(() => _isLoading = true);
    try {
      final list = await _apiService.getAnimeByGenreForProvider(
        cat.toLowerCase(),
        provider: provider,
      );
      if (mounted &&
          generation == _categoryGeneration &&
          provider == widget.provider &&
          cat == _selectedCategory) {
        setState(() {
          _filteredList = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted &&
          generation == _categoryGeneration &&
          provider == widget.provider) {
        setState(() {
          _filteredList = [];
          _isLoading = false;
        });
      }
    }
  }

  void _applyFilter(String cat) {
    if (cat == 'Ongoing' || cat == 'Terbaru') {
      _filteredList = _ongoingList;
    } else if (cat == 'Completed' || cat == 'Lainnya') {
      _filteredList = _completedList;
    } else if (cat == 'Populer') {
      _filteredList = _shortsList.isNotEmpty ? _shortsList : _ongoingList;
    } else {
      // Semua
      _filteredList = [..._ongoingList, ..._completedList];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // YouTube Filter Chips Bar
        YtFilterChips(
          categories: _categories,
          selectedCategory: _selectedCategory,
          onSelected: _onSelectCategory,
        ),

        // Main Feed Area
        Expanded(
          child: RefreshIndicator(
            color: AppTheme.ytRed,
            backgroundColor: AppTheme.ytSurfaceElevated,
            onRefresh: () => _fetchHomeData(forceRefresh: true),
            child: _isLoading
                ? ListView(
                    children: const [
                      ShortsShelfSkeleton(),
                      YtVideoCardSkeleton(),
                      YtVideoCardSkeleton(),
                      YtVideoCardSkeleton(),
                    ],
                  )
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.wifi_off,
                            color: AppTheme.ytRed,
                            size: 50,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => _fetchHomeData(forceRefresh: true),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Muat Ulang Feed'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.ytRed,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 18),
                    children: [
                      if (_selectedCategory == 'Semua')
                        _HomeWelcomeBanner(provider: widget.provider),

                      if (_selectedCategory == 'Semua')
                        ContinueWatchingShelf(items: _continueWatching),

                      // YouTube Shorts / Spotlight shelf on 'Semua' or 'Populer'
                      if (_selectedCategory == 'Semua' &&
                          _shortsList.isNotEmpty)
                        ShortsShelf(
                          items: _shortsList,
                          title: 'Pilihan AnimeTube',
                        ),

                      // Section Title
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedCategory == 'Semua'
                                        ? 'Baru Dirilis'
                                        : _selectedCategory,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ytTextPrimary,
                                      letterSpacing: -0.45,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Dari ${AnimeProviders.byId(widget.provider).name}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.ytTextTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.ytChipBackground,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                '${_filteredList.length} judul',
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: AppTheme.ytTextSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Video Cards Feed
                      if (_filteredList.isNotEmpty)
                        ..._filteredList.map(
                          (item) => AnimeVideoCard(item: item),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(
                            child: Text(
                              'Tidak ada anime pada kategori ini.',
                              style: TextStyle(color: AppTheme.ytTextSecondary),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _HomeWelcomeBanner extends StatelessWidget {
  final String provider;

  const _HomeWelcomeBanner({required this.provider});

  @override
  Widget build(BuildContext context) {
    final source = AnimeProviders.byId(provider);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.ytRed.withValues(alpha: 0.18),
            AppTheme.brandPurple.withValues(alpha: 0.11),
            AppTheme.ytSurface,
          ],
        ),
        border: Border.all(
          color: AppTheme.ytRed.withValues(alpha: 0.24),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SELAMAT DATANG DI RUANG ANIMEMU',
                  style: TextStyle(
                    color: AppTheme.brandCyan,
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.25,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Temukan cerita\nuntuk hari ini.',
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                    letterSpacing: -0.65,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  'Sumber aktif  •  ${source.name}',
                  style: const TextStyle(
                    color: AppTheme.ytTextSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              gradient: AppTheme.brandGradient,
              borderRadius: BorderRadius.circular(21),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.brandPurple.withValues(alpha: 0.26),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ],
      ),
    );
  }
}
