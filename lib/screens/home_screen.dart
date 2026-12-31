import 'package:flutter/material.dart';

import 'local_library_screen.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../widgets/continue_watching_shelf.dart';
import '../widgets/yt_filter_chips.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/shorts_shelf.dart';
import '../widgets/featured_anime.dart';
import '../widgets/shimmer_loading.dart';

class HomeScreen extends StatefulWidget {
  final String provider;

  const HomeScreen({super.key, required this.provider});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _apiService = AnimeApiService();
  final _storage = StorageService();
  final _scrollController = ScrollController();

  static const _pageRevealSize = 10;

  bool _isLoading = true;
  String? _errorMessage;

  List<AnimeItem> _ongoingList = [];
  List<AnimeItem> _completedList = [];
  List<AnimeItem> _filteredList = [];
  List<AnimeItem> _shortsList = [];
  int _visibleItemCount = _pageRevealSize;
  int _nextPage = 2;
  bool _isLoadingMore = false;
  bool _hasMoreRemote = true;
  String? _loadMoreError;
  int _loadGeneration = 0;
  int _categoryGeneration = 0;
  double _restoredScrollOffset = 0;
  int _restoredVisibleItemCount = _pageRevealSize;
  bool _scrollRestored = false;

  List<String> get _categories {
    if (AnimeProviders.byId(widget.provider).downloadOnly) {
      return const ['Semua', 'Terbaru'];
    }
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
    WidgetsBinding.instance.addObserver(this);
    _restoreLocalPageState(widget.provider);
    _storage.addListener(_onLocalDataChanged);
    _scrollController.addListener(_onScroll);
    _fetchHomeData();
  }

