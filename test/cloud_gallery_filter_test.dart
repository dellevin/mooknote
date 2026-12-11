import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/cloud/cloud_explore_service.dart';

void main() {
  test('cloud gallery keeps person avatars, posters, and character images', () {
    final items = parseCloudGalleryItems([
      {
        'path': '/images/person.jpg',
        'category': 'person_photo',
        'entity_type': 'person',
        'entity_id': 'person-1',
        'entity_title': 'Person',
        'created_at': '2026-12-11T00:00:00Z',
      },
      {
        'path': '/images/person-poster.jpg',
        'category': 'person_poster',
        'entity_type': 'person',
        'entity_id': 'person-2',
        'entity_title': 'Person Poster',
        'created_at': '2026-12-11T00:00:00Z',
      },
      {
        'path': '/images/movie-character.jpg',
        'category': 'movie_character',
        'entity_type': 'movie',
        'entity_id': 'movie-1',
        'entity_title': 'Character',
        'created_at': '2026-12-11T00:00:00Z',
      },
    ]);

    expect(items, hasLength(3));
    expect(
      items.map((item) => item.path),
      containsAll([
        '/images/person.jpg',
        '/images/person-poster.jpg',
        '/images/movie-character.jpg',
      ]),
    );
  });
}
