import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import 'genre_icon.dart';
import 'markdown_link.dart';
import 'person_name_link.dart';

/// 书籍与游戏自定义详情页共用的元数据、标签和简介样式。
class CustomDetailModuleContent extends StatefulWidget {
  final String mediaType;
  final String moduleId;
  final String style;
  final List<({String label, String value})> metadata;
  final List<String> genres;
  final String summary;

  const CustomDetailModuleContent({
    super.key,
    required this.mediaType,
    required this.moduleId,
    required this.style,
    this.metadata = const [],
    this.genres = const [],
    this.summary = '',
  });

  @override
  State<CustomDetailModuleContent> createState() =>
      _CustomDetailModuleContentState();
}

class _CustomDetailModuleContentState extends State<CustomDetailModuleContent> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return switch (widget.moduleId) {
      DetailPageModuleId.credits => _metadata(context),
      DetailPageModuleId.genres => _genres(context),
      _ => _summary(context),
    };
  }

  Widget _metadataValue(
    String label,
    String value,
    TextStyle style, {
    int? maxLines,
    TextOverflow? overflow,
  }) {
    if (isPersonMetadataLabel(label)) {
      return PersonNamesText.value(
        value,
        separator: '、',
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    return Text(value, style: style, maxLines: maxLines, overflow: overflow);
  }

  Widget _metadata(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (widget.metadata.isEmpty) return const SizedBox.shrink();
    if (widget.style == DetailPageModuleStyle.card) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 10.0;
            final cardWidth = (constraints.maxWidth - spacing) / 2;
            return Wrap(
              key: const ValueKey('custom-metadata-cards'),
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var index = 0; index < widget.metadata.length; index++)
                  SizedBox(
                    key: ValueKey('custom-metadata-card-$index'),
                    width: cardWidth,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.metadata[index].label.tr,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.42),
                            ),
                          ),
                          const SizedBox(height: 5),
                          _metadataValue(
                            widget.metadata[index].label,
                            widget.metadata[index].value,
                            const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }
    if (widget.style == DetailPageModuleStyle.focus) {
      var primaryIndex = 0;
      if (widget.mediaType == DetailPageMediaType.game) {
        final developerIndex =
            widget.metadata.indexWhere((row) => row.label == '开发者');
        if (developerIndex != -1) primaryIndex = developerIndex;
      }
      final primary = widget.metadata[primaryIndex];
      final secondary = [
        for (var index = 0; index < widget.metadata.length; index++)
          if (index != primaryIndex) widget.metadata[index],
      ];
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(primary.label.tr,
              style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 5),
          _metadataValue(primary.label, primary.value,
              const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          if (secondary.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final row in secondary)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${row.label.tr}：',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: colors.onSurface.withValues(alpha: 0.55))),
                    Expanded(
                      child: _metadataValue(
                        row.label,
                        row.value,
                        TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: colors.onSurface.withValues(alpha: 0.55)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      child: Column(
        children: [
          for (var rowIndex = 0; rowIndex < widget.metadata.length; rowIndex++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      widget.metadata[rowIndex].label.tr,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.42),
                      ),
                    ),
                  ),
                  Expanded(
                    child: widget.style == DetailPageModuleStyle.standard
                        ? _metadataValue(
                            widget.metadata[rowIndex].label,
                            widget.metadata[rowIndex].value,
                            const TextStyle(fontSize: 13, height: 1.55),
                          )
                        : Builder(
                            builder: (context) {
                              final values = widget.metadata[rowIndex].value
                                  .split(RegExp('[、，]'));
                              return Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (var valueIndex = 0;
                                      valueIndex < values.length;
                                      valueIndex++)
                                    Builder(builder: (context) {
                                      final tag = _tag(
                                        colors,
                                        values[valueIndex],
                                        colorIndex: rowIndex + valueIndex,
                                        colorful: widget.style ==
                                            DetailPageModuleStyle.douban,
                                        outlined: widget.style ==
                                            DetailPageModuleStyle.outline,
                                      );
                                      if (!isPersonMetadataLabel(
                                          widget.metadata[rowIndex].label)) {
                                        return tag;
                                      }
                                      return GestureDetector(
                                        onTap: () => PersonNameLookup.open(
                                            context, values[valueIndex]),
                                        child: tag,
                                      );
                                    }),
                                ],
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _genres(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (widget.genres.isEmpty) return const SizedBox.shrink();
    if (widget.style == DetailPageModuleStyle.standard) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        child: Text(widget.genres.join('，'),
            style: const TextStyle(fontSize: 13, height: 1.6)),
      );
    }
    if (widget.style == DetailPageModuleStyle.card) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var index = 0; index < widget.genres.length; index++)
                _tag(colors, widget.genres[index], colorIndex: index),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var index = 0; index < widget.genres.length; index++)
            widget.style == DetailPageModuleStyle.iconTags
                ? Chip(
                    avatar: GenreIcon(
                      mediaType: widget.mediaType,
                      genre: widget.genres[index],
                      fallback: Icons.local_offer_outlined,
                      size: 14,
                    ),
                    label: Text(widget.genres[index]),
                    visualDensity: VisualDensity.compact,
                  )
                : _tag(
                    colors,
                    widget.genres[index],
                    colorIndex: index,
                    colorful: widget.style == DetailPageModuleStyle.douban,
                    outlined: widget.style == DetailPageModuleStyle.outline,
                  ),
        ],
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = widget.summary;
    final expandable = widget.style == DetailPageModuleStyle.expandable;
    final content = text.isEmpty
        ? Padding(
            key: const ValueKey('custom-summary-empty'),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                '暂无{label}'.trf({'label': '简介'.tr}),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ),
          )
        : expandable
            ? Text(
                text,
                maxLines: !_expanded ? 4 : null,
                overflow: !_expanded ? TextOverflow.ellipsis : null,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.8,
                  color: colors.onSurface.withValues(alpha: 0.82),
                ),
              )
            : MarkdownLinkText(
                data: text,
                preserveBlankLines: true,
                style: TextStyle(
                  fontSize:
                      widget.style == DetailPageModuleStyle.reading ? 16 : 14.5,
                  height:
                      widget.style == DetailPageModuleStyle.reading ? 2 : 1.8,
                  color: colors.onSurface.withValues(alpha: 0.82),
                ),
              );

    Widget body = Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(width: double.infinity, child: content),
    );
    if (widget.style == DetailPageModuleStyle.standard) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: SizedBox(width: double.infinity, child: content),
      );
    } else if (widget.style == DetailPageModuleStyle.card) {
      body = Container(
        margin: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: _summaryTitle(colors),
          ),
          body,
        ]),
      );
    } else if (widget.style == DetailPageModuleStyle.outline) {
      body = Container(
        margin: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(14),
        ),
        child: body,
      );
    } else if (widget.style == DetailPageModuleStyle.douban) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.format_quote_rounded,
              size: 24, color: colors.onSurface.withValues(alpha: 0.22)),
          const SizedBox(width: 10),
          Expanded(child: content),
        ]),
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(28, 18, 28, 10),
        child: SizedBox(width: double.infinity, child: content),
      );
    }

    if (widget.style != DetailPageModuleStyle.card) {
      final horizontalPadding =
          widget.style == DetailPageModuleStyle.reading ? 28.0 : 24.0;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              16,
              horizontalPadding,
              0,
            ),
            child: _summaryTitle(colors),
          ),
          body,
        ],
      );
    }

    if (!expandable || text.length < 120) return body;
    return Column(children: [
      body,
      TextButton(
        onPressed: () => setState(() => _expanded = !_expanded),
        child: Text((_expanded ? '收起' : '展开全部').tr),
      ),
    ]);
  }

  Widget _summaryTitle(ColorScheme colors) {
    return Row(
      key: const ValueKey('custom-summary-title'),
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: colors.onSurface,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '简介'.tr,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _tag(
    ColorScheme colors,
    String value, {
    int colorIndex = 0,
    bool colorful = false,
    bool outlined = false,
  }) {
    const palette = [
      Color(0xFFE57373),
      Color(0xFF64B5F6),
      Color(0xFF81C784),
      Color(0xFFFFB74D),
      Color(0xFFBA68C8),
    ];
    final base = palette[colorIndex % palette.length];
    final isDark = colors.brightness == Brightness.dark;
    final background = colorful
        ? base.withValues(alpha: isDark ? 0.22 : 0.13)
        : outlined
            ? Colors.transparent
            : colors.onSurface.withValues(alpha: 0.07);
    final foreground = colorful
        ? (isDark
            ? Color.lerp(base, Colors.white, 0.78)!
            : Color.lerp(base, Colors.black, 0.32)!)
        : colors.onSurface.withValues(alpha: 0.82);

    return Container(
      key: ValueKey('custom-metadata-tag-$colorIndex'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: outlined
            ? Border.all(color: colors.outlineVariant, width: 0.8)
            : null,
      ),
      child: Text(
        value,
        style: TextStyle(fontSize: 12, color: foreground),
      ),
    );
  }
}
