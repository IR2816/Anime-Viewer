import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../models/jikan_anime_info.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/jikan_info_modal.dart';
import '../widgets/provider_picker_sheet.dart';
import '../widgets/shimmer_loading.dart';
import 'offline_player_screen.dart';
import '../utils/download_file_type.dart';

enum SearchTarget { streaming, jikanInfo }

class SearchScreen extends StatefulWidget {
  final String initialProvider;

  const SearchScreen({super.key, this.initialProvider = 'otakudesu'});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _popularKeywords = <String>[
    'One Piece',
    'Solo Leveling',
    'Kimetsu no Yaiba',
    'Demon Slayer',
    'Jujutsu Kaisen',
    'Sousou no Frieren',
    'Bleach',
    'Naruto',
    'Dragon Ball',
    'Attack on Titan',
    'Shingeki no Kyojin',
    'My Hero Academia',
    'Boku no Hero Academia',
    'Chainsaw Man',
    'Spy x Family',
    'Re:Zero',
    'Tensei Shitara Slime',
    'Mushoku Tensei',
    'DanDaDan',
    'Blue Lock',
    'Kaiju No. 8',
    'Wind Breaker',
    'Oshi no Ko',
    'Shangri-La Frontier',
    'Battle Through the Heavens',
    'Renegade Immortal',
    'Soul Land',
    'Perfect World',
    'Tomb Raider King',
    'Hunter x Hunter',
    'Black Clover',
    'Dr. Stone',
    'Vinland Saga',
    'Overlord',
    'The Eminence in Shadow',
    'Kage no Jitsuryokusha',
  ];

  final _apiService = AnimeApiService();
  final _storage = StorageService();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  late String _provider;
  SearchTarget _searchTarget = SearchTarget.streaming;
  bool _isLoading = false;
  String? _errorMessage;
  List<AnimeItem> _results = [];
  List<JikanAnimeInfo> _jikanResults = [];
  bool _hasSearched = false;
  String _draftQuery = '';
  String? _lastSuccessfulQuery;
  String? _lastSuccessfulProvider;
  SearchTarget? _lastSuccessfulTarget;
  int _searchGeneration = 0;
  List<TaskRecord> _offlineRecords = const [];

  @override
  void initState() {
    super.initState();
    _provider = AnimeProviders.isSelectable(widget.initialProvider)
        ? widget.initialProvider
        : AnimeProviders.fallbackId;
    _loadOfflineRecords();
  }

  Future<void> _loadOfflineRecords() async {
    if (kIsWeb) return;
    try {
      final records = await _apiService.getDownloadRecords();
      if (!mounted) return;
      setState(() {
        _offlineRecords = records
            .where(
              (record) =>
                  record.status == TaskStatus.complete &&
                  _apiService.downloadContentError(record.task) == null,
            )
            .toList();
      });
    } catch (_) {
      // Pencarian online/lokal lain tetap bekerja bila downloader tidak ada.
    }
  }

  Map<String, dynamic> _downloadMetadata(Task task) {
    try {
      return Map<String, dynamic>.from(json.decode(task.metaData) as Map);
    } catch (_) {
      return const {};
    }
  }

  List<TaskRecord> get _offlineMatches {
    final query = _draftQuery.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return _offlineRecords.where((record) {
      final metadata = _downloadMetadata(record.task);
      return [
        metadata['title'],
        metadata['quality'],
        metadata['provider'],
        record.task.filename,
      ].any((value) => value?.toString().toLowerCase().contains(query) == true);
    }).toList();
  }

