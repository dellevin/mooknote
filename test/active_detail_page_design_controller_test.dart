import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/detail_page/active_detail_page_design_controller.dart';
import 'package:mooknote/models/data_models.dart';

void main() {
  test('content modules follow design order and skip header/unknown ids', () {
    final now = DateTime.utc(2026, 1, 1);
    final design = DetailPageDesign(
      id: 'd1',
      mediaType: DetailPageMediaType.movie,
      name: 'Mixed',
      createdAt: now,
      updatedAt: now,
      modules: [
        DetailPageModuleConfig(id: DetailPageModuleId.summary, visible: false),
        DetailPageModuleConfig(id: 'future-module'),
        DetailPageModuleConfig(id: DetailPageModuleId.reviews),
        DetailPageModuleConfig(id: DetailPageModuleId.header),
      ],
    );

    final modules = ActiveDetailPageDesignController.contentModules(design);
    expect(modules.map((m) => m.id), [
      DetailPageModuleId.summary,
      DetailPageModuleId.reviews,
      DetailPageModuleId.credits,
      DetailPageModuleId.genres,
      DetailPageModuleId.characters,
      DetailPageModuleId.people,
      DetailPageModuleId.extra,
    ]);
    expect(modules.first.visible, isFalse);
  });

  test('missing damaged header falls back to standard', () {
    final now = DateTime.utc(2026, 1, 1);
    final template = DetailPageDesign.template(
      id: 'd1',
      mediaType: DetailPageMediaType.movie,
      name: 'Default',
      style: DetailPageModuleStyle.douban,
      createdAt: now,
    );
    final design = template.copyWith(
      modules: template.modules
          .where((module) => module.id != DetailPageModuleId.header)
          .toList(),
    );

    expect(
      ActiveDetailPageDesignController.headerOf(design).style,
      DetailPageModuleStyle.standard,
    );
  });
}
