List<String> parseTagSearchQuery(String query) {
  if (!query.startsWith('#')) return const [];

  final tags = <String>[];
  final seen = <String>{};
  for (final part in query.substring(1).split('#')) {
    final tag = part.trim().toLowerCase();
    if (tag.isNotEmpty && seen.add(tag)) tags.add(tag);
  }
  return tags;
}

bool matchesAllSearchTags(Iterable<String> itemTags, List<String> searchTags) {
  if (searchTags.isEmpty) return false;
  final normalizedTags = itemTags.map((tag) => tag.toLowerCase()).toSet();
  return searchTags.every(normalizedTags.contains);
}
