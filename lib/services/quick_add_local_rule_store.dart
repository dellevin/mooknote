import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../utils/user_prefs.dart';

class QuickAddLocalRule {
  const QuickAddLocalRule({
    required this.id,
    required this.name,
    required this.script,
  });

  final String id;
  final String name;
  final String script;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'script': script,
      };

  factory QuickAddLocalRule.fromJson(Map<String, dynamic> json) =>
      QuickAddLocalRule(
        id: json['id'] as String,
        name: json['name'] as String,
        script: json['script'] as String,
      );
}

class QuickAddLocalRuleStore {
  static const _key = 'quickAddLocalRules';
  static const _uuid = Uuid();

  List<QuickAddLocalRule> getAll() {
    final raw = UserPrefs().prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => QuickAddLocalRule.fromJson(
                Map<String, dynamic>.from(item),
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(QuickAddLocalRule rule) async {
    final rules = [...getAll()];
    final index = rules.indexWhere((item) => item.id == rule.id);
    if (index == -1) {
      rules.add(rule);
    } else {
      rules[index] = rule;
    }
    await _write(rules);
  }

  Future<void> delete(String id) async {
    final rules = [...getAll()]..removeWhere((rule) => rule.id == id);
    await _write(rules);
  }

  String createId() => _uuid.v4();

  Future<void> _write(List<QuickAddLocalRule> rules) =>
      UserPrefs().prefs.setString(
            _key,
            jsonEncode(rules.map((rule) => rule.toJson()).toList()),
          );
}
