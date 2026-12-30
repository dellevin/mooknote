import 'search_document.dart';
import 'search_tokenizer.dart';

/// 本地持久索引与云端内存倒排索引共用评分；姓名匹配不使用模糊分词。
class SearchRanking {
  static double score(SearchDocument doc, String query, SearchMode mode,
      {Iterable<String> names = const [], Set<String>? queryWords}) {
    final keyword = SearchTokenizer.normalize(query);
    if (mode == SearchMode.sameCharacter) {
      final queries = [query, ...names]
          .map(SearchTokenizer.normalize)
          .where((n) => n.isNotEmpty)
          .toSet();
      if (!doc.names.any(queries.contains)) return 0;
      return SearchTokenizer.normalize(doc.title) == keyword ? 1000 : 900;
    }
    if (keyword.isEmpty) return 1;
    final title = SearchTokenizer.normalize(doc.title);
    final aliases = doc.aliases.map(SearchTokenizer.normalize).toList();
    if (title == keyword) return 1000;
    if (aliases.contains(keyword)) return 900;
    if (title.contains(keyword)) return 800 + keyword.length / title.length;
    if (aliases.any((v) => v.contains(keyword))) return 750;
    final words = (queryWords ?? SearchTokenizer.words(query).toSet())
        .where((w) =>
            mode != SearchMode.relatedWork || !RegExp(r'^\d+$').hasMatch(w))
        .toSet();
    if (mode == SearchMode.relatedWork) {
      if (title.isNotEmpty && keyword.contains(title)) return 700;
      final common = _longestCommon(title, keyword);
      final overlap = words.where(title.contains).toSet();
      if (common < 4 &&
          !(overlap.length >= 2 && overlap.any((w) => w.length >= 2))) {
        return 0;
      }
      return 400 + 100 * common / keyword.length + overlap.length;
    }
    final body = doc.body.map(SearchTokenizer.normalize).toList();
    if (body.any((v) => v.contains(keyword))) {
      return 300;
    }
    final values = [title, ...aliases, ...body];
    if (words.isNotEmpty &&
        words.every((word) => values.any((value) => value.contains(word)))) {
      return 400 + 100 * words.where(title.contains).length / words.length;
    }
    return 0;
  }

  static int _longestCommon(String a, String b) {
    var previous = List<int>.filled(b.length + 1, 0);
    var longest = 0;
    for (var i = 0; i < a.length; i++) {
      final next = List<int>.filled(b.length + 1, 0);
      for (var j = 0; j < b.length; j++) {
        if (a[i] == b[j]) {
          next[j + 1] = previous[j] + 1;
          if (next[j + 1] > longest) longest = next[j + 1];
        }
      }
      previous = next;
    }
    return longest;
  }
}

class MemorySearchIndex {
  final Map<String, SearchDocument> documents;
  final Map<String, Set<String>> _postings = {};
  MemorySearchIndex(Iterable<SearchDocument> values)
      : documents = {for (final doc in values) doc.key: doc} {
    for (final doc in documents.values) {
      for (final term in doc.terms) {
        _postings.putIfAbsent(term, () => {}).add(doc.key);
      }
    }
  }

  List<SearchHit> search(String query,
      {SearchMode mode = SearchMode.fullText,
      Set<String>? kinds,
      Iterable<String> names = const []}) {
    final terms = mode == SearchMode.sameCharacter
        ? {
            for (final name in [query, ...names])
              '=${SearchTokenizer.normalize(name)}'
          }
        : SearchTokenizer.terms(query);
    final candidates = query.trim().isEmpty && mode != SearchMode.sameCharacter
        ? documents.keys.toSet()
        : {for (final term in terms) ...?_postings[term]};
    return rank(candidates.map((key) => documents[key]!), query,
        mode: mode, kinds: kinds, names: names);
  }

  static List<SearchHit> rank(Iterable<SearchDocument> documents, String query,
      {SearchMode mode = SearchMode.fullText,
      Set<String>? kinds,
      Iterable<String> names = const [],
      Set<String>? queryWords}) {
    final words = queryWords ?? SearchTokenizer.words(query).toSet();
    final hits = <SearchHit>[];
    for (final doc in documents) {
      if (kinds != null && !kinds.contains(doc.kind)) continue;
      final score = SearchRanking.score(doc, query, mode,
          names: names, queryWords: words);
      if (score > 0) hits.add(SearchHit(doc, score));
    }
    hits.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : a.document.key.compareTo(b.document.key);
    });
    return hits;
  }
}
