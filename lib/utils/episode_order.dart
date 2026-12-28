import '../models/anime_model.dart';

/// Only explicit episode labels are used, never season/year digits in a title.
double? episodeOrderNumber(EpisodeItem episode) {
  if (episode.eps != null && episode.eps! > 0) {
    return episode.eps!.toDouble();
  }
  final pattern = RegExp(
    r'\b(?:episode|eps?|episod)[\s._:-]*(\d+(?:\.\d+)?)\b',
    caseSensitive: false,
  );
  for (final value in [episode.title, episode.episodeId]) {
    final match = pattern.firstMatch(value);
    final number = match == null ? null : double.tryParse(match.group(1)!);
    if (number != null && number > 0) return number;
  }
  return null;
}

/// Returns a copy; unknown/special episodes keep their API order at the end.
List<EpisodeItem> episodesOldestFirst(Iterable<EpisodeItem> episodes) {
  final indexed = episodes.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final first = episodeOrderNumber(a.value);
    final second = episodeOrderNumber(b.value);
    if (first == null && second == null) return a.key.compareTo(b.key);
    if (first == null) return 1;
    if (second == null) return -1;
    final order = first.compareTo(second);
    return order == 0 ? a.key.compareTo(b.key) : order;
  });
  return indexed.map((entry) => entry.value).toList();
}
