/// A batch link is a file-host landing page, not necessarily a direct file.
class BatchDownload {
  final String group;
  final String host;
  final String url;

  const BatchDownload({
    required this.group,
    required this.host,
    required this.url,
  });

  String get quality {
    // Do not assign a neighbour's quality to opaque links (e.g. Pixeldrain IDs).
    final explicit = RegExp(
      r'\b(360|480|540|720|1080|1440|2160)p\b',
      caseSensitive: false,
    ).firstMatch(group);
    final path = Uri.tryParse(url)?.path ?? '';
    final inPath = RegExp(
      r'(?:^|[^0-9])(360|480|540|720|1080|1440|2160)p(?:[^0-9]|$)',
      caseSensitive: false,
    ).firstMatch(path);
    return explicit?.group(0)?.toLowerCase() ??
        (inPath == null ? 'Kualitas belum diketahui' : '${inPath.group(1)}p');
  }

  Map<String, dynamic> toJson() => {'group': group, 'host': host, 'url': url};

  static List<BatchDownload> fromList(Object? value) {
    if (value is! List) return const [];
    final result = <BatchDownload>[];
    final seen = <String>{};
    for (final entry in value) {
      if (entry is! Map) continue;
      final url = entry['url'] is String ? (entry['url'] as String).trim() : '';
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty) {
        continue;
      }
      final group = entry['group']?.toString() ?? 'Batch';
      if (!seen.add('$group::$url')) continue;
      result.add(
        BatchDownload(
          group: group,
          host: entry['host']?.toString() ?? uri.host,
          url: url,
        ),
      );
    }
    return result;
  }
}
