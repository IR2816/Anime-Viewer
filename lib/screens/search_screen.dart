import 'dart:convert';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/provider_picker_sheet.dart';
import '../widgets/shimmer_loading.dart';
import 'offline_player_screen.dart';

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
    'Jujutsu Kaisen',
    'Bleach',
    'Naruto',
    'Tomb Raider King',
    'Re:Zero',
  ];

  final _apiService = AnimeApiService();
  final _storage = StorageService();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  late String _provider;
  bool _isLoading = false;
  String? _errorMessage;
  List<AnimeItem> _results = [];
  bool _hasSearched = false;
  String _draftQuery = '';
  String? _lastSuccessfulQuery;
  String? _lastSuccessfulProvider;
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
    if (path != null && path.startsWith('content://') && mounted) {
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
        _lastSuccessfulProvider == _provider) {
      _focusNode.unfocus();
      return;
    }

    final requestGeneration = ++_searchGeneration;
    final requestProvider = _provider;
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
      final list = await _apiService.searchAnime(
        clean,
        provider: requestProvider,
      );
      if (!mounted || requestGeneration != _searchGeneration) return;
      setState(() {
        _results = list;
        _isLoading = false;
        _lastSuccessfulQuery = clean;
        _lastSuccessfulProvider = requestProvider;
      });
    } catch (error) {
      if (!mounted || requestGeneration != _searchGeneration) return;
      setState(() {
        _results = [];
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
        _lastSuccessfulProvider == _provider;

    setState(() {
      _draftQuery = value;
      if (!matchesVisibleResult) {
        _searchGeneration++;
        _hasSearched = false;
        _isLoading = false;
        _errorMessage = null;
        _results = [];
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
      _lastSuccessfulQuery = null;
      _lastSuccessfulProvider = null;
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

  List<String> _localSuggestions(List<String> history) {
    final clean = _draftQuery.trim().toLowerCase();
    if (clean.isEmpty) return [];

    final seen = <String>{};
    final suggestions = <String>[];
    for (final candidate in [...history, ..._popularKeywords]) {
      final normalized = candidate.toLowerCase();
      if (normalized.contains(clean) && seen.add(normalized)) {
        suggestions.add(candidate);
      }
      if (suggestions.length == 8) break;
    }
    return suggestions;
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
              hintText: 'Cari di ${AnimeProviders.byId(_provider).name}...',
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
              const _SectionTitle(title: 'Video offline • tanpa API'),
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
      final localItems = _storage.searchLocalAnime(_draftQuery);
      final offlineMatches = _offlineMatches;
      if (_results.isEmpty && localItems.isEmpty && offlineMatches.isEmpty) {
        return _SearchMessage(
          icon: Icons.movie_filter_outlined,
          title: 'Tidak ada hasil',
          message:
              'Anime "${_controller.text}" tidak ditemukan di ${AnimeProviders.byId(_provider).name}. Coba ejaan lain atau pilih sumber berbeda.',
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
            const _SectionTitle(title: 'Video offline • tanpa API'),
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
    final suggestions = _localSuggestions(history);
    final localItems = _storage.searchLocalAnime(_draftQuery);
    final offlineMatches = _offlineMatches;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (_draftQuery.trim().length < 2)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              'Ketik minimal 2 karakter. Saran di bawah berasal dari perangkat dan tidak memakai request API.',
              style: TextStyle(color: AppTheme.ytTextSecondary, fontSize: 12),
            ),
          ),
        if (localItems.isNotEmpty) ...[
          const _SectionTitle(title: 'Dari perangkat ini • tanpa API'),
          ...localItems.take(6).map((item) => AnimeVideoCard(item: item)),
          const Divider(height: 24),
        ],
        if (offlineMatches.isNotEmpty) ...[
          const _SectionTitle(title: 'Video offline • tanpa API'),
          ...offlineMatches.take(6).map(_offlineTile),
          const Divider(height: 24),
        ],
        if (suggestions.isNotEmpty) ...[
          const _SectionTitle(title: 'Saran lokal'),
          ...suggestions.map(
            (query) => ListTile(
              leading: Icon(
                history.any((item) => item.toLowerCase() == query.toLowerCase())
                    ? Icons.history
                    : Icons.search,
                color: AppTheme.ytTextSecondary,
                size: 20,
              ),
              title: Text(
                query,
                style: const TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontSize: 14,
                ),
              ),
              trailing: const Icon(
                Icons.north_west,
                color: AppTheme.ytTextTertiary,
                size: 16,
              ),
              onTap: () => _performSearch(query),
            ),
          ),
        ] else if (localItems.isEmpty && offlineMatches.isEmpty)
          const _SearchMessage(
            icon: Icons.manage_search,
            title: 'Tekan tombol cari',
            message:
                'Tidak ada saran lokal yang cocok. Pencarian API hanya dilakukan setelah kamu menekan cari.',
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
      trailing: const Icon(Icons.play_circle_outline_rounded),
      onTap: () => _openOfflineRecord(record),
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
