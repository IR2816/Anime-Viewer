import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/shimmer_loading.dart';

class SearchScreen extends StatefulWidget {
  final String initialProvider;

  const SearchScreen({super.key, this.initialProvider = 'otakudesu'});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _apiService = AnimeApiService();
  final _storage = StorageService();
  final _controller = TextEditingController();

  late String _provider;
  bool _isLoading = false;
  String? _errorMessage;
  List<AnimeItem> _results = [];
  bool _hasSearched = false;

  final List<String> _trendingKeywords = [
    'One Piece',
    'Solo Leveling',
    'Kimetsu no Yaiba',
    'Jujutsu Kaisen',
    'Bleach',
    'Naruto',
    'Tomb Raider King',
    'Re:Zero',
  ];

  @override
  void initState() {
    super.initState();
    _provider = widget.initialProvider;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _hasSearched = true;
    });

    _controller.text = clean;
    _storage.addSearchQuery(clean);

    try {
      final list = await _apiService.searchAnime(clean, provider: _provider);
      if (mounted) {
        setState(() {
          _results = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = AnimeApiService.readableError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _storage.getSearchHistory();

    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.ytSurface,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.ytTextPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Container(
          height: 40,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: AppTheme.ytSurfaceElevated,
            borderRadius: BorderRadius.circular(20),
          ),
          child: TextField(
            controller: _controller,
            autofocus: true,
            style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Cari anime di ${_provider.toUpperCase()}...',
              hintStyle: const TextStyle(
                color: AppTheme.ytTextTertiary,
                fontSize: 13,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear,
                        size: 18,
                        color: AppTheme.ytTextSecondary,
                      ),
                      onPressed: () {
                        _controller.clear();
                        setState(() {
                          _hasSearched = false;
                          _results = [];
                        });
                      },
                    )
                  : null,
            ),
            onSubmitted: _performSearch,
            onChanged: (_) => setState(() {}),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: AppTheme.ytRed),
            onPressed: () => _performSearch(_controller.text),
          ),
        ],
      ),
      body: _isLoading
          ? ListView(
              children: const [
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
                      Icons.search_off,
                      color: AppTheme.ytRed,
                      size: 50,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => _performSearch(_controller.text),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ytRed,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Cari Ulang'),
                    ),
                  ],
                ),
              ),
            )
          : _hasSearched
          ? _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.movie_filter_outlined,
                            size: 64,
                            color: AppTheme.ytTextTertiary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Tidak ditemukan hasil untuk "${_controller.text}"',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.ytTextPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Coba gunakan kata kunci lain atau ganti provider API di pengaturan.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.ytTextSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      return AnimeVideoCard(item: _results[index]);
                    },
                  )
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                // Trending keywords suggestions
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: const Text(
                    'Pencarian Populer & Trending',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.ytTextPrimary,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _trendingKeywords.map((kw) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _performSearch(kw),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.ytSurfaceElevated,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppTheme.ytBorder,
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.trending_up,
                                size: 14,
                                color: AppTheme.ytRed,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                kw,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.ytTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                if (history.isNotEmpty) ...[
                  const Divider(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Riwayat Pencarian',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        InkWell(
                          onTap: () async {
                            await _storage.clearSearchHistory();
                            setState(() {});
                          },
                          child: const Text(
                            'Hapus Semua',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.ytRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...history.map((q) {
                    return ListTile(
                      leading: const Icon(
                        Icons.history,
                        color: AppTheme.ytTextSecondary,
                        size: 20,
                      ),
                      title: Text(
                        q,
                        style: const TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 13,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.north_west,
                        color: AppTheme.ytTextTertiary,
                        size: 16,
                      ),
                      onTap: () => _performSearch(q),
                    );
                  }),
                ],
              ],
            ),
    );
  }
}
