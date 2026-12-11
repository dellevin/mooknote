import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/progress/progress_pages.dart';

void main() {
  test('movie episodes can remain watched without a watch date', () {
    final config = ProgressConfig.movie;
    final now = DateTime.utc(2026, 12, 11);

    expect(config.dateOptional, isTrue);

    final episode = config.create(
      id: 'episode-1',
      parentId: 'movie-1',
      seq: 1,
      title: '',
      done: true,
      date: null,
      rating: null,
      review: '',
      images: const [],
      createdAt: now,
      updatedAt: now,
    );
    expect(episode, isA<MovieEpisode>());
    expect(config.dateOf(episode), isNull);

    final dated = episode.copyWith(watchDate: now);
    final cleared = config.edit(dated, date: null);
    expect(config.dateOf(cleared), isNull);
  });
}
