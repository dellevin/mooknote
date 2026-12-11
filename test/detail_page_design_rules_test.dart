import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/detail_page/detail_page_design_rules.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('legacy detail page initialization', () {
    test('maps all four legacy styles without forcing frosted glass', () {
      expect(DetailPageDesignRules.initialStyleFromLegacy(0),
          DetailPageModuleStyle.standard);
      expect(DetailPageDesignRules.initialStyleFromLegacy(1),
          DetailPageModuleStyle.standard);
      expect(DetailPageDesignRules.initialStyleFromLegacy(2),
          DetailPageModuleStyle.minimal);
      expect(DetailPageDesignRules.initialStyleFromLegacy(3),
          DetailPageModuleStyle.douban);
      expect(DetailPageDesignRules.initialStyleFromLegacy(99),
          DetailPageModuleStyle.standard);
    });

    test('first design copies legacy order and visibility without rewriting it',
        () async {
      final legacyModules = [
        {'id': 'reviews', 'visible': false},
        {'id': 'summary', 'visible': false},
        {'id': 'genres', 'visible': true},
      ];
      final rawModules = jsonEncode(legacyModules);
      SharedPreferences.setMockInitialValues({
        'detailPageStyle_movie': 3,
        'detailModules_movie': rawModules,
        'detailReviewsMergedV1': true,
        'detailCharactersMergedV1': true,
      });
      await UserPrefs.init();
      final prefs = UserPrefs();

      final style = DetailPageDesignRules.initialStyleFromLegacy(
        prefs.detailPageStyleForType(DetailPageMediaType.movie),
      );
      final modules = DetailPageDesignRules.firstModules(
        legacyModules: prefs.getDetailModules(DetailPageMediaType.movie),
        style: style,
      );

      expect(style, DetailPageModuleStyle.douban);
      expect(
        modules.map((module) => module.id).take(4),
        [
          DetailPageModuleId.header,
          DetailPageModuleId.reviews,
          DetailPageModuleId.summary,
          DetailPageModuleId.genres,
        ],
      );
      expect(
        modules.firstWhere((module) => module.id == 'reviews').visible,
        isFalse,
      );
      expect(
        modules.firstWhere((module) => module.id == 'summary').visible,
        isFalse,
      );
      expect(
        modules.firstWhere((module) => module.id == 'genres').visible,
        isTrue,
      );
      expect(modules, hasLength(8));
      expect(modules.map((module) => module.style),
          everyElement(DetailPageModuleStyle.douban));
      expect(prefs.detailPageStyleForType(DetailPageMediaType.movie), 3);
      expect(prefs.prefs.getString('detailModules_movie'), rawModules);
    });
  });

  group('detail page editor rules', () {
    test('header visibility is preserved and can be changed', () {
      final modules = [
        DetailPageModuleConfig(
          id: DetailPageModuleId.header,
          visible: false,
        ),
        DetailPageModuleConfig(id: DetailPageModuleId.summary),
      ];

      final prepared = DetailPageDesignRules.prepareForEditor(modules);
      expect(prepared.first.visible, isFalse);

      final updated = DetailPageDesignRules.updateModule(
        prepared,
        DetailPageModuleId.header,
        visible: true,
      );
      expect(updated.first.visible, isTrue);
    });

    test('updates content visibility and style', () {
      final modules = [
        DetailPageModuleConfig(id: DetailPageModuleId.header),
        DetailPageModuleConfig(id: DetailPageModuleId.summary),
      ];

      final updated = DetailPageDesignRules.updateModule(
        modules,
        DetailPageModuleId.summary,
        visible: false,
        style: DetailPageModuleStyle.minimal,
      );

      expect(updated[1].visible, isFalse);
      expect(updated[1].style, DetailPageModuleStyle.minimal);
      expect(updated.first.visible, isTrue);
    });

    test('reorders editable modules while preserving unknown module slots', () {
      final unknown = DetailPageModuleConfig(id: 'future-module');
      final modules = [
        DetailPageModuleConfig(id: DetailPageModuleId.header),
        DetailPageModuleConfig(id: DetailPageModuleId.credits),
        unknown,
        DetailPageModuleConfig(id: DetailPageModuleId.genres),
        DetailPageModuleConfig(id: DetailPageModuleId.summary),
      ];

      final reordered = DetailPageDesignRules.reorderModules(modules, 1, 4);

      expect(
        reordered.map((module) => module.id),
        [
          DetailPageModuleId.header,
          DetailPageModuleId.genres,
          'future-module',
          DetailPageModuleId.summary,
          DetailPageModuleId.credits,
        ],
      );
      expect(reordered[2], same(unknown));
    });

    test('header always remains first for any reorder indexes', () {
      final unknown = DetailPageModuleConfig(id: 'future-module');
      final modules = [
        DetailPageModuleConfig(id: DetailPageModuleId.header),
        DetailPageModuleConfig(id: DetailPageModuleId.credits),
        unknown,
        DetailPageModuleConfig(id: DetailPageModuleId.genres),
        DetailPageModuleConfig(id: DetailPageModuleId.summary),
      ];

      for (final oldIndex in [0, 1, 2, 3, -1, 4, 100]) {
        for (final newIndex in [0, 1, 2, 3, 4, -1, 5, 100]) {
          final reordered = DetailPageDesignRules.reorderModules(
            modules,
            oldIndex,
            newIndex,
          );
          final reason = 'oldIndex=$oldIndex, newIndex=$newIndex';

          expect(
            reordered.first.id,
            DetailPageModuleId.header,
            reason: reason,
          );
          expect(reordered, hasLength(modules.length), reason: reason);
          expect(reordered[2], same(unknown), reason: reason);
          expect(
            reordered.map((module) => module.id).toSet(),
            {
              DetailPageModuleId.header,
              DetailPageModuleId.credits,
              DetailPageModuleId.genres,
              DetailPageModuleId.summary,
              'future-module',
            },
            reason: reason,
          );
        }
      }
    });
  });
}
