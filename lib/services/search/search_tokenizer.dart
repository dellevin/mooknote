import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 离线词典最大匹配；专名/未登录词由二、三字片段补召回。
class SearchTokenizer {
  static Future<void>? _initializing;
  static Set<String> _dictionary = {};
  static const _stopWords = {'的', '了', '和', '与', '之', '第', '部', '季', '卷', '册'};

  static Future<void> initialize() => _initializing ??= _load();

  static Future<void> _load() async {
    final text = await rootBundle.loadString('assets/search/dict.txt');
    _dictionary = await compute(_parseDictionary, text);
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(['jieba dictionary'],
          await rootBundle.loadString('assets/search/LICENSE'));
    });
  }

  static Set<String> _parseDictionary(String text) => {
        for (final line in text.split('\n'))
          if (line.contains(' '))
            line.substring(0, line.indexOf(' ')).toLowerCase(),
      };

  static String normalize(String value) {
    var text = String.fromCharCodes(
            value.runes.map((r) => r >= 0xff01 && r <= 0xff5e ? r - 0xfee0 : r))
        .toLowerCase();
    const roman = {
      'ⅰ': '1',
      'ⅱ': '2',
      'ⅲ': '3',
      'ⅳ': '4',
      'ⅴ': '5',
      'ⅵ': '6',
      'ⅶ': '7',
      'ⅷ': '8',
      'ⅸ': '9',
      'ⅹ': '10'
    };
    roman.forEach((key, value) => text = text.replaceAll(key, value));
    const numbers = {
      '一': '1',
      '二': '2',
      '三': '3',
      '四': '4',
      '五': '5',
      '六': '6',
      '七': '7',
      '八': '8',
      '九': '9',
      '十': '10'
    };
    text = text.replaceAllMapped(RegExp(r'第([一二三四五六七八九十]|[0-9]+)(部|季|卷|册)'),
        (m) => numbers[m[1]] ?? m[1]!);
    return text.replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');
  }

  static List<String> words(String text) {
    final result = <String>[];
    for (final match
        in RegExp(r'[㐀-鿿]+|[a-zA-Z0-9]+').allMatches(text.toLowerCase())) {
      final run = match[0]!;
      if (!RegExp(r'[㐀-鿿]').hasMatch(run)) {
        result.add(run);
        continue;
      }
      for (var i = 0; i < run.length;) {
        var length = (run.length - i).clamp(1, 16);
        while (
            length > 1 && !_dictionary.contains(run.substring(i, i + length))) {
          length--;
        }
        final word = run.substring(i, i + length);
        if (!_stopWords.contains(word)) result.add(word);
        i += length;
      }
    }
    return result;
  }

  static Set<String> terms(String text) {
    final result = words(text).toSet();
    final normalized = normalize(text);
    if (normalized.isEmpty) return result;
    for (final run in RegExp(r'[㐀-鿿a-z0-9]+').allMatches(normalized)) {
      final value = run[0]!;
      for (var size = 1; size <= 3; size++) {
        for (var i = 0; i + size <= value.length; i++) {
          result.add(value.substring(i, i + size));
        }
      }
    }
    result.add('=$normalized');
    return result;
  }
}
