import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 2, 3, 4, 5);
  final updatedAt = DateTime.utc(2026, 2, 3, 4, 5, 6);

  group('DetailPageDesign JSON', () {
    test('round-trips every media type and module style', () {
      for (final mediaType in DetailPageMediaType.values) {
        for (final style in DetailPageModuleStyle.values) {
          final design = DetailPageDesign.template(
            id: '$mediaType-$style',
            mediaType: mediaType,
            name: '$mediaType $style',
            style: style,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ).copyWith(isActive: true, isDeleted: true);

          final restored = DetailPageDesign.fromJson(design.toJson());

          expect(restored.id, design.id);
          expect(restored.mediaType, mediaType);
          expect(restored.name, design.name);
          expect(restored.modules.map((module) => module.id),
              DetailPageModuleId.values);
          expect(restored.modules.map((module) => module.style),
              everyElement(style));
          expect(restored.modules.map((module) => module.visible),
              everyElement(isTrue));
          expect(restored.isActive, isTrue);
          expect(restored.isDeleted, isTrue);
          expect(restored.createdAt.toUtc(), createdAt);
          expect(restored.updatedAt.toUtc(), updatedAt);
        }
      }
    });

    test('supports the associated people poster style', () {
      expect(
        DetailPageModuleStyle.moviePeopleValues,
        contains(DetailPageModuleStyle.personPoster),
      );
      expect(
        DetailPageModuleStyle.normalize(DetailPageModuleStyle.personPoster),
        DetailPageModuleStyle.personPoster,
      );
    });

    test('round-trips content layout independently from module styles', () {
      final design = DetailPageDesign.template(
        id: 'layout',
        mediaType: DetailPageMediaType.movie,
        name: 'Layout',
        style: DetailPageModuleStyle.standard,
        createdAt: createdAt,
      ).copyWith(contentLayout: DetailPageContentLayout.tabs);

      final restored = DetailPageDesign.fromJson(design.toJson());

      expect(restored.contentLayout, DetailPageContentLayout.tabs);
      expect(restored.modules.first.style, DetailPageModuleStyle.standard);
      expect(
        restored.copyWith(contentLayout: 'unknown').contentLayout,
        DetailPageContentLayout.vertical,
      );
    });

    test('round-trips frosted theme and defaults legacy designs to minimal',
        () {
      final design = DetailPageDesign.template(
        id: 'theme',
        mediaType: DetailPageMediaType.book,
        name: 'Theme',
        style: DetailPageModuleStyle.standard,
        createdAt: createdAt,
      ).copyWith(theme: DetailPageTheme.frosted);

      final restored = DetailPageDesign.fromJson(design.toJson());
      expect(restored.theme, DetailPageTheme.frosted);
      expect(
        restored.copyWith(theme: 'unknown').theme,
        DetailPageTheme.minimal,
      );

      final legacyJson = design.toJson()..remove('theme');
      expect(
        DetailPageDesign.fromJson(legacyJson).theme,
        DetailPageTheme.minimal,
      );
    });

    test('round-trips character preview count per module', () {
      final inherited = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.characters,
      });
      final all = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.characters,
        'preview_count': 0,
      });
      final limited = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.characters,
        'preview_count': '6',
      });
      final invalid = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.characters,
        'preview_count': -1,
      });

      expect(inherited.previewCount, isNull);
      expect(inherited.toJson().containsKey('preview_count'), isFalse);
      expect(all.previewCount, 0);
      expect(limited.previewCount, 6);
      expect(invalid.previewCount, isNull);

      final restored = DetailPageModuleConfig.fromJson(all.toJson());
      expect(restored.previewCount, 0);
      expect(restored.copyWith(previewCount: 3).previewCount, 3);
    });

    test('round-trips child module styles', () {
      final config = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.extra,
        'style': DetailPageModuleStyle.standard,
        'child_styles': {
          'progress': DetailPageModuleStyle.grid,
          'posters': DetailPageModuleStyle.card,
        },
      });

      expect(config.childStyles['progress'], DetailPageModuleStyle.grid);
      expect(config.childStyles['posters'], DetailPageModuleStyle.card);
      final restored = DetailPageModuleConfig.fromJson(config.toJson());
      expect(restored.childStyles, config.childStyles);
    });

    test('rejects unsupported media types', () {
      expect(
        () => DetailPageDesign(
          id: 'invalid',
          mediaType: 'note',
          name: 'Invalid',
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
        throwsArgumentError,
      );
      expect(
        () => DetailPageDesign.fromJson({
          'id': 'invalid-json',
          'media_type': 'music',
          'name': 'Invalid JSON',
          'modules_json': '[]',
          'created_at': createdAt.toIso8601String(),
          'updated_at': updatedAt.toIso8601String(),
        }),
        throwsArgumentError,
      );
    });
  });

  group('DetailPageDesign normalization', () {
    test('falls back unknown styles to standard', () {
      final config = DetailPageModuleConfig.fromJson({
        'id': DetailPageModuleId.header,
        'style': 'future-style',
      });

      expect(config.style, DetailPageModuleStyle.standard);
      expect(
        config.copyWith(style: 'also-unknown').style,
        DetailPageModuleStyle.standard,
      );
    });

    test('deduplicates modules, keeps unknown modules, and fills missing ones',
        () {
      final design = DetailPageDesign.fromJson({
        'id': 'mixed',
        'media_type': DetailPageMediaType.movie,
        'name': 'Mixed',
        'modules_json': jsonEncode([
          {
            'id': DetailPageModuleId.summary,
            'visible': false,
            'style': DetailPageModuleStyle.minimal,
          },
          {
            'id': DetailPageModuleId.summary,
            'visible': true,
            'style': DetailPageModuleStyle.douban,
          },
          {'id': 'future-module', 'style': DetailPageModuleStyle.douban},
          {'id': '', 'style': DetailPageModuleStyle.minimal},
          'bad-entry',
        ]),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      });

      expect(design.modules.take(2).map((module) => module.id),
          [DetailPageModuleId.summary, 'future-module']);
      expect(
        design.modules
            .where((module) => module.id == DetailPageModuleId.summary),
        hasLength(1),
      );
      expect(design.modules.first.visible, isFalse);
      expect(design.modules.first.style, DetailPageModuleStyle.minimal);
      expect(
        design.modules
            .where((module) => DetailPageModuleId.isSupported(module.id))
            .map((module) => module.id)
            .toSet(),
        DetailPageModuleId.values.toSet(),
      );
      expect(design.modules, hasLength(DetailPageModuleId.values.length + 1));
    });

    test('malformed module JSON still produces all standard modules', () {
      final design = DetailPageDesign.fromJson({
        'id': 'malformed',
        'media_type': DetailPageMediaType.book,
        'name': 'Malformed',
        'modules_json': '{not-json',
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      });

      expect(
          design.modules.map((module) => module.id), DetailPageModuleId.values);
      expect(design.modules.map((module) => module.style),
          everyElement(DetailPageModuleStyle.standard));
    });
  });

  group('DetailPageDesign templates', () {
    test('all three templates contain header and seven content modules', () {
      for (final style in DetailPageModuleStyle.values) {
        final design = DetailPageDesign.template(
          id: style,
          mediaType: DetailPageMediaType.game,
          name: style,
          style: style,
          createdAt: createdAt,
        );

        expect(design.modules, hasLength(8));
        expect(design.modules.map((module) => module.id),
            DetailPageModuleId.values);
        expect(design.modules.first.id, DetailPageModuleId.header);
        expect(
            design.modules.map((module) => module.style), everyElement(style));
      }
    });
  });
}
