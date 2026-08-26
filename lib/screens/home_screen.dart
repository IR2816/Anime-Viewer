import 'package:flutter/material.dart';
import '../models/anime_model.dart';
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

  List<String> get _categories {
    if (widget.provider == 'samehadaku') {
      return const ['Semua', 'Ongoing', 'Completed', 'Populer'];
    }
    if (widget.provider == 'donghua') {
      return const ['Semua', 'Populer'];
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
      _selectedCategory = 'Semua';
      _fetchHomeData();
    }
  }

  Future<void> _fetchHomeData({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.provider == 'samehadaku') {
        final res = await _apiService.getSamehadakuHome(
          forceRefresh: forceRefresh,
        );
        _ongoingList = (res['recent'] as List<AnimeItem>?) ?? [];
        _completedList = (res['movie'] as List<AnimeItem>?) ?? [];
        _shortsList = (res['top10'] as List<AnimeItem>?) ?? [];
      } else if (widget.provider == 'donghua') {
        final res = await _apiService.getDonghuaHome(
          forceRefresh: forceRefresh,
        );
        _ongoingList = res;
        _completedList = [];
        _shortsList = res.length > 5 ? res.sublist(0, 5) : res;
      } else {
        // Otakudesu default
        final res = await _apiService.getOtakudesuHome(
          forceRefresh: forceRefresh,
        );
        _ongoingList = (res['ongoing'] as List<AnimeItem>?) ?? [];
        _completedList = (res['completed'] as List<AnimeItem>?) ?? [];
        _shortsList = _ongoingList.length > 5
            ? _ongoingList.sublist(0, 5)
            : _ongoingList;
      }

      _applyFilter(_selectedCategory);

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = AnimeApiService.readableError(e);
        });
      }
    }
  }

  void _onSelectCategory(String cat) async {
    setState(() => _selectedCategory = cat);

    if (cat == 'Semua' ||
        cat == 'Ongoing' ||
        cat == 'Completed' ||
        cat == 'Populer') {
      _applyFilter(cat);
      return;
    }

    // Otherwise fetch by genre
    setState(() => _isLoading = true);
    try {
      final list = await _apiService.getAnimeByGenre(cat.toLowerCase());
      if (mounted) {
        setState(() {
          _filteredList = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _filteredList = [];
          _isLoading = false;
        });
      }
    }
  }

  void _applyFilter(String cat) {
    if (cat == 'Ongoing') {
      _filteredList = _ongoingList;
    } else if (cat == 'Completed') {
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
                    children: [
                      if (_selectedCategory == 'Semua')
                        ContinueWatchingShelf(items: _continueWatching),

                      // YouTube Shorts / Spotlight shelf on 'Semua' or 'Populer'
                      if (_selectedCategory == 'Semua' &&
                          _shortsList.isNotEmpty)
                        ShortsShelf(
                          items: _shortsList,
                          title: 'Trending & Spotlight',
                        ),

                      // Section Title
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Row(
                          children: [
                            Text(
                              _selectedCategory == 'Semua'
                                  ? 'Rilis Episode Terbaru (${widget.provider.toUpperCase()})'
                                  : 'Kategori: $_selectedCategory',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.ytTextPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${_filteredList.length} Anime',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.ytTextSecondary,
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