  Future<void> _openOfflineRecord(TaskRecord record) async {
    final path = _apiService.downloadPublicPath(record.task);
    final metadata = _downloadMetadata(record.task);
    if (isPlayableDownload(record.task.filename, metadata) &&
        path != null &&
        path.startsWith('content://') &&
        mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OfflinePlayerScreen(
            title: metadata['title']?.toString() ?? record.task.displayName,
            fileUri: path,
          ),
        ),
      );
      return;
    }
    final opened = await _apiService.openDownload(record.task);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('File offline tidak ditemukan atau belum dapat dibuka.'),
      ),
    );
  }

  @override
  void dispose() {
    _searchGeneration++;
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    final clean = query.trim();
    if (clean.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Masukkan minimal 2 karakter untuk mencari.'),
        ),
      );
      return;
    }

    if (!_isLoading &&
        _errorMessage == null &&
        _lastSuccessfulQuery?.toLowerCase() == clean.toLowerCase() &&
        _lastSuccessfulProvider == _provider &&
        _lastSuccessfulTarget == _searchTarget) {
      _focusNode.unfocus();
      return;
    }

    final requestGeneration = ++_searchGeneration;
    final requestProvider = _provider;
    final requestTarget = _searchTarget;
    _setControllerText(clean);
    _focusNode.unfocus();

    setState(() {
      _draftQuery = clean;
      _isLoading = true;
      _errorMessage = null;
      _hasSearched = true;
    });

    try {
      try {
        await _storage.addSearchQuery(clean);
      } catch (_) {
        // Kegagalan penyimpanan lokal tidak boleh menggagalkan pencarian API.
      }
      if (requestTarget == SearchTarget.jikanInfo) {
        final list = await _apiService.searchJikanAnime(clean, limit: 20);
        if (!mounted || requestGeneration != _searchGeneration) return;
        setState(() {
          _jikanResults = list;
          _results = [];
          _isLoading = false;
          _lastSuccessfulQuery = clean;
          _lastSuccessfulProvider = requestProvider;
          _lastSuccessfulTarget = requestTarget;
        });
      } else {
        final list = await _apiService.searchAnime(
          clean,
          provider: requestProvider,
        );
        if (!mounted || requestGeneration != _searchGeneration) return;
        setState(() {
          _results = list;
          _jikanResults = [];
          _isLoading = false;
          _lastSuccessfulQuery = clean;
          _lastSuccessfulProvider = requestProvider;
          _lastSuccessfulTarget = requestTarget;
        });
      }
    } catch (error) {
      if (!mounted || requestGeneration != _searchGeneration) return;
      setState(() {
        _results = [];
        _jikanResults = [];
        _isLoading = false;
        _errorMessage = AnimeApiService.readableError(error);
      });
    }
  }

  void _setControllerText(String value) {
    if (_controller.text == value) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _onQueryChanged(String value) {
    final clean = value.trim();
    final matchesVisibleResult =
        _hasSearched &&
        _lastSuccessfulQuery?.toLowerCase() == clean.toLowerCase() &&
        _lastSuccessfulProvider == _provider &&
        _lastSuccessfulTarget == _searchTarget;

    setState(() {
      _draftQuery = value;
      if (!matchesVisibleResult) {
        _searchGeneration++;
        _hasSearched = false;
        _isLoading = false;
        _errorMessage = null;
        _results = [];
        _jikanResults = [];
      }
    });
  }

  void _clearQuery() {
    _searchGeneration++;
    _controller.clear();
    setState(() {
      _draftQuery = '';
      _hasSearched = false;
      _isLoading = false;
      _errorMessage = null;
      _results = [];
      _jikanResults = [];
      _lastSuccessfulQuery = null;
      _lastSuccessfulProvider = null;
      _lastSuccessfulTarget = null;
    });
    _focusNode.requestFocus();
  }

  Future<void> _changeProvider(String provider) async {
    if (provider == _provider) return;
    final shouldRepeatSearch =
        _hasSearched && _controller.text.trim().length >= 2;
    _searchGeneration++;
    setState(() {
      _provider = provider;
      _hasSearched = false;
      _isLoading = false;
      _errorMessage = null;
      _results = [];
      _lastSuccessfulQuery = null;
      _lastSuccessfulProvider = null;
      _lastSuccessfulTarget = null;
    });
    if (shouldRepeatSearch) {
      await _performSearch(_controller.text);
    }
  }

  Future<void> _openProviderPicker() async {
    final selected = await showProviderPicker(
      context,
      currentProvider: _provider,
    );
    if (selected != null) await _changeProvider(selected);
  }

  List<String> _localSuggestions(
    List<String> history, {
    List<AnimeItem> localItems = const [],
  }) {
    final clean = _draftQuery.trim().toLowerCase();
    if (clean.isEmpty) return [];

    final tokens = clean
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    final offlineTitles = _offlineMatches
        .map(
          (record) =>
              _downloadMetadata(record.task)['title']?.toString().trim() ?? '',
        )
        .where((title) => title.isNotEmpty);

    final seen = <String>{};
    final scored = <({String text, int score})>[];
    final pool = <String>[
      ...history,
      ...localItems.map((item) => item.title.trim()),
      ...offlineTitles,
      ..._popularKeywords,
    ];

    for (final candidate in pool) {
      final trimmed = candidate.trim();
      if (trimmed.isEmpty) continue;
      final normalized = trimmed.toLowerCase();
      if (!seen.add(normalized)) continue;

      int score = 0;
      if (normalized == clean) {
        score = 100;
      } else if (normalized.startsWith(clean)) {
        score = 80;
      } else if (normalized.contains(' $clean')) {
        score = 65;
      } else if (normalized.contains(clean)) {
        score = 50;
      } else if (tokens.length > 1 &&
          tokens.every((token) => normalized.contains(token))) {
        score = 35;
      }

      if (score > 0) {
        if (history.any((item) => item.toLowerCase() == normalized)) {
          score += 5;
        }
        scored.add((text: trimmed, score: score));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.text.length.compareTo(b.text.length);
    });
    return scored.take(10).map((entry) => entry.text).toList();
  }

  Widget _buildHighlightedSuggestion(String text, String query) {
    final clean = query.trim();
    if (clean.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 14),
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = clean.toLowerCase();
    final index = lowerText.indexOf(lowerQuery);
    if (index < 0) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 14),
      );
    }
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(color: AppTheme.ytTextSecondary, fontSize: 14),
        children: [
          if (index > 0) TextSpan(text: text.substring(0, index)),
          TextSpan(
            text: text.substring(index, index + clean.length),
            style: const TextStyle(
              color: AppTheme.ytTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (index + clean.length < text.length)
            TextSpan(text: text.substring(index + clean.length)),
        ],
      ),
    );
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus riwayat pencarian?'),
        content: const Text(
          'Semua kata kunci yang tersimpan di perangkat ini akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _storage.clearSearchHistory();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final history = _storage.getSearchHistory();
    final canSearch = _controller.text.trim().length >= 2;

    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.ytBackground,
        toolbarHeight: 66,
        titleSpacing: 2,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.ytTextPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Container(
          height: 44,
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            color: AppTheme.ytSurfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.ytBorder, width: 0.7),
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: _searchTarget == SearchTarget.jikanInfo
                  ? 'Cari info anime di MyAnimeList...'
                  : 'Cari di ${AnimeProviders.byId(_provider).name}...',
              hintStyle: const TextStyle(
                color: AppTheme.ytTextTertiary,
                fontSize: 13,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              suffixIcon: _draftQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Bersihkan pencarian',
                      icon: const Icon(
                        Icons.clear,
                        size: 18,
                        color: AppTheme.ytTextSecondary,
                      ),
                      onPressed: _clearQuery,
                    )
                  : null,
            ),
            onSubmitted: _performSearch,
            onChanged: _onQueryChanged,
            onTapOutside: (_) => _focusNode.unfocus(),
          ),
        ),
        actions: [
          IconButton(
            tooltip: canSearch ? 'Cari anime' : 'Masukkan minimal 2 karakter',
            icon: Icon(
              Icons.search,
              color: canSearch ? AppTheme.ytRed : AppTheme.ytTextTertiary,
            ),
            onPressed: canSearch
                ? () => _performSearch(_controller.text)
                : null,
          ),
        ],
      ),
      body: Column(
        children: [
          // Mode switch: Streaming vs Info Anime MAL
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    selected: _searchTarget == SearchTarget.streaming,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (_searchTarget != SearchTarget.streaming) {
                          setState(() {
                            _searchTarget = SearchTarget.streaming;
                            _hasSearched = false;
                            _errorMessage = null;
                          });
                          if (_controller.text.trim().length >= 2) {
                            _performSearch(_controller.text);
                          }
                        }
                      },
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _searchTarget == SearchTarget.streaming
                              ? AppTheme.ytRed.withValues(alpha: 0.16)
                              : AppTheme.ytSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _searchTarget == SearchTarget.streaming
                                ? AppTheme.ytRed
                                : AppTheme.ytBorder,
                            width: _searchTarget == SearchTarget.streaming
                                ? 1.1
                                : 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.play_circle_filled_rounded,
                              size: 16,
                              color: _searchTarget == SearchTarget.streaming
                                  ? AppTheme.ytRed
                                  : AppTheme.ytTextTertiary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Streaming (${AnimeProviders.byId(_provider).name})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _searchTarget == SearchTarget.streaming
                                      ? AppTheme.ytTextPrimary
                                      : AppTheme.ytTextSecondary,
                                  fontSize: 11,
                                  fontWeight:
                                      _searchTarget == SearchTarget.streaming
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    selected: _searchTarget == SearchTarget.jikanInfo,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (_searchTarget != SearchTarget.jikanInfo) {
                          setState(() {
                            _searchTarget = SearchTarget.jikanInfo;
                            _hasSearched = false;
                            _errorMessage = null;
                          });
                          if (_controller.text.trim().length >= 2) {
                            _performSearch(_controller.text);
                          }
                        }
                      },
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _searchTarget == SearchTarget.jikanInfo
                              ? AppTheme.brandPurple.withValues(alpha: 0.18)
                              : AppTheme.ytSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _searchTarget == SearchTarget.jikanInfo
                                ? AppTheme.brandPurple
                                : AppTheme.ytBorder,
                            width: _searchTarget == SearchTarget.jikanInfo
                                ? 1.1
                                : 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.menu_book_rounded,
                              size: 16,
                              color: _searchTarget == SearchTarget.jikanInfo
                                  ? AppTheme.brandPurple
                                  : AppTheme.ytTextTertiary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Info Anime (MAL)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _searchTarget == SearchTarget.jikanInfo
                                      ? AppTheme.ytTextPrimary
                                      : AppTheme.ytTextSecondary,
                                  fontSize: 11,
                                  fontWeight:
                                      _searchTarget == SearchTarget.jikanInfo
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_searchTarget == SearchTarget.streaming)
            _ProviderSelector(
              selectedProvider: _provider,
              enabled: !_isLoading,
              onTap: _openProviderPicker,
            ),
          Expanded(child: _buildContent(history)),
        ],
      ),
    );
  }

  void _watchFromJikan(String title) {
    setState(() {
      _searchTarget = SearchTarget.streaming;
      _controller.text = title;
    });
    _performSearch(title);
  }

  Widget _buildContent(List<String> history) {
    if (_isLoading) {
      return ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: const [
          YtVideoCardSkeleton(),
          YtVideoCardSkeleton(),
          YtVideoCardSkeleton(),
        ],
      );
    }

    if (_errorMessage != null) {
      final localItems = _storage.searchLocalAnime(_draftQuery);
      final offlineMatches = _offlineMatches;
      if (localItems.isNotEmpty || offlineMatches.isNotEmpty) {
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            MaterialBanner(
              content: Text(
                'Hasil online belum dapat dimuat. Hasil perangkat tetap tersedia: $_errorMessage',
              ),
              actions: [
                TextButton(
                  onPressed: () => _performSearch(_controller.text),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
            if (localItems.isNotEmpty) ...[
              const _SectionTitle(title: 'Dari perangkat ini • tanpa API'),
              ...localItems.take(8).map((item) => AnimeVideoCard(item: item)),
            ],
            if (offlineMatches.isNotEmpty) ...[
              const _SectionTitle(title: 'File offline • tanpa API'),
              ...offlineMatches.take(8).map(_offlineTile),
            ],
          ],
        );
      }
      return _SearchMessage(
        icon: Icons.search_off,
        iconColor: AppTheme.ytRed,
        title: 'Pencarian gagal',
        message: _errorMessage!,
        actionLabel: 'Coba Lagi',
        onAction: () => _performSearch(_controller.text),
      );
    }

    if (_hasSearched) {
      if (_searchTarget == SearchTarget.jikanInfo) {
        if (_jikanResults.isEmpty) {
          return _SearchMessage(
            icon: Icons.menu_book_outlined,
            title: 'Info anime tidak ditemukan',
            message:
                'Anime "${_controller.text}" tidak ditemukan di database MyAnimeList. Coba kata kunci atau judul bahasa Inggris.',
          );
        }
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                '${_jikanResults.length} hasil informasi dari MyAnimeList untuk "${_lastSuccessfulQuery ?? _controller.text}"',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ytTextSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            ..._jikanResults.map(_buildJikanResultCard),
          ],
        );
      }

      final localItems = _storage.searchLocalAnime(_draftQuery);
      final offlineMatches = _offlineMatches;
      if (_results.isEmpty && localItems.isEmpty && offlineMatches.isEmpty) {
        return _SearchMessage(
          icon: Icons.movie_filter_outlined,
          title: 'Tidak ada hasil',
          message:
              'Anime "${_controller.text}" tidak ditemukan di ${AnimeProviders.byId(_provider).name}. Coba cari info di MyAnimeList atau pilih sumber lain.',
          actionLabel: 'Cari Info di MyAnimeList',
          onAction: () {
            setState(() {
              _searchTarget = SearchTarget.jikanInfo;
              _hasSearched = false;
              _errorMessage = null;
            });
            _performSearch(_controller.text);
          },
        );
      }
      return ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (localItems.isNotEmpty) ...[
            const _SectionTitle(title: 'Dari perangkat ini • tanpa API'),
            ...localItems.take(6).map((item) => AnimeVideoCard(item: item)),
            const Divider(height: 24),
          ],
          if (offlineMatches.isNotEmpty) ...[
            const _SectionTitle(title: 'File offline • tanpa API'),
            ...offlineMatches.take(6).map(_offlineTile),
            const Divider(height: 24),
          ],
          if (_results.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                '${_results.length} hasil online untuk "${_lastSuccessfulQuery ?? _controller.text}" • ${AnimeProviders.byId(_provider).name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ytTextSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            ..._results.map((item) => AnimeVideoCard(item: item)),
          ],
        ],
      );
    }

    if (_draftQuery.trim().isNotEmpty) {
      return _buildSuggestions(history);
    }

    return _buildDiscovery(history);
  }

  Widget _buildSuggestions(List<String> history) {
    final cleanQuery = _draftQuery.trim();
    final localItems = _storage.searchLocalAnime(_draftQuery);
    final suggestions = _localSuggestions(history, localItems: localItems);
    final offlineMatches = _offlineMatches;
    final providerName = AnimeProviders.byId(_provider).name;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (cleanQuery.length < 2)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              'Ketik minimal 2 karakter. Saran terkait di bawah langsung tampil tanpa memakai request API.',
              style: TextStyle(color: AppTheme.ytTextSecondary, fontSize: 12),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.ytBorder.withValues(alpha: 0.8),
                  width: 0.7,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(14),
                      ),
                      onTap: () => _performSearch(cleanQuery),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search_rounded,
                              color: AppTheme.ytRed,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _searchTarget == SearchTarget.jikanInfo
                                    ? 'Cari "$cleanQuery" di MyAnimeList'
                                    : 'Cari "$cleanQuery" di $providerName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ytTextPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_searchTarget == SearchTarget.streaming)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.brandPurple,
                          minimumSize: const Size(48, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () {
                          setState(() {
                            _searchTarget = SearchTarget.jikanInfo;
                          });
                          _performSearch(cleanQuery);
                        },
                        child: const Text(
                          'Info MAL',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (suggestions.isNotEmpty) ...[
          const _SectionTitle(title: 'Pencarian terkait'),
          ...suggestions.map(
            (query) => ListTile(
              leading: Icon(
                history.any((item) => item.toLowerCase() == query.toLowerCase())
                    ? Icons.history_rounded
                    : Icons.search_rounded,
                color: AppTheme.ytTextSecondary,
                size: 20,
              ),
              title: _buildHighlightedSuggestion(query, cleanQuery),
              trailing: IconButton(
                tooltip: 'Gunakan kata kunci',
                icon: const Icon(
                  Icons.north_west_rounded,
                  color: AppTheme.ytTextTertiary,
                  size: 16,
                ),
                onPressed: () {
                  _setControllerText(query);
                  _onQueryChanged(query);
                },
              ),
              onTap: () => _performSearch(query),
            ),
          ),
          if (localItems.isNotEmpty || offlineMatches.isNotEmpty)
            const Divider(height: 20),
        ],
        if (localItems.isNotEmpty) ...[
          const _SectionTitle(title: 'Dari perangkat ini • tanpa API'),
          ...localItems.take(6).map((item) => AnimeVideoCard(item: item)),
          const Divider(height: 24),
        ],
        if (offlineMatches.isNotEmpty) ...[
          const _SectionTitle(title: 'File offline • tanpa API'),
          ...offlineMatches.take(6).map(_offlineTile),
        ],
        if (suggestions.isEmpty && localItems.isEmpty && offlineMatches.isEmpty)
          const _SearchMessage(
            icon: Icons.manage_search,
            title: 'Siap mencari',
            message:
                'Belum ada saran lokal yang cocok. Tekan kartu di atas atau tombol cari untuk mencari via API.',
          ),
      ],
    );
  }

  Widget _offlineTile(TaskRecord record) {
    final metadata = _downloadMetadata(record.task);
    return ListTile(
      leading: const Icon(Icons.offline_pin_rounded, color: Colors.greenAccent),
      title: Text(
        metadata['title']?.toString() ?? record.task.displayName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${metadata['quality'] ?? 'Video'} • ${metadata['provider'] ?? 'AnimeTube'}',
      ),
      trailing: Icon(
        isPlayableDownload(record.task.filename, metadata)
            ? Icons.play_circle_outline_rounded
            : Icons.open_in_new,
      ),
      onTap: () => _openOfflineRecord(record),
    );
  }

  Widget _buildJikanResultCard(JikanAnimeInfo item) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.ytSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.ytBorder, width: 0.7),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => JikanInfoSheet.show(
            context,
            animeInfo: item,
            activeProvider: _provider,
            onWatchOnProvider: _watchFromJikan,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    memCacheWidth: ImageHelper.decodeWidth(context, 75),
                    imageUrl: ImageHelper.getProxiedUrl(item.imageUrl),
                    width: 75,
                    height: 108,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => Container(
                      width: 75,
                      height: 108,
                      color: AppTheme.ytSurfaceElevated,
                      child: const Icon(Icons.movie_outlined, size: 28),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (item.score != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.brandGold.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppTheme.brandGold.withValues(
                                    alpha: 0.35,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 12,
                                    color: AppTheme.brandGold,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${item.score}',
                                    style: const TextStyle(
                                      color: AppTheme.brandGold,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.ytSurfaceElevated,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${item.type ?? 'TV'}${item.episodes != null ? ' • ${item.episodes} Ep' : ''}',
                              style: const TextStyle(
                                color: AppTheme.ytTextSecondary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (item.year != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${item.year}',
                              style: const TextStyle(
                                color: AppTheme.ytTextTertiary,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      if (item.titleJapanese != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.titleJapanese!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ytTextTertiary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => _watchFromJikan(item.displayTitle),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.ytRed.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppTheme.ytRed.withValues(alpha: 0.5),
                                width: 0.7,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 14,
                                  color: AppTheme.ytRed,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Cari Streaming (${AnimeProviders.byId(_provider).name})',
                                  style: const TextStyle(
                                    color: AppTheme.ytRed,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDiscovery(List<String> history) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        const _SectionTitle(title: 'Saran Pencarian'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _popularKeywords
                .map(
                  (keyword) => ActionChip(
                    avatar: const Icon(
                      Icons.trending_up,
                      size: 15,
                      color: AppTheme.ytRed,
                    ),
                    label: Text(keyword),
                    labelStyle: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytTextPrimary,
                    ),
                    backgroundColor: AppTheme.ytSurfaceElevated,
                    side: const BorderSide(
                      color: AppTheme.ytBorder,
                      width: 0.5,
                    ),
                    onPressed: () => _performSearch(keyword),
                  ),
                )
                .toList(),
          ),
        ),
        if (history.isNotEmpty) ...[
          const Divider(height: 24),
          _SectionTitle(
            title: 'Riwayat Pencarian',
            action: TextButton(
              onPressed: _confirmClearHistory,
              child: const Text(
                'Hapus Semua',
                style: TextStyle(fontSize: 11, color: AppTheme.ytRed),
              ),
            ),
          ),
          ...history.map(
            (query) => ListTile(
              leading: const Icon(
                Icons.history,
                color: AppTheme.ytTextSecondary,
                size: 20,
              ),
              title: Text(
                query,
                style: const TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontSize: 13,
                ),
              ),
              trailing: IconButton(
                tooltip: 'Hapus dari riwayat',
                icon: const Icon(
                  Icons.close,
                  color: AppTheme.ytTextTertiary,
                  size: 18,
                ),
                onPressed: () async {
                  await _storage.removeSearchQuery(query);
                  if (mounted) setState(() {});
                },
              ),
              onTap: () => _performSearch(query),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProviderSelector extends StatelessWidget {
  final String selectedProvider;
  final bool enabled;
  final VoidCallback onTap;

  const _ProviderSelector({
    required this.selectedProvider,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final provider = AnimeProviders.byId(selectedProvider);
    return Material(
      color: AppTheme.ytBackground,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: AppTheme.ytSurfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.ytBorder, width: 0.7),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.ytRed,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    provider.shortName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Mencari dari ${provider.name}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ytTextPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Text(
                  'Ganti',
                  style: TextStyle(
                    color: AppTheme.brandCyan,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.expand_more,
                  color: AppTheme.brandCyan,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Widget? action;

  const _SectionTitle({required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.ytTextPrimary,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _SearchMessage extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SearchMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.iconColor = AppTheme.ytTextTertiary,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 58, color: iconColor),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.ytTextPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.ytTextSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.ytRed,
                  foregroundColor: Colors.white,
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
