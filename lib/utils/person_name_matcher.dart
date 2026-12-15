import '../models/data_models.dart';

/// Normalizes a person name for identity matching without fuzzy transliteration.
String normalizePersonName(String value) {
  return value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// Builds an index containing every active person's primary name and aliases.
Map<String, List<Person>> buildPersonNameIndex(Iterable<Person> people) {
  final index = <String, List<Person>>{};
  for (final person in people) {
    if (!person.isDeleted) addPersonToNameIndex(index, person);
  }
  return index;
}

/// Adds one person to an existing name index, de-duplicated by person ID.
void addPersonToNameIndex(
  Map<String, List<Person>> index,
  Person person,
) {
  final keys = <String>{
    normalizePersonName(person.name),
    ...person.alternateNames.map(normalizePersonName),
  }..remove('');

  for (final key in keys) {
    final matches = index.putIfAbsent(key, () => <Person>[]);
    if (!matches.any((candidate) => candidate.id == person.id)) {
      matches.add(person);
    }
  }
}

/// Finds active people matching any supplied primary name or alias.
List<Person> findPeopleByAnyName(
  Iterable<Person> people,
  Iterable<String> names,
) {
  final index = buildPersonNameIndex(people);
  final matches = <String, Person>{};
  for (final name in names) {
    final key = normalizePersonName(name);
    if (key.isEmpty) continue;
    for (final person in index[key] ?? const <Person>[]) {
      matches[person.id] = person;
    }
  }
  return matches.values.toList();
}

/// Resolves a stored work credit to a unique linked person's current primary name.
/// Ambiguous or unmatched credits keep their original value.
String resolvePersonDisplayName(
    String storedName, Iterable<Person> linkedPeople) {
  final matches = findPeopleByAnyName(linkedPeople, [storedName]);
  return matches.length == 1 ? matches.single.name : storedName;
}

/// Finds connected groups of active people sharing any primary name or alias.
///
/// A group may contain a chain of matches: A shares one name with B, while B
/// shares another name with C.
List<List<Person>> findPersonNameConflicts(Iterable<Person> people) {
  final active = people.where((person) => !person.isDeleted).toList();
  final byId = {for (final person in active) person.id: person};
  final connections = <String, Set<String>>{};

  for (final matches in buildPersonNameIndex(active).values) {
    if (matches.length < 2) continue;
    for (final person in matches) {
      final peers = connections.putIfAbsent(person.id, () => <String>{});
      peers.addAll(
          matches.where((other) => other.id != person.id).map((e) => e.id));
    }
  }

  final groups = <List<Person>>[];
  final visited = <String>{};
  for (final person in active) {
    if (visited.contains(person.id) || !connections.containsKey(person.id)) {
      continue;
    }
    final ids = <String>[];
    final pending = <String>[person.id];
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (!visited.add(id)) continue;
      ids.add(id);
      pending.addAll(connections[id] ?? const <String>{});
    }
    final group = ids.map((id) => byId[id]!).toList();
    if (group.length > 1) groups.add(group);
  }
  return groups;
}
