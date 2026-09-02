import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../widgets/anime_video_card.dart';

class ExploreScreen extends StatefulWidget {
  final String provider;
  final bool isActive;

  const ExploreScreen({
    super.key,
    required this.provider,
    this.isActive = true,
  });

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with SingleTickerProviderStateMixin {
  final _apiService = AnimeApiService();
  final _storage = StorageService();

  late TabController _tabController;
  bool _hasLoaded = false;
  bool _isScheduleLoading = false;
  bool _isGenreLoading = false;
  bool _scheduleLoaded = false;
  bool _genresLoaded = false;
  String? _scheduleError;
  String? _genreError;

  List<ScheduleDay> _schedules = [];
  List<GenreItem> _genres = [];
  String? _selectedGenre;
  String? _selectedGenreSlug;
  List<AnimeItem> _genreAnimeList = [];
  bool _isLoadingGenreAnime = false;
  bool _isLoadingMoreGenre = false;
  bool _genreHasMore = false;
  int _genrePage = 1;
  String? _genreAnimeError;
  int _loadGeneration = 0;
  int _genreGeneration = 0;
  int _browseGeneration = 0;
  AnimeBrowseCategory? _selectedBrowseCategory;
  List<AnimeItem> _browseAnimeList = [];
  bool _isBrowseLoading = false;
  bool _isBrowseLoadingMore = false;
  bool _browseHasMore = false;
  int _browsePage = 1;
  String? _browseError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: _storage.getExploreTabIndex(widget.provider),
    );
    _tabController.addListener(_onTabChanged);
    if (widget.isActive) _loadData();
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _loadGeneration++;
      _genreGeneration++;
      _browseGeneration++;
      _hasLoaded = false;
      _scheduleLoaded = false;
      _genresLoaded = false;
      _schedules = [];
      _genres = [];
      _selectedGenre = null;
      _selectedGenreSlug = null;
      _genreAnimeList = [];
      _genreAnimeError = null;
      _selectedBrowseCategory = null;
      _browseAnimeList = [];
      _browseError = null;
      _tabController.index = _storage.getExploreTabIndex(widget.provider);
      if (widget.isActive) _loadData();
    } else if (!oldWidget.isActive && widget.isActive && !_hasLoaded) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _genreGeneration++;
    _browseGeneration++;
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    _hasLoaded = true;
    await _loadCurrentTabIfNeeded();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging || !widget.isActive) return;
    _storage.setExploreTabIndex(widget.provider, _tabController.index);
    _loadCurrentTabIfNeeded();
  }

  Future<void> _loadCurrentTabIfNeeded() async {
    if (_tabController.index == 1 && !_genresLoaded) {
      await _loadGenres();
    } else if (_tabController.index == 2 && !_scheduleLoaded) {
      await _loadSchedule();
    }
  }

  Future<void> _loadSchedule() async {
    final generation = ++_loadGeneration;
    final provider = widget.provider;
    final config = AnimeProviders.byId(provider);
    _scheduleLoaded = true;
    setState(() {
      _isScheduleLoading = true;
      _scheduleError = null;
    });
    try {
      if (!config.supportsSchedule) {
        throw AnimeApiException('Jadwal belum tersedia untuk ${config.name}.');
      }
      final schedules = await _apiService.getScheduleForProvider(provider);
      if (mounted &&
          generation == _loadGeneration &&
          provider == widget.provider) {
        setState(() => _schedules = schedules);
      }
    } catch (error) {
      if (mounted &&
          generation == _loadGeneration &&
          provider == widget.provider) {
        setState(() => _scheduleError = AnimeApiService.readableError(error));
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _isScheduleLoading = false);
      }
    }
  }

  Future<void> _loadGenres() async {
    final generation = ++_genreGeneration;
    final provider = widget.provider;
    final config = AnimeProviders.byId(provider);
    _genresLoaded = true;
    setState(() {
      _isGenreLoading = true;
      _genreError = null;
    });
    try {
      if (!config.supportsGenres) {
        throw AnimeApiException(
          'Daftar genre belum tersedia untuk ${config.name}.',
        );
      }
      final genres = await _apiService.getGenresForProvider(provider);
      if (mounted &&
          generation == _genreGeneration &&
          provider == widget.provider) {
        setState(() => _genres = genres);
      }
    } catch (error) {
      if (mounted &&
          generation == _genreGeneration &&
          provider == widget.provider) {
        setState(() => _genreError = AnimeApiService.readableError(error));
      }
    } finally {
      if (mounted && generation == _genreGeneration) {
        setState(() => _isGenreLoading = false);
      }
    }
  }

  Future<void> _retrySchedule() async {
    final provider = widget.provider;
    setState(() {
      _isScheduleLoading = true;
      _scheduleError = null;
    });
    try {
      final schedules = await _apiService.getScheduleForProvider(
        provider,
        forceRefresh: true,
      );
      if (mounted && provider == widget.provider) {
        setState(() => _schedules = schedules);
      }
    } catch (e) {
      if (mounted && provider == widget.provider) {
        setState(() => _scheduleError = AnimeApiService.readableError(e));
      }
    } finally {
      if (mounted) setState(() => _isScheduleLoading = false);
    }
  }

  Future<void> _retryGenres() async {
    final provider = widget.provider;
    setState(() {
      _isGenreLoading = true;
      _genreError = null;
    });
    try {
      final genres = await _apiService.getGenresForProvider(
        provider,
        forceRefresh: true,
      );
      if (mounted && provider == widget.provider) {
        setState(() => _genres = genres);
      }
    } catch (e) {
      if (mounted && provider == widget.provider) {
        setState(() => _genreError = AnimeApiService.readableError(e));
      }
    } finally {
      if (mounted) setState(() => _isGenreLoading = false);
    }
  }

  Future<void> _loadGenreAnime(String genreSlug, String genreTitle) async {
    final generation = ++_genreGeneration;
    final provider = widget.provider;
    setState(() {
      _selectedGenre = genreTitle;
      _selectedGenreSlug = genreSlug;
      _isLoadingGenreAnime = true;
      _genreAnimeError = null;
      _genreAnimeList = [];
      _genrePage = 1;
      _genreHasMore =
          AnimeProviders.byId(provider).genrePathTemplate?.contains('{page}') ==
          true;
    });

    try {
      final list = await _apiService.getAnimeByGenreForProvider(
        genreSlug,
        provider: provider,
      );
      if (mounted &&
          generation == _genreGeneration &&
          provider == widget.provider) {
        setState(() {
          _genreAnimeList = list;
          _genreHasMore = _genreHasMore && list.isNotEmpty;
          _isLoadingGenreAnime = false;
        });
      }
    } catch (e) {
      if (mounted &&
          generation == _genreGeneration &&
          provider == widget.provider) {
        setState(() {
          _genreAnimeList = [];
          _genreAnimeError = AnimeApiService.readableError(e);
          _isLoadingGenreAnime = false;
        });
      }
    }
  }

  Future<void> _loadMoreGenre() async {
    final slug = _selectedGenreSlug;
    if (slug == null || !_genreHasMore || _isLoadingMoreGenre) return;
    final generation = _genreGeneration;
    final provider = widget.provider;
    final nextPage = _genrePage + 1;
    setState(() {
      _isLoadingMoreGenre = true;
      _genreAnimeError = null;
    });
    try {
      final incoming = await _apiService.getAnimeByGenreForProvider(
        slug,
        provider: provider,
        page: nextPage,
      );
      if (!mounted ||
          generation != _genreGeneration ||
          provider != widget.provider) {
        return;
      }
      final items = {
        for (final item in _genreAnimeList)
          '${item.provider}::${item.animeId}': item,
      };
      final before = items.length;
      for (final item in incoming) {
        items['${item.provider}::${item.animeId}'] = item;
      }
      setState(() {
        _genreAnimeList = items.values.toList();
        _genrePage = nextPage;
        _genreHasMore = incoming.isNotEmpty && items.length > before;
      });
    } catch (error) {
      if (mounted && generation == _genreGeneration) {
        setState(() => _genreAnimeError = AnimeApiService.readableError(error));
      }
    } finally {
      if (mounted && generation == _genreGeneration) {
        setState(() => _isLoadingMoreGenre = false);
      }
    }
  }

  Future<void> _selectBrowseCategory(
    AnimeBrowseCategory category, {
    bool forceRefresh = false,
  }) async {
    final generation = ++_browseGeneration;
    final provider = widget.provider;
    setState(() {
      _selectedBrowseCategory = category;
      _browseAnimeList = [];
      _browsePage = 1;
      _browseHasMore = category.supportsPagination;
      _browseError = null;
      _isBrowseLoading = true;
    });
    try {
      final list = await _apiService.getBrowseCategoryForProvider(
        category,
        provider: provider,
        forceRefresh: forceRefresh,
      );
      if (mounted &&
          generation == _browseGeneration &&
          provider == widget.provider) {
        setState(() {
          _browseAnimeList = list;
          _browseHasMore = category.supportsPagination && list.isNotEmpty;
          _isBrowseLoading = false;
        });
      }
    } catch (error) {
      if (mounted &&
          generation == _browseGeneration &&
          provider == widget.provider) {
        setState(() {
          _browseError = AnimeApiService.readableError(error);
          _isBrowseLoading = false;
        });
      }
    }
  }

  Future<void> _loadMoreBrowse() async {
    final category = _selectedBrowseCategory;
    if (category == null ||
        !category.supportsPagination ||
        !_browseHasMore ||
        _isBrowseLoadingMore) {
      return;
    }
    final generation = _browseGeneration;
    final provider = widget.provider;
    final nextPage = _browsePage + 1;
    setState(() {
      _isBrowseLoadingMore = true;
      _browseError = null;
    });
    try {
      final incoming = await _apiService.getBrowseCategoryForProvider(
        category,
        provider: provider,
        page: nextPage,
      );
      if (!mounted ||
          generation != _browseGeneration ||
          provider != widget.provider) {
        return;
      }
      final existing = {
        for (final item in _browseAnimeList)
          '${item.provider}::${item.animeId}': item,
      };
      final before = existing.length;
      for (final item in incoming) {
        existing['${item.provider}::${item.animeId}'] = item;
      }
      setState(() {
        _browseAnimeList = existing.values.toList();
        _browsePage = nextPage;
        _browseHasMore = incoming.isNotEmpty && existing.length > before;
      });
    } catch (error) {
      if (mounted && generation == _browseGeneration) {
        setState(() => _browseError = AnimeApiService.readableError(error));
      }
    } finally {
      if (mounted && generation == _browseGeneration) {
        setState(() => _isBrowseLoadingMore = false);
      }
    }
  }

  IconData _browseIcon(String id) {
    if (id.contains('movie') || id == 'film') return Icons.movie_outlined;
    if (id.contains('popular')) return Icons.local_fire_department_outlined;
    if (id.contains('completed')) return Icons.task_alt_rounded;
    if (id.contains('ongoing')) return Icons.live_tv_rounded;
    if (id.contains('jav') || id.contains('3d')) {
      return Icons.view_in_ar_rounded;
    }
    if (id.contains('donghua')) return Icons.animation_rounded;
    if (id.contains('latest') || id.contains('recent')) {
      return Icons.new_releases_outlined;
    }
    return Icons.auto_awesome_mosaic_outlined;
  }

  Widget _exploreTab(IconData icon, String label, bool compact) {
    if (compact) return Tab(text: label);
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 17), const SizedBox(width: 5), Text(label)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 58,
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppTheme.ytSurface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: AppTheme.ytBorder, width: 0.7),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compactTabs = constraints.maxWidth < 390;
              return TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AppTheme.ytTextPrimary,
                  borderRadius: BorderRadius.circular(13),
                ),
                labelColor: AppTheme.ytBackground,
                unselectedLabelColor: AppTheme.ytTextSecondary,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
                tabs: [
                  _exploreTab(Icons.explore_rounded, 'Kategori', compactTabs),
                  _exploreTab(Icons.grid_view_rounded, 'Genre', compactTabs),
                  _exploreTab(
                    Icons.calendar_month_rounded,
                    'Jadwal',
                    compactTabs,
                  ),
                ],
              );
            },
          ),
        ),

        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildBrowseView(),
              _buildGenresView(),
              _buildScheduleView(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBrowseView() {
    final categories = AnimeProviders.browseCategoriesFor(widget.provider);
    final config = AnimeProviders.byId(widget.provider);
    final selected = _selectedBrowseCategory;
    if (categories.isEmpty) {
      return _buildUnavailable(
        Icons.explore_off_outlined,
        'Kategori khusus belum tersedia untuk ${config.name}.',
      );
    }
    if (selected == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.ytSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.glassBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.touch_app_rounded, color: AppTheme.brandCyan),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Pilih kategori ${config.name}. Data baru dimuat setelah '
                    'kategori ditekan agar tidak memboroskan limit API.',
                    style: const TextStyle(
                      color: AppTheme.ytTextSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 2.05,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: categories.length,
            itemBuilder: (_, index) {
              final category = categories[index];
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _selectBrowseCategory(category),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  decoration: BoxDecoration(
                    color: AppTheme.glassSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _browseIcon(category.id),
                        color:
                            category.id.contains('jav') ||
                                category.id.contains('3d')
                            ? AppTheme.brandPurple
                            : AppTheme.ytRed,
                        size: 21,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          category.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
          decoration: const BoxDecoration(
            color: AppTheme.glassSurface,
            border: Border(bottom: BorderSide(color: AppTheme.glassBorder)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kembali ke kategori',
                onPressed: () {
                  _browseGeneration++;
                  setState(() {
                    _selectedBrowseCategory = null;
                    _browseAnimeList = [];
                    _browseError = null;
                  });
                },
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${config.name} • ${_browseAnimeList.length} konten',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang kategori',
                onPressed: _isBrowseLoading
                    ? null
                    : () => _selectBrowseCategory(selected, forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isBrowseLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.ytRed),
                )
              : _browseError != null && _browseAnimeList.isEmpty
              ? _buildTabError(
                  _browseError!,
                  () => _selectBrowseCategory(selected, forceRefresh: true),
                )
              : _browseAnimeList.isEmpty
              ? const Center(
                  child: Text(
                    'Belum ada konten pada kategori ini.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount:
                      _browseAnimeList.length +
                      (_browseHasMore ||
                              _isBrowseLoadingMore ||
                              _browseError != null
                          ? 1
                          : 0),
                  itemBuilder: (context, index) {
                    if (index < _browseAnimeList.length) {
                      return AnimeVideoCard(item: _browseAnimeList[index]);
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      child: _isBrowseLoadingMore
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: AppTheme.ytRed,
                              ),
                            )
                          : OutlinedButton.icon(
                              onPressed: _browseHasMore
                                  ? _loadMoreBrowse
                                  : () => _selectBrowseCategory(
                                      selected,
                                      forceRefresh: true,
                                    ),
                              icon: Icon(
                                _browseHasMore
                                    ? Icons.expand_more_rounded
                                    : Icons.refresh_rounded,
                              ),
                              label: Text(
                                _browseHasMore
                                    ? 'Muat halaman berikutnya'
                                    : 'Coba muat ulang',
                              ),
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildScheduleView() {
    final config = AnimeProviders.byId(widget.provider);
    if (!config.supportsSchedule) {
      return _buildUnavailable(
        Icons.calendar_month_outlined,
        'Jadwal belum tersedia untuk ${config.name}.',
      );
    }
    if (_isScheduleLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.ytRed),
      );
    }
    if (_scheduleError != null) {
      return _buildTabError(_scheduleError!, _retrySchedule);
    }
    if (_schedules.isEmpty) {
      return const Center(
        child: Text(
          'Jadwal rilis tidak tersedia',
          style: TextStyle(color: AppTheme.ytTextSecondary),
        ),
      );
    }

    return DefaultTabController(
      length: _schedules.length,
      child: Column(
        children: [
          // Day Pills (Senin, Selasa, etc.)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: AppTheme.ytRed,
              ),
              labelColor: Colors.white,
              unselectedLabelColor: AppTheme.ytTextSecondary,
              dividerColor: Colors.transparent,
              labelPadding: const EdgeInsets.symmetric(horizontal: 14),
              tabs: _schedules.map((s) => Tab(text: s.day)).toList(),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: _schedules.map((s) {
                if (s.animeList.isEmpty) {
                  return Center(
                    child: Text(
                      'Tidak ada jadwal untuk hari ${s.day}',
                      style: const TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: s.animeList.length,
                  itemBuilder: (context, index) {
                    return AnimeVideoCard(item: s.animeList[index]);
                  },
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenresView() {
    final config = AnimeProviders.byId(widget.provider);
    if (!config.supportsGenres) {
      return _buildUnavailable(
        Icons.category_outlined,
        'Jelajah genre belum tersedia untuk ${config.name}.',
      );
    }
    if (_isGenreLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.ytRed),
      );
    }
    if (_genreError != null) {
      return _buildTabError(_genreError!, _retryGenres);
    }
    if (_selectedGenre != null) {
      // Show selected genre list
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: AppTheme.ytSurface,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back,
                    color: AppTheme.ytTextPrimary,
                  ),
                  onPressed: () {
                    _genreGeneration++;
                    setState(() {
                      _selectedGenre = null;
                      _selectedGenreSlug = null;
                      _genreAnimeError = null;
                      _genreAnimeList = [];
                    });
                  },
                ),
                const SizedBox(width: 8),
                Text(
                  'Genre: $_selectedGenre',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.ytTextPrimary,
                  ),
                ),
                const Spacer(),
                if (!_isLoadingGenreAnime)
                  Text(
                    '${_genreAnimeList.length} Judul',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytTextSecondary,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _isLoadingGenreAnime
                ? const Center(
                    child: CircularProgressIndicator(color: AppTheme.ytRed),
                  )
                : _genreAnimeError != null && _genreAnimeList.isEmpty
                ? _buildTabError(
                    _genreAnimeError!,
                    () => _loadGenreAnime(_selectedGenreSlug!, _selectedGenre!),
                  )
                : _genreAnimeList.isEmpty
                ? const Center(
                    child: Text(
                      'Tidak ada anime pada genre ini.',
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount:
                        _genreAnimeList.length +
                        (_genreHasMore ||
                                _isLoadingMoreGenre ||
                                _genreAnimeError != null
                            ? 1
                            : 0),
                    itemBuilder: (context, index) {
                      if (index < _genreAnimeList.length) {
                        return AnimeVideoCard(item: _genreAnimeList[index]);
                      }
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        child: _isLoadingMoreGenre
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: AppTheme.ytRed,
                                ),
                              )
                            : OutlinedButton.icon(
                                onPressed: _genreHasMore
                                    ? _loadMoreGenre
                                    : () => _loadGenreAnime(
                                        _selectedGenreSlug!,
                                        _selectedGenre!,
                                      ),
                                icon: Icon(
                                  _genreHasMore
                                      ? Icons.expand_more_rounded
                                      : Icons.refresh_rounded,
                                ),
                                label: Text(
                                  _genreHasMore
                                      ? 'Muat halaman berikutnya'
                                      : 'Coba muat ulang',
                                ),
                              ),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    // Show Grid of all available genres
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 2.4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _genres.length,
      itemBuilder: (context, index) {
        final genre = _genres[index];
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _loadGenreAnime(genre.genreId, genre.title),
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.ytSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.ytBorder, width: 0.7),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.tag, color: AppTheme.ytRed, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    genre.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.ytTextPrimary,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios,
                  size: 12,
                  color: AppTheme.ytTextSecondary,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabError(String message, Future<void> Function() onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: AppTheme.ytRed, size: 48),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.ytTextSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ytRed,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailable(IconData icon, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppTheme.ytTextTertiary, size: 52),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tidak ada request pengganti yang dijalankan agar data antar-sumber tidak tercampur.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.ytTextSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
