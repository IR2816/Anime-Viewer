import 'package:flutter/material.dart';
import '../models/anime_provider.dart';
import '../screens/explore_screen.dart';

/// Resolves provider genre IDs only after a user taps existing metadata.
class GenreLinks extends StatelessWidget {
  const GenreLinks({
    super.key,
    required this.genres,
    required this.provider,
    this.onNavigate,
  });

  final Iterable<String> genres;
  final String provider;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context) {
    final names = <String, String>{};
    for (final raw in genres) {
      final name = raw.trim();
      if (name.isNotEmpty) names.putIfAbsent(name.toLowerCase(), () => name);
    }
    if (names.isEmpty) return const SizedBox.shrink();
    final config = AnimeProviders.byId(provider);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: names.values.map((name) {
        return ActionChip(
          avatar: const Icon(Icons.tag_rounded, size: 16),
          label: Text(name),
          tooltip: config.supportsGenres
              ? 'Lihat $name di ${config.name}'
              : 'Sumber ini belum mendukung jelajah genre',
          onPressed: !config.supportsGenres
              ? null
              : () {
                  onNavigate?.call();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text('Genre • ${config.name}')),
                        body: ExploreScreen(
                          provider: provider,
                          initialGenreTitle: name,
                        ),
                      ),
                    ),
                  );
                },
        );
      }).toList(),
    );
  }
}
