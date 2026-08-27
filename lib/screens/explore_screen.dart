import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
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

  late TabController _tabController;
  bool _isLoading = true;
  bool _hasLoaded = false;
  bool _isScheduleLoading = false;
  bool _isGenreLoading = false;
  String? _scheduleError;
  String? _genreError;

  List<ScheduleDay> _schedules = [];
  List<GenreItem> _genres = [];
  String? _selectedGenre;
  List<AnimeItem> _genreAnimeList = [];
  bool _isLoadingGenreAnime = false;
  int _loadGeneration = 0;
  int _genreGeneration = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.isActive) _loadData();
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _loadGeneration++;
      _genreGeneration++;
      _hasLoaded = false;
      _schedules = [];
      _genres = [];
      _selectedGenre = null;
      _genreAnimeList = [];
      if (widget.isActive) _loadData();
    } else if (!oldWidget.isActive && widget.isActive && !_hasLoaded) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _genreGeneration++;
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final generation = ++_loadGeneration;
    final provider = widget.provider;
    final config = AnimeProviders.byId(provider);
    _hasLoaded = true;
    setState(() {
      _isLoading = true;
      _scheduleError = null;
      _genreError = null;
    });

    List<ScheduleDay> schedules = [];
    List<GenreItem> genres = [];
    String? scheduleError;
    String? genreError;
    if (config.supportsSchedule) {
      try {
        schedules = await _apiService.getScheduleForProvider(provider);
      } catch (e) {
        scheduleError = AnimeApiService.readableError(e);
      }
    } else {
      scheduleError = 'Jadwal belum tersedia untuk ${config.name}.';
    }
    if (config.supportsGenres) {
      try {
        genres = await _apiService.getGenresForProvider(provider);
      } catch (e) {
        genreError = AnimeApiService.readableError(e);
      }
    } else {
      genreError = 'Daftar genre belum tersedia untuk ${config.name}.';
    }

    if (mounted &&
        generation == _loadGeneration &&
        provider == widget.provider) {
      setState(() {
        _schedules = schedules;
        _genres = genres;
        _scheduleError = scheduleError;
        _genreError = genreError;
        _isLoading = false;
      });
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
      _isLoadingGenreAnime = true;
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
          _isLoadingGenreAnime = false;
        });
      }
    } catch (e) {
      if (mounted &&
          generation == _genreGeneration &&
          provider == widget.provider) {
        setState(() {
          _genreAnimeList = [];
          _isLoadingGenreAnime = false;
        });
      }
    }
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
          child: TabBar(
            controller: _tabController,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(
              gradient: AppTheme.brandGradient,
              borderRadius: BorderRadius.circular(13),
            ),
            labelColor: AppTheme.ytTextPrimary,
            unselectedLabelColor: AppTheme.ytTextSecondary,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 11,
            ),
            tabs: const [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_month_rounded, size: 18),
                    SizedBox(width: 7),
                    Text('Jadwal'),
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.grid_view_rounded, size: 18),
                    SizedBox(width: 7),
                    Text('Genre'),
                  ],
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.ytRed),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Weekly Schedule
                    _buildScheduleView(),

                    // Tab 2: Genres Grid & Filter
                    _buildGenresView(),
                  ],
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
                  onPressed: () => setState(() => _selectedGenre = null),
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
                : _genreAnimeList.isEmpty
                ? const Center(
                    child: Text(
                      'Tidak ada anime pada genre ini.',
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _genreAnimeList.length,
                    itemBuilder: (context, index) {
                      return AnimeVideoCard(item: _genreAnimeList[index]);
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
              gradient: LinearGradient(
                colors: [AppTheme.ytSurfaceElevated, AppTheme.ytSurface],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.ytBorder, width: 0.5),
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
