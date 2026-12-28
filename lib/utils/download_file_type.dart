/// Unknown batch files must not be named MP4 or routed into a video player.
String downloadExtension(String url, {bool batch = false, String? hint}) {
  final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
  for (final extension in ['.mp4', '.mkv', '.webm', '.zip', '.rar', '.7z']) {
    if (path.endsWith(extension)) return extension;
  }
  if (batch && const ['.zip', '.rar', '.7z'].contains(hint)) return hint!;
  return batch ? '.bin' : '.mp4';
}

bool isPlayableDownload(String filename, Map<String, dynamic> metadata) {
  if (metadata['downloadKind'] == 'batch') return false;
  return [
    '.mp4',
    '.mkv',
    '.webm',
    '.avi',
    '.mov',
    '.3gp',
  ].any(filename.toLowerCase().endsWith);
}
