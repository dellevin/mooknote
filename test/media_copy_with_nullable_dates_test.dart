import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';

void main() {
  final createdAt = DateTime(2026, 1, 1);
  final originalDate = DateTime(2025, 6, 15);

  test('Movie.copyWith distinguishes omitted dates from explicit null', () {
    final movie = Movie(
      id: 'movie-1',
      title: 'Movie',
      status: 'watched',
      releaseDate: originalDate,
      watchDate: originalDate,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    expect(movie.copyWith().releaseDate, originalDate);
    expect(movie.copyWith().watchDate, originalDate);
    expect(movie.copyWith(releaseDate: null).releaseDate, isNull);
    expect(movie.copyWith(watchDate: null).watchDate, isNull);
  });

  test('Book.copyWith distinguishes omitted dates from explicit null', () {
    final book = Book(
      id: 'book-1',
      title: 'Book',
      status: 'read',
      publishDate: originalDate,
      startDate: originalDate,
      finishDate: originalDate,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    expect(book.copyWith().publishDate, originalDate);
    expect(book.copyWith().startDate, originalDate);
    expect(book.copyWith().finishDate, originalDate);
    expect(book.copyWith(publishDate: null).publishDate, isNull);
    expect(book.copyWith(startDate: null).startDate, isNull);
    expect(book.copyWith(finishDate: null).finishDate, isNull);
  });

  test('Game.copyWith distinguishes omitted dates from explicit null', () {
    final game = Game(
      id: 'game-1',
      title: 'Game',
      status: 'completed',
      releaseDate: originalDate,
      purchaseDate: originalDate,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    expect(game.copyWith().releaseDate, originalDate);
    expect(game.copyWith().purchaseDate, originalDate);
    expect(game.copyWith(releaseDate: null).releaseDate, isNull);
    expect(game.copyWith(purchaseDate: null).purchaseDate, isNull);
  });
}
