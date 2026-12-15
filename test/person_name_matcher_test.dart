import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/utils/person_name_matcher.dart';

void main() {
  final now = DateTime(2026, 1, 1);

  Person person(
    String id,
    String name, {
    List<String> aliases = const [],
    bool isDeleted = false,
  }) {
    return Person(
      id: id,
      name: name,
      alternateNames: aliases,
      isDeleted: isDeleted,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('normalizes case and repeated whitespace', () {
    expect(normalizePersonName('  Arthur   GOLDEN  '), 'arthur golden');
  });

  test('matches a unique person by primary name or alias', () {
    final people = [
      person('1', '亚瑟·高登', aliases: ['Arthur Golden']),
      person('2', '彼得·杰克逊', aliases: ['Peter Jackson']),
    ];

    expect(
      findPeopleByAnyName(people, ['亚瑟·高登']).map((p) => p.id),
      ['1'],
    );
    expect(
      findPeopleByAnyName(people, [' arthur   golden ']).map((p) => p.id),
      ['1'],
    );
  });

  test('returns every candidate when a normalized name is ambiguous', () {
    final people = [
      person('1', '王伟'),
      person('2', '另一人物', aliases: [' 王伟 ']),
    ];

    expect(
      findPeopleByAnyName(people, ['王伟']).map((p) => p.id).toSet(),
      {'1', '2'},
    );
  });

  test('deduplicates one person matched by several source names', () {
    final people = [
      person('1', '亚瑟·高登', aliases: ['Arthur Golden']),
    ];

    expect(
      findPeopleByAnyName(people, ['亚瑟·高登', 'Arthur Golden']).map((p) => p.id),
      ['1'],
    );
  });

  test('resolves a linked alias to the current primary display name', () {
    final linked = [
      person('1', '亚瑟·高登', aliases: ['Arthur Golden']),
    ];

    expect(resolvePersonDisplayName('Arthur Golden', linked), '亚瑟·高登');
    expect(
        resolvePersonDisplayName('Unknown Person', linked), 'Unknown Person');
  });

  test('keeps the stored display name when linked candidates are ambiguous',
      () {
    final linked = [
      person('1', '亚瑟·高登', aliases: ['Arthur Golden']),
      person('2', 'A. Golden', aliases: ['Arthur Golden']),
    ];

    expect(resolvePersonDisplayName('Arthur Golden', linked), 'Arthur Golden');
  });

  test('groups chained name conflicts together', () {
    final people = [
      person('1', 'Alpha', aliases: ['Shared One']),
      person('2', 'Shared One', aliases: ['Shared Two']),
      person('3', 'Shared Two'),
      person('4', 'Unrelated'),
    ];

    final groups = findPersonNameConflicts(people);

    expect(groups, hasLength(1));
    expect(groups.single.map((p) => p.id).toSet(), {'1', '2', '3'});
  });

  test('excludes deleted people from matching', () {
    final people = [
      person('1', 'Arthur Golden', isDeleted: true),
    ];

    expect(findPeopleByAnyName(people, ['Arthur Golden']), isEmpty);
  });
}
