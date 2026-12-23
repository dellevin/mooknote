import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cover search is server-rendered and available in all media forms', () {
    final page = File('lib/pages/cover_search/cover_web_search_page.dart')
        .readAsStringSync();
    final access = File('lib/services/cover_search_access_service.dart')
        .readAsStringSync();
    final movie =
        File('lib/pages/movies/movie_form_page.dart').readAsStringSync();
    final book = File('lib/pages/book/book_form_page.dart').readAsStringSync();
    final game = File('lib/pages/game/game_form_page.dart').readAsStringSync();

    expect(page, contains("'/cover-search'"));
    expect(page, contains("handlerName: 'coverSelected'"));
    expect(page, contains("appBar: AppBar("));
    expect(page, contains("title: Text('在线搜索封面'.tr)"));
    expect(page, contains("'movie_token': prefs.movieSearchToken.trim()"));
    expect(page, contains("'book_token': prefs.bookSearchToken.trim()"));
    expect(page, contains("imageUrl.path != '/api/cover-search/image'"));
    expect(access, contains('/cover-search/availability'));
    expect(access, contains("data['enabled'] == true"));

    expect(movie, contains("mediaType: 'movie'"));
    expect(movie, contains('enabled: _coverSearchEnabled'));
    expect(movie, contains("'在线搜索海报'.tr"));
    expect(movie, contains("'网络链接下载'.tr"));
    expect(movie.indexOf("'从相册选择'.tr"), lessThan(movie.indexOf("'网络链接下载'.tr")));
    expect(
        movie.indexOf("'网络链接下载'.tr"), lessThan(movie.indexOf("'在线搜索海报'.tr")));
    expect(movie, contains("'选择图片来源'.tr"));
    expect(book, contains("mediaType: 'book'"));
    expect(book, contains('enabled: _coverSearchEnabled'));
    expect(book, contains("'在线搜索封面'.tr"));
    expect(book, contains("'网络链接下载'.tr"));
    expect(book.indexOf("'从相册选择'.tr"), lessThan(book.indexOf("'网络链接下载'.tr")));
    expect(book.indexOf("'网络链接下载'.tr"), lessThan(book.indexOf("'在线搜索封面'.tr")));
    expect(game, contains("mediaType: 'game'"));
    expect(game, contains('enabled: _coverSearchEnabled'));
    expect(game, contains("title: '在线搜索封面'"));
    expect(game, contains("'网络链接下载'.tr"));
    expect(game.indexOf("'从相册选择'.tr"), lessThan(game.indexOf("'网络链接下载'.tr")));
    expect(game.indexOf("'网络链接下载'.tr"), lessThan(game.indexOf("'在线搜索封面'.tr")));
  });
}