  @override
  void dispose() {
    _saveLocalPageState(widget.provider);
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration++;
    _categoryGeneration++;
    _storage.removeListener(_onLocalDataChanged);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _saveLocalPageState(widget.provider);
    }
  }

  void _restoreLocalPageState(String provider) {
    final state = _storage.getHomePageState(provider);
    final category = state['category']?.toString();
    _selectedCategory = category != null && _categories.contains(category)
        ? category
        : 'Semua';
    _restoredScrollOffset = switch (state['scrollOffset']) {
      num value => value.toDouble().clamp(0, 1000000),
      _ => 0,
    };
    _restoredVisibleItemCount = switch (state['visibleItemCount']) {
      num value => value.toInt().clamp(_pageRevealSize, 200),
      _ => _pageRevealSize,
    };
    _scrollRestored = false;
  }

  void _saveLocalPageState(String provider) {
    final offset = _scrollController.hasClients
        ? _scrollController.offset
        : _restoredScrollOffset;
    _storage.saveHomePageState(
      provider,
      category: _selectedCategory,
      scrollOffset: offset,
      visibleItemCount: _visibleItemCount,
    );
  }

  void _restoreScrollAfterLayout() {
    if (_scrollRestored || _restoredScrollOffset <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients || _scrollRestored) return;
      _scrollRestored = true;
      _scrollController.jumpTo(
        _restoredScrollOffset.clamp(
          0,
          _scrollController.position.maxScrollExtent,
        ),
      );
    });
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
      _saveLocalPageState(oldWidget.provider);
      _loadGeneration++;
      _categoryGeneration++;
      _restoreLocalPageState(widget.provider);
      _resetPagination();
      _fetchHomeData();
    }
  }

  Future<void> _fetchHomeData({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    final provider = widget.provider;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _resetPagination();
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
        final rawFeatured = result['featured'] ?? [];
        final featuredWithPoster = rawFeatured
            .where((item) => item.poster.trim().isNotEmpty)
            .toList();
        if (featuredWithPoster.isNotEmpty) {
          _shortsList = featuredWithPoster;
        } else {
          final fallbackWithPoster = [
            ..._ongoingList,
            ..._completedList,
          ].where((item) => item.poster.trim().isNotEmpty).take(10).toList();
          _shortsList = fallbackWithPoster.isNotEmpty
              ? fallbackWithPoster
              : rawFeatured;
        }
        _applyFilter(_selectedCategory);
        _visibleItemCount = _restoredVisibleItemCount.clamp(
          _pageRevealSize,
          _filteredList.length < _pageRevealSize
              ? _pageRevealSize
              : _filteredList.length,
        );
        _isLoading = false;
      });
      _restoreScrollAfterLayout();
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
    setState(() {
      _selectedCategory = cat;
      _visibleItemCount = _pageRevealSize;
      _loadMoreError = null;
    });
    _storage.saveHomePageState(
      widget.provider,
      category: cat,
      scrollOffset: 0,
      visibleItemCount: _pageRevealSize,
    );

    if (cat == 'Semua' ||
        cat == 'Ongoing' ||
        cat == 'Terbaru' ||
        cat == 'Completed' ||
        cat == 'Lainnya' ||
        cat == 'Populer') {
      _applyFilter(cat);
      if (mounted) setState(() {});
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
          _visibleItemCount = _pageRevealSize;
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

  void _resetPagination() {
    _visibleItemCount = _pageRevealSize;
    _nextPage = 2;
    _isLoadingMore = false;
    _hasMoreRemote = true;
    _loadMoreError = null;
  }

  bool get _usesHomeFeed => const {
    'Semua',
    'Ongoing',
    'Terbaru',
    'Completed',
    'Lainnya',
    'Populer',
  }.contains(_selectedCategory);

  bool get _supportsRemotePagination =>
      _usesHomeFeed &&
      AnimeProviders.byId(widget.provider).supportsHomePagination;

  List<AnimeItem> get _visibleItems =>
      _filteredList.take(_visibleItemCount).toList(growable: false);

  void _onScroll() {
    if (!_scrollController.hasClients ||
        _isLoading ||
        _scrollController.position.extentAfter > 520) {
      return;
    }
    if (_visibleItemCount < _filteredList.length) {
      setState(() {
        _visibleItemCount = (_visibleItemCount + _pageRevealSize).clamp(
          0,
          _filteredList.length,
        );
      });
      return;
    }
    _loadNextPage();
  }

  Future<void> _loadNextPage() async {
    if (!_supportsRemotePagination ||
        !_hasMoreRemote ||
        _isLoadingMore ||
        _isLoading) {
      return;
    }
    final provider = widget.provider;
    final generation = _loadGeneration;
    final requestedPage = _nextPage;
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });
    try {
      final result = await _apiService.getHomeForProvider(
        provider,
        page: requestedPage,
      );
      if (!mounted ||
          generation != _loadGeneration ||
          provider != widget.provider) {
        return;
      }
      final addedPrimary = _appendUnique(
        _ongoingList,
        result['primary'] ?? const [],
      );
      final addedSecondary = _appendUnique(
        _completedList,
        result['secondary'] ?? const [],
      );
      final addedFeatured = _appendUnique(
        _shortsList,
        result['featured'] ?? const [],
      );
      setState(() {
        _applyFilter(_selectedCategory);
        final added = addedPrimary + addedSecondary + addedFeatured;
        _hasMoreRemote = added > 0;
        if (added > 0) _nextPage++;
        _visibleItemCount = (_visibleItemCount + _pageRevealSize).clamp(
          0,
          _filteredList.length,
        );
        _isLoadingMore = false;
      });
    } catch (e) {
      if (mounted &&
          generation == _loadGeneration &&
          provider == widget.provider) {
        setState(() {
          _isLoadingMore = false;
          _loadMoreError = AnimeApiService.readableError(e);
        });
      }
    }
  }

  int _appendUnique(List<AnimeItem> target, List<AnimeItem> incoming) {
    final seen = target
        .map((item) => '${item.provider}::${item.animeId}')
        .toSet();
    var added = 0;
    for (final item in incoming) {
      if (seen.add('${item.provider}::${item.animeId}')) {
        target.add(item);
        added++;
      }
    }
    return added;
  }

  @override
  Widget build(BuildContext context) {
    final sectionOrder = _selectedCategory == 'Semua'
        ? StorageService().getHomeSectionOrder()
        : const <String>['feed'];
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
                    children: [
                      if (_selectedCategory == 'Semua')
                        const FeaturedAnimeSkeleton(),
                      if (_selectedCategory == 'Semua')
                        const ShortsShelfSkeleton(),
                      const YtVideoCardSkeleton(),
                      const YtVideoCardSkeleton(),
                      const YtVideoCardSkeleton(),
                    ],
                  )
                : _errorMessage != null
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.ytSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: AppTheme.ytBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: AppTheme.ytRed.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppTheme.ytRed.withValues(alpha: 0.3),
                                ),
                              ),
                              child: const Icon(
                                Icons.wifi_off_rounded,
                                color: AppTheme.ytRed,
                                size: 32,
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Gagal Memuat Feed',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ytTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.ytTextSecondary,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 22),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _fetchHomeData(forceRefresh: true),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Muat Ulang Feed'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.ytRed,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(200, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LocalLibraryScreen(),
                                ),
                              ),
                              icon: const Icon(
                                Icons.offline_pin_outlined,
                                size: 18,
                              ),
                              label: const Text('Buka koleksi & video offline'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.brandCyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.only(bottom: 18),
                    children: [
                      if (_selectedCategory == 'Semua' &&
                          _filteredList.isNotEmpty)
                        FeaturedAnime(item: _filteredList.first),
                      for (final section in sectionOrder)
                        ...switch (section) {
                          'continue' => <Widget>[
                            ContinueWatchingShelf(items: _continueWatching),
                          ],
                          'spotlight' => <Widget>[
                            if (_shortsList.isNotEmpty)
                              ShortsShelf(
                                items: _shortsList,
                                title: 'Pilihan Minggu Ini',
                              ),
                          ],
                          'feed' => <Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                18,
                                14,
                                12,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 4,
                                    height: 32,
                                    margin: const EdgeInsets.only(right: 12),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          AppTheme.ytRed,
                                          AppTheme.brandPurple,
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      ),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _selectedCategory == 'Semua'
                                              ? 'Baru Dirilis'
                                              : _selectedCategory,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                            color: AppTheme.ytTextPrimary,
                                            letterSpacing: -0.5,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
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
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.ytRed.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AppTheme.ytRed.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '${_visibleItems.length}/${_filteredList.length}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: AppTheme.ytRed,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_filteredList.isNotEmpty)
                              ..._visibleItems.map(
                                (item) => AnimeVideoCard(item: item),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 40),
                                child: Center(
                                  child: Text(
                                    'Tidak ada anime pada kategori ini.',
                                    style: TextStyle(
                                      color: AppTheme.ytTextSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            if (_isLoadingMore)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            else if (_loadMoreError != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  24,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'Halaman berikutnya belum termuat. Data yang sudah ada tetap aman.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppTheme.ytTextSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _loadNextPage,
                                      child: const Text('Coba lagi'),
                                    ),
                                  ],
                                ),
                              )
                            else if (_filteredList.isNotEmpty &&
                                _visibleItemCount >= _filteredList.length &&
                                (!_supportsRemotePagination || !_hasMoreRemote))
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: Text(
                                    'Semua rilisan yang tersedia sudah ditampilkan.',
                                    style: TextStyle(
                                      color: AppTheme.ytTextTertiary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                          _ => const <Widget>[],
                        },
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
