import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LocalSubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  const LocalSubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
}

class SubtitleFileService {
  static const _channel = MethodChannel('com.ir2816.animetube/backup_file');

  static Future<String?> pickText() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<String>('importSubtitle');
    } on PlatformException catch (_) {
      return null;
    } on MissingPluginException catch (_) {
      return null;
    }
  }

  static List<LocalSubtitleCue> parse(String input, {int delayMs = 0}) {
    final normalized = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = normalized.split(RegExp(r'\n\s*\n'));
    final result = <LocalSubtitleCue>[];
    final timePattern = RegExp(
      r'(\d{1,2}:)?(\d{2}):(\d{2})[,.](\d{3})\s*-->\s*(\d{1,2}:)?(\d{2}):(\d{2})[,.](\d{3})',
    );
    for (final block in blocks) {
      final lines = block
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .toList();
      final timingIndex = lines.indexWhere(
        (line) => timePattern.hasMatch(line),
      );
      if (timingIndex < 0 || timingIndex + 1 >= lines.length) continue;
      final match = timePattern.firstMatch(lines[timingIndex])!;
      Duration read(int offset) =>
          Duration(
            hours:
                int.tryParse(
                  (match.group(offset) ?? '0').replaceAll(':', ''),
                ) ??
                0,
            minutes: int.parse(match.group(offset + 1)!),
            seconds: int.parse(match.group(offset + 2)!),
            milliseconds: int.parse(match.group(offset + 3)!),
          ) +
          Duration(milliseconds: delayMs);
      final start = read(1);
      final end = read(5);
      if (end <= Duration.zero || end <= start) continue;
      result.add(
        LocalSubtitleCue(
          start: start < Duration.zero ? Duration.zero : start,
          end: end,
          text: lines
              .skip(timingIndex + 1)
              .join('\n')
              .replaceAll(RegExp(r'<[^>]+>'), ''),
        ),
      );
    }
    return result;
  }
}
