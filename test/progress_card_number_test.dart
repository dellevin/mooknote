import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/widgets/media_extra_tab_content.dart';
import 'package:mooknote/widgets/movie_extra_tab_content.dart';
import 'package:provider/provider.dart';

final _now = DateTime.utc(2026, 12, 17);

class _ProgressProvider extends AppProvider {
  @override
  Future<List<MovieEpisode>> getMovieEpisodes(String movieId) async => [
        MovieEpisode(
            id: 'named',
            movieId: movieId,
            episodeNo: 17,
            title: '重逢',
            createdAt: _now,
            updatedAt: _now),
        MovieEpisode(
            id: 'unnamed',
            movieId: movieId,
            episodeNo: 23,
            createdAt: _now,
            updatedAt: _now),
      ];

  @override
  Future<List<BookChapter>> getBookChapters(String bookId) async => [
        BookChapter(
            id: 'named',
            bookId: bookId,
            chapterNo: 17,
            title: '重逢',
            createdAt: _now,
            updatedAt: _now),
        BookChapter(
            id: 'unnamed',
            bookId: bookId,
            chapterNo: 23,
            createdAt: _now,
            updatedAt: _now),
      ];

  @override
  Future<List<GameLevel>> getGameLevels(String gameId) async => [
        GameLevel(
            id: 'named',
            gameId: gameId,
            levelNo: 17,
            title: '重逢',
            createdAt: _now,
            updatedAt: _now),
        GameLevel(
            id: 'unnamed',
            gameId: gameId,
            levelNo: 23,
            createdAt: _now,
            updatedAt: _now),
      ];
}

void main() {
  for (final type in ['movie', 'book', 'game']) {
    for (final style in [
      DetailPageModuleStyle.cardDouble,
      DetailPageModuleStyle.card
    ]) {
      testWidgets(
          '$type $style titles use actual sequence and preserve unnamed fallback',
          (tester) async {
        final unit = switch (type) { 'movie' => '集', 'book' => '章', _ => '关' };
        final content = switch (type) {
          'movie' => MovieExtraTabContent(
              movie: Movie(
                  id: 'movie',
                  title: 'Movie',
                  status: 'watched',
                  createdAt: _now,
                  updatedAt: _now),
              childId: 'progress',
              style: style),
          'book' => MediaExtraTabContent(
              media: Book(
                  id: 'book',
                  title: 'Book',
                  status: 'read',
                  createdAt: _now,
                  updatedAt: _now),
              mediaType: type,
              childId: 'progress',
              style: style),
          _ => MediaExtraTabContent(
              media: Game(
                  id: 'game',
                  title: 'Game',
                  status: 'played',
                  createdAt: _now,
                  updatedAt: _now),
              mediaType: type,
              childId: 'progress',
              style: style),
        };
        await tester.pumpWidget(ChangeNotifierProvider<AppProvider>(
          create: (_) => _ProgressProvider(),
          child: MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: content))),
        ));
        await tester.pumpAndSettle();
        expect(
            find.text(style == DetailPageModuleStyle.cardDouble
                ? '第17$unit 重逢'
                : '重逢'),
            findsOneWidget);
        expect(find.text('第23$unit'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
