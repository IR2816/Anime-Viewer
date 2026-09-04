import 'package:anime_viewer/services/subtitle_file_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parser menerima SRT dan menerapkan delay lokal', () {
    const source = '''1
00:00:01,000 --> 00:00:03,500
Halo <b>AnimeTube</b>

2
00:01:02.000 --> 00:01:04.000
Baris kedua''';

    final cues = SubtitleFileService.parse(source, delayMs: 500);

    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(milliseconds: 1500));
    expect(cues.first.end, const Duration(milliseconds: 4000));
    expect(cues.first.text, 'Halo AnimeTube');
    expect(
      cues.last.start,
      const Duration(minutes: 1, seconds: 2, milliseconds: 500),
    );
  });

  test('parser melewati blok subtitle rusak', () {
    final cues = SubtitleFileService.parse('WEBVTT\n\nblok tanpa waktu');
    expect(cues, isEmpty);
  });
}
