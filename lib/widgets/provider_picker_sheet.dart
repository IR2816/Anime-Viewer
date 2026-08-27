import 'package:flutter/material.dart';

import '../models/anime_provider.dart';
import '../theme/app_theme.dart';

Future<String?> showProviderPicker(
  BuildContext context, {
  required String currentProvider,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.ytSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.88,
      child: _ProviderPickerSheet(currentProvider: currentProvider),
    ),
  );
}

class _ProviderPickerSheet extends StatefulWidget {
  final String currentProvider;

  const _ProviderPickerSheet({required this.currentProvider});

  @override
  State<_ProviderPickerSheet> createState() => _ProviderPickerSheetState();
}

class _ProviderPickerSheetState extends State<_ProviderPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AnimeProviderConfig> get _filteredProviders {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return AnimeProviders.all;
    return AnimeProviders.all
        .where(
          (provider) =>
              provider.name.toLowerCase().contains(query) ||
              provider.description.toLowerCase().contains(query),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final current = AnimeProviders.byId(widget.currentProvider);
    final providers = _filteredProviders;

    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 42,
          height: 4,
          decoration: BoxDecoration(
            color: AppTheme.ytTextTertiary,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pilih Sumber Anime',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Satu sumber aktif agar request API tetap terkendali.',
                      style: TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: AppTheme.ytTextSecondary),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF281416), AppTheme.ytSurfaceElevated],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.ytRed.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              _ProviderAvatar(provider: current, selected: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SUMBER AKTIF',
                      style: TextStyle(
                        color: AppTheme.ytRed,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      current.name,
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      current.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.check_circle, color: AppTheme.ytRed),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: AppTheme.ytTextPrimary),
            decoration: InputDecoration(
              hintText: 'Cari sumber atau jenis konten...',
              hintStyle: const TextStyle(color: AppTheme.ytTextTertiary),
              prefixIcon: const Icon(
                Icons.search,
                color: AppTheme.ytTextSecondary,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(
                        Icons.close,
                        color: AppTheme.ytTextSecondary,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: AppTheme.ytSurfaceElevated,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: providers.isEmpty
              ? const Center(
                  child: Text(
                    'Sumber tidak ditemukan.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                )
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  children: _buildGroupedProviders(providers),
                ),
        ),
      ],
    );
  }

  List<Widget> _buildGroupedProviders(List<AnimeProviderConfig> providers) {
    const order = [
      AnimeProviderGroup.recommended,
      AnimeProviderGroup.anime,
      AnimeProviderGroup.donghua,
      AnimeProviderGroup.mixed,
      AnimeProviderGroup.unavailable,
    ];
    final widgets = <Widget>[];
    for (final group in order) {
      final groupProviders = providers
          .where((provider) => provider.group == group)
          .toList();
      if (groupProviders.isEmpty) continue;
      widgets.add(_GroupTitle(group: group));
      widgets.addAll(
        groupProviders.map(
          (provider) => _ProviderTile(
            provider: provider,
            selected: provider.id == widget.currentProvider,
            onTap: provider.selectable
                ? () => Navigator.pop(context, provider.id)
                : null,
          ),
        ),
      );
    }
    return widgets;
  }
}

class _GroupTitle extends StatelessWidget {
  final AnimeProviderGroup group;

  const _GroupTitle({required this.group});

  String get label => switch (group) {
    AnimeProviderGroup.recommended => 'REKOMENDASI',
    AnimeProviderGroup.anime => 'ANIME INDONESIA',
    AnimeProviderGroup.donghua => 'DONGHUA',
    AnimeProviderGroup.mixed => 'ANIME & KONTEN CAMPURAN',
    AnimeProviderGroup.unavailable => 'BELUM KOMPATIBEL',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 7),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.ytTextTertiary,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  final AnimeProviderConfig provider;
  final bool selected;
  final VoidCallback? onTap;

  const _ProviderTile({
    required this.provider,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: selected
            ? AppTheme.ytRed.withValues(alpha: 0.08)
            : AppTheme.ytSurfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? AppTheme.ytRed : AppTheme.ytBorder,
          width: selected ? 1 : 0.5,
        ),
      ),
      child: ListTile(
        enabled: provider.selectable,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        leading: _ProviderAvatar(provider: provider, selected: selected),
        title: Row(
          children: [
            Flexible(
              child: Text(
                provider.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: provider.selectable
                      ? AppTheme.ytTextPrimary
                      : AppTheme.ytTextTertiary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 7),
              const _TinyBadge(label: 'AKTIF', color: AppTheme.ytRed),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 3),
            Text(
              provider.unavailableReason ?? provider.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ytTextSecondary,
                fontSize: 11,
                height: 1.3,
              ),
            ),
            if (provider.selectable) ...[
              const SizedBox(height: 7),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  if (provider.supportsHome) const _TinyBadge(label: 'Home'),
                  if (provider.supportsSearch) const _TinyBadge(label: 'Cari'),
                  if (provider.supportsStreaming)
                    const _TinyBadge(label: 'Nonton'),
                  if (provider.supportsSchedule)
                    const _TinyBadge(label: 'Jadwal'),
                  if (provider.supportsGenres) const _TinyBadge(label: 'Genre'),
                ],
              ),
            ],
          ],
        ),
        trailing: provider.selectable
            ? Icon(
                selected ? Icons.check_circle : Icons.chevron_right,
                color: selected ? AppTheme.ytRed : AppTheme.ytTextTertiary,
              )
            : const Icon(Icons.lock_outline, color: AppTheme.ytTextTertiary),
        onTap: onTap,
      ),
    );
  }
}

class _ProviderAvatar extends StatelessWidget {
  final AnimeProviderConfig provider;
  final bool selected;

  const _ProviderAvatar({required this.provider, required this.selected});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppTheme.ytRed : AppTheme.ytChipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        provider.shortName.characters.take(2).toString(),
        style: TextStyle(
          color: selected ? Colors.white : AppTheme.ytTextSecondary,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _TinyBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _TinyBadge({this.label = '', this.color = AppTheme.ytTextSecondary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
