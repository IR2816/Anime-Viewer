import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/utils/episode_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EpisodeItem ep(String title, {int? number, String? id}) =>
      EpisodeItem(title: title, episodeId: id ?? title, eps: number);
  test('Urutan angka bukan posisi API atau urutan alfabet', () {
    final items = [ep('Final', number: 12), ep('Episode 2'), ep('Episode 1')];
    expect(episodesOldestFirst(items).map((e) => e.title), [
      'Episode 1',
      'Episode 2',
      'Final',
    ]);
    expect(items.first.title, 'Final');
  });
  test('Slug, desimal, dan special tidak mengacaukan episode awal', () {
    final items = [
      ep('Special 2026'),
      ep('Episode 1.5'),
      ep('Season 2', id: 'anime-episode-01-sub'),
    ];
    expect(episodesOldestFirst(items).first, items.last);
    expect(episodeOrderNumber(items.first), isNull);
    expect(episodeOrderNumber(items[1]), 1.5);
  });
  test('Daftar kosong dan nomor tidak diketahui punya fallback stabil', () {
    expect(episodesOldestFirst([]), isEmpty);
    final items = [ep('Film A'), ep('Film B')];
    expect(episodesOldestFirst(items), items);
    expect(
      episodesOldestFirst([ep('Episode 5'), ep('Episode 3')]).first.title,
      'Episode 3',
    );
  });
}
