import 'dart:convert';
import '../../models/data_models.dart';
import 'search_tokenizer.dart';

enum SearchMode { fullText, relatedWork, sameCharacter }

class SearchDocument {
  final String kind;
  final String id;
  final String? parentKind;
  final String? parentId;
  final String title;
  final List<String> aliases;
  final List<String> body;
  final Map<String, dynamic> data;

  const SearchDocument(
      {required this.kind,
      required this.id,
      required this.title,
      this.parentKind,
      this.parentId,
      this.aliases = const [],
      this.body = const [],
      required this.data});

  String get key => '$kind:$id';
  Set<String> get terms => {
        ...SearchTokenizer.terms(title),
        for (final value in aliases) ...SearchTokenizer.terms(value),
        for (final value in body) ...SearchTokenizer.terms(value),
      };
  Set<String> get names => {
        for (final name in [title, ...aliases])
          if (SearchTokenizer.normalize(name).isNotEmpty)
            SearchTokenizer.normalize(name)
      };

  static List<String> _text(dynamic value) {
    if (value == null) return [];
    if (value is List) return value.expand(_text).toList();
    if (value is Map) return value.values.expand(_text).toList();
    if (value is String && (value.startsWith('[') || value.startsWith('{'))) {
      try {
        return _text(jsonDecode(value));
      } on FormatException {/* plain text */}
    }
    return [value.toString()];
  }

  factory SearchDocument.fromData(String kind, Map<String, dynamic> data,
      {Set<String> imageKeys = const {}}) {
    const fields = <String, List<String>>{
      'movie': ['summary', 'genres', 'directors', 'writers', 'actors'],
      'book': ['summary', 'genres', 'authors'],
      'game': ['summary', 'genres', 'platforms', 'versions', 'developers'],
      'note': ['content', 'tags'],
      'movieCharacter': ['role', 'description', 'tags'],
      'bookCharacter': ['role', 'description', 'tags'],
      'gameCharacter': ['role', 'description', 'tags'],
      'episode': ['review', 'episode_no'],
      'chapter': ['review', 'chapter_no'],
      'level': ['review', 'level_no'],
    };
    final parentKind = switch (kind) {
      'movieCharacter' || 'episode' => 'movie',
      'bookCharacter' || 'chapter' => 'book',
      'gameCharacter' || 'level' => 'game',
      _ => null,
    };
    var body = [
      for (final field in fields[kind] ?? <String>[]) ..._text(data[field])
    ];
    if (kind == 'custom') {
      final values = CustomModuleItem.fromJson(data).data;
      body = [
        for (final entry in values.entries)
          if (!imageKeys.contains(entry.key)) ..._text(entry.value)
      ];
    }
    return SearchDocument(
      kind: kind,
      id: data['id'].toString(),
      parentKind: parentKind,
      parentId:
          parentKind == null ? null : data['${parentKind}_id']?.toString(),
      title: (data['title'] ?? data['name'] ?? '').toString(),
      aliases:
          parseStringListGeneric(data['alternate_titles'] ?? data['aliases']),
      body: body,
      data: Map<String, dynamic>.from(data),
    );
  }

  Map<String, Object?> toRow() => {
        'doc_key': key,
        'kind': kind,
        'entity_id': id,
        'parent_kind': parentKind,
        'parent_id': parentId,
        'fields_json':
            jsonEncode({'title': title, 'aliases': aliases, 'body': body}),
        'data_json': jsonEncode(data),
      };

  factory SearchDocument.fromRow(Map<String, Object?> row) {
    final fields = jsonDecode(row['fields_json'] as String) as Map;
    return SearchDocument(
        kind: row['kind'] as String,
        id: row['entity_id'] as String,
        parentKind: row['parent_kind'] as String?,
        parentId: row['parent_id'] as String?,
        title: fields['title'] as String,
        aliases: List<String>.from(fields['aliases']),
        body: List<String>.from(fields['body']),
        data: Map<String, dynamic>.from(
            jsonDecode(row['data_json'] as String) as Map));
  }
}

class SearchHit {
  final SearchDocument document;
  final double score;
  const SearchHit(this.document, this.score);
}
