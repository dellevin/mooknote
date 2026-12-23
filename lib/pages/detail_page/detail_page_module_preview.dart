import 'package:flutter/material.dart';

import '../../models/data_models.dart';

/// 详情页方案编辑器使用的轻量缩略预览。
///
/// 预览只表达版式层级，不读取真实媒体数据，避免编辑器依赖具体详情页状态。
class DetailPageModulePreview extends StatelessWidget {
  final String mediaType;
  final String moduleId;
  final String style;
  final bool framed;

  const DetailPageModulePreview({
    super.key,
    required this.mediaType,
    required this.moduleId,
    required this.style,
    this.framed = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isMinimal = style == DetailPageModuleStyle.minimal;
    final isDouban = style == DetailPageModuleStyle.douban;
    final isImmersive = style == DetailPageModuleStyle.immersive;
    final isHeader = moduleId == DetailPageModuleId.header;
    final darkHeader = isHeader && (isDouban || isImmersive);
    final foreground = darkHeader ? Colors.white : colors.onSurface;
    final muted = foreground.withValues(alpha: darkHeader ? 0.52 : 0.28);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: isHeader ? 118 : 96,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: darkHeader
            ? colors.onSurface
            : isMinimal
                ? (framed ? colors.surface : colors.surfaceContainerHigh)
                : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(framed || isMinimal ? 11 : 0),
        border: framed || isMinimal
            ? Border.all(
                color: darkHeader
                    ? Colors.white.withValues(alpha: 0.12)
                    : colors.outlineVariant.withValues(alpha: 0.7),
              )
            : null,
        boxShadow: framed && isMinimal
            ? [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: isHeader
            ? _buildHeader(colors, foreground, muted)
            : _buildModule(colors, foreground, muted),
      ),
    );
  }

  Widget _buildHeader(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    final isMinimal = style == DetailPageModuleStyle.minimal;
    final isDouban = style == DetailPageModuleStyle.douban;
    final isImmersive = style == DetailPageModuleStyle.immersive;
    final isMagazine = style == DetailPageModuleStyle.magazine;

    if (isImmersive) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Container(color: colors.surfaceContainerHighest),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.04),
                    Colors.black.withValues(alpha: 0.9),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 3,
            right: 3,
            bottom: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(Colors.white, 0.62, 9),
                const SizedBox(height: 7),
                _bar(Colors.white.withValues(alpha: 0.55), 0.42, 5),
              ],
            ),
          ),
        ],
      );
    }

    if (isMagazine) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(foreground, 0.35, 5),
                  const Spacer(),
                  _bar(foreground, 0.9, 11),
                  const SizedBox(height: 6),
                  _bar(foreground, 0.68, 11),
                  const SizedBox(height: 9),
                  _bar(muted, 0.55, 5),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Transform.rotate(
            angle: 0.035,
            child: _cover(colors, width: 54, height: 86, radius: 3),
          ),
        ],
      );
    }

    if (isMinimal) {
      return Column(
        children: [
          Expanded(
            child: Center(
              child: _cover(colors, width: 48, height: 72, radius: 7),
            ),
          ),
          const SizedBox(height: 7),
          _bar(foreground, 0.42, 7),
        ],
      );
    }

    if (isDouban) {
      return Stack(
        children: [
          Positioned(
            right: -12,
            top: -12,
            bottom: -12,
            child: Container(
              width: 120,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.transparent,
                    Colors.white.withValues(alpha: 0.08),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              _cover(colors, width: 52, height: 82, radius: 7, dark: true),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bar(foreground, 0.78, 9),
                    const SizedBox(height: 8),
                    _bar(muted, 0.58, 6),
                    const SizedBox(height: 6),
                    _bar(muted, 0.4, 6),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.star_rounded,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.8)),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 24,
                          child: _bar(
                            foreground.withValues(alpha: 0.72),
                            1,
                            6,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                _mediaIcon(),
                size: 28,
                color: colors.onSurface.withValues(alpha: 0.22),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _bar(foreground, 0.48, 8),
      ],
    );
  }

  Widget _buildModule(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    if (moduleId == DetailPageModuleId.summary) {
      return _movieSummaryPreview(colors, foreground, muted);
    }
    if (moduleId == DetailPageModuleId.extra) {
      return _movieExtraPreview(colors, foreground, muted);
    }
    if (moduleId == 'progress' ||
        moduleId == 'posters' ||
        moduleId == 'excerpts' ||
        moduleId == 'screenshots') {
      return _movieExtraChildPreview(colors, foreground, muted);
    }
    if (moduleId == DetailPageModuleId.reviews) {
      return _movieReviewPreview(colors, foreground, muted);
    }
    if (moduleId == DetailPageModuleId.characters ||
        moduleId == DetailPageModuleId.people) {
      return _movieCharacterPeoplePreview(colors, foreground, muted);
    }
    if (moduleId == DetailPageModuleId.credits ||
        moduleId == DetailPageModuleId.genres) {
      return _movieMetadataPreview(colors, foreground, muted);
    }
    return switch (moduleId) {
      DetailPageModuleId.credits => _infoRows(foreground, muted),
      DetailPageModuleId.genres => _genrePills(colors, foreground),
      DetailPageModuleId.characters => _avatarRow(colors, foreground, muted),
      DetailPageModuleId.people => _avatarRow(colors, foreground, muted),
      DetailPageModuleId.reviews => _review(colors, foreground, muted),
      DetailPageModuleId.extra => _actions(colors, foreground),
      _ => _summary(foreground, muted),
    };
  }

  Widget _movieMetadataPreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    final rowCount = moduleId == DetailPageModuleId.credits ? 3 : 1;
    final tagCounts =
        moduleId == DetailPageModuleId.credits ? const [3, 2, 3] : const [4];
    if (style == DetailPageModuleStyle.card) {
      return _previewMetadataCards(colors, foreground, muted, rowCount);
    }
    if (style == DetailPageModuleStyle.people) {
      return _previewPeopleCards(colors, foreground, muted);
    }
    if (style == DetailPageModuleStyle.focus) {
      return _previewDirectorFocus(foreground, muted);
    }
    if (style == DetailPageModuleStyle.iconTags) {
      return _previewGenreIcons(colors, foreground);
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var row = 0; row < rowCount; row++) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 30,
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: _bar(muted, 1, 5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: style == DetailPageModuleStyle.standard
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: _bar(foreground, row == 0 ? 0.82 : 0.64, 6),
                      )
                    : Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (var index = 0; index < tagCounts[row]; index++)
                            _previewMetadataTag(colors, index),
                        ],
                      ),
              ),
            ],
          ),
          if (row < rowCount - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _previewMetadataTag(ColorScheme colors, int index) {
    const palette = [
      Color(0xFFE57373),
      Color(0xFF64B5F6),
      Color(0xFF81C784),
      Color(0xFFFFB74D),
      Color(0xFFBA68C8),
    ];
    final colorful = style == DetailPageModuleStyle.douban;
    final outlined = style == DetailPageModuleStyle.outline;
    return Container(
      width: const [38.0, 30.0, 46.0, 34.0][index % 4],
      height: 16,
      decoration: BoxDecoration(
        color: colorful
            ? palette[index % palette.length].withValues(alpha: 0.28)
            : outlined
                ? Colors.transparent
                : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: outlined
            ? Border.all(color: colors.outlineVariant, width: 0.8)
            : null,
      ),
    );
  }

  Widget _previewMetadataCards(
    ColorScheme colors,
    Color foreground,
    Color muted,
    int rowCount,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var row = 0; row < rowCount; row++)
          Container(
            height: rowCount == 3 ? 18 : 32,
            margin: EdgeInsets.only(bottom: row < rowCount - 1 ? 6 : 0),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: colors.outlineVariant, width: 0.6),
            ),
            child: Row(
              children: [
                SizedBox(width: 28, child: _bar(muted, 1, 4)),
                const SizedBox(width: 8),
                Expanded(child: _bar(foreground, row == 0 ? 0.72 : 0.54, 5)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _previewPeopleCards(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (var index = 0; index < 4; index++)
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: colors.surfaceContainerHighest,
                child: Icon(
                  Icons.person_outline,
                  size: 17,
                  color: foreground.withValues(alpha: 0.45),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(width: 42, child: _bar(foreground, 1, 5)),
              const SizedBox(height: 4),
              SizedBox(width: 26, child: _bar(muted, 1, 4)),
            ],
          ),
      ],
    );
  }

  Widget _previewDirectorFocus(Color foreground, Color muted) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 3, height: 32, color: foreground),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 34, child: _bar(muted, 1, 4)),
                  const SizedBox(height: 6),
                  _bar(foreground, 0.64, 9),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _bar(muted, 0.86, 5),
        const SizedBox(height: 6),
        _bar(muted, 0.62, 5),
      ],
    );
  }

  Widget _previewGenreIcons(ColorScheme colors, Color foreground) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var index = 0; index < 4; index++)
          Container(
            width: 54,
            height: 19,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.movie_outlined,
                  size: 10,
                  color: foreground.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 4),
                Expanded(child: _bar(foreground.withValues(alpha: 0.55), 1, 4)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _movieCharacterPeoplePreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    final isCharacters = moduleId == DetailPageModuleId.characters;
    if (style == DetailPageModuleStyle.list) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 0; index < 2; index++) ...[
            _previewPersonListRow(colors, foreground, muted),
            if (index == 0) const SizedBox(height: 8),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.grid) {
      return Row(
        children: [
          for (var index = 0; index < 2; index++) ...[
            Expanded(
              child: Container(
                height: 64,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant, width: 0.6),
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: colors.surfaceContainerHighest,
                      child: Icon(
                        Icons.person_outline,
                        size: 13,
                        color: foreground.withValues(alpha: 0.45),
                      ),
                    ),
                    const SizedBox(height: 5),
                    _bar(foreground, index == 0 ? 0.5 : 0.38, 5),
                    const SizedBox(height: 4),
                    _bar(muted, 0.68, 4),
                  ],
                ),
              ),
            ),
            if (index == 0) const SizedBox(width: 9),
          ],
        ],
      );
    }

    if ((style == DetailPageModuleStyle.douban && isCharacters) ||
        (style == DetailPageModuleStyle.personPoster && !isCharacters)) {
      return Row(
        children: [
          for (var index = 0; index < 3; index++) ...[
            Expanded(
              child: Container(
                height: 68,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Stack(
                  alignment: Alignment.bottomLeft,
                  children: [
                    Center(
                      child: Icon(
                        Icons.person_outline,
                        size: 24,
                        color: foreground.withValues(alpha: 0.25),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      right: 7,
                      bottom: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bar(Colors.white.withValues(alpha: 0.75), 0.8, 5),
                          const SizedBox(height: 4),
                          _bar(Colors.white.withValues(alpha: 0.4), 0.55, 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (index < 2) const SizedBox(width: 8),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.douban) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 0; index < 2; index++) ...[
            _previewPersonListRow(colors, foreground, muted),
            if (index == 0) const SizedBox(height: 8),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.minimal && !isCharacters) {
      return Wrap(
        spacing: 12,
        runSpacing: 14,
        alignment: WrapAlignment.center,
        children: [
          for (final width in [0.34, 0.25, 0.3, 0.22])
            SizedBox(
              width: 110 * width / 0.34,
              child: _bar(foreground.withValues(alpha: 0.65), 1, 6),
            ),
        ],
      );
    }

    return _avatarRow(colors, foreground, muted);
  }

  Widget _previewPersonListRow(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 8,
            backgroundColor: colors.surfaceContainerHighest,
            child: Icon(
              Icons.person_outline,
              size: 9,
              color: foreground.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(foreground, 0.32, 5),
                const SizedBox(height: 4),
                _bar(muted, 0.58, 4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRows(Color foreground, Color muted) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _labelValueRow(muted, foreground, 0.22, 0.58),
        const SizedBox(height: 12),
        _labelValueRow(muted, foreground, 0.16, 0.46),
        const SizedBox(height: 12),
        _labelValueRow(muted, foreground, 0.2, 0.66),
      ],
    );
  }

  Widget _genrePills(ColorScheme colors, Color foreground) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _pill(colors, foreground, 52),
          _pill(colors, foreground, 42),
          _pill(colors, foreground, 58),
          _pill(colors, foreground, 36),
        ],
      ),
    );
  }

  Widget _avatarRow(ColorScheme colors, Color foreground, Color muted) {
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colors.surfaceContainerHighest,
                  child: Icon(
                    Icons.person_outline,
                    size: 17,
                    color: foreground.withValues(alpha: 0.42),
                  ),
                ),
                const SizedBox(height: 7),
                _bar(muted, 0.55, 5),
              ],
            ),
          ),
          if (i < 2) const SizedBox(width: 10),
        ],
      ],
    );
  }

  Widget _movieSummaryPreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    final title = Row(
      children: [
        Container(
          width: 3,
          height: 12,
          decoration: BoxDecoration(
            color: foreground,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: _bar(foreground, 0.2, 6)),
      ],
    );
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bar(muted, 1, 5),
        const SizedBox(height: 7),
        _bar(muted, 0.92, 5),
        const SizedBox(height: 7),
        _bar(muted, style == DetailPageModuleStyle.reading ? 0.76 : 0.62, 5),
      ],
    );

    if (style == DetailPageModuleStyle.card) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant, width: 0.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            const SizedBox(height: 4),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 4),
            lines,
          ],
        ),
      );
    }

    if (style == DetailPageModuleStyle.outline ||
        style == DetailPageModuleStyle.douban ||
        style == DetailPageModuleStyle.standard) {
      final quoted = style == DetailPageModuleStyle.douban;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 9),
          Container(
            padding: quoted ? EdgeInsets.zero : const EdgeInsets.all(9),
            decoration: quoted
                ? null
                : BoxDecoration(
                    color: style == DetailPageModuleStyle.standard
                        ? colors.surfaceContainerHigh.withValues(alpha: 0.55)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: style == DetailPageModuleStyle.outline
                          ? colors.outlineVariant
                          : Colors.transparent,
                      width: 0.7,
                    ),
                  ),
            child: quoted
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        size: 13,
                        color: muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: lines),
                    ],
                  )
                : lines,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        SizedBox(height: style == DetailPageModuleStyle.reading ? 13 : 10),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: style == DetailPageModuleStyle.reading ? 5 : 0,
          ),
          child: lines,
        ),
        if (style == DetailPageModuleStyle.expandable)
          Align(
            alignment: Alignment.centerRight,
            child: Icon(
              Icons.keyboard_arrow_down,
              size: 14,
              color: foreground.withValues(alpha: 0.5),
            ),
          ),
      ],
    );
  }

  Widget _summary(Color foreground, Color muted) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bar(foreground, 0.28, 7),
        const SizedBox(height: 13),
        _bar(muted, 1, 6),
        const SizedBox(height: 8),
        _bar(muted, 0.9, 6),
        const SizedBox(height: 8),
        _bar(muted, 0.62, 6),
      ],
    );
  }

  Widget _movieExtraPreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < 2; index++)
          Container(
            height: 27,
            margin: EdgeInsets.only(bottom: index == 0 ? 8 : 0),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: style == DetailPageModuleStyle.minimal
                  ? Colors.transparent
                  : colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(7),
              border: style == DetailPageModuleStyle.minimal
                  ? null
                  : Border.all(color: colors.outlineVariant, width: 0.6),
            ),
            child: Row(
              children: [
                Icon(
                  index == 0
                      ? Icons.video_library_outlined
                      : Icons.photo_library_outlined,
                  size: 14,
                  color: foreground.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 8),
                Expanded(child: _bar(foreground, 0.36, 6)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 34,
                  child: _bar(muted, 1, 5),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _movieExtraChildPreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    if (moduleId == 'posters') {
      if (style == DetailPageModuleStyle.waterfall) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Container(
                    height: 22,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                children: [
                  Container(
                    height: 25,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      final columns = style == DetailPageModuleStyle.minimal ? 4 : 3;
      return Row(
        children: [
          for (var index = 0; index < columns; index++) ...[
            Expanded(
              child: Container(
                height: 66,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  Icons.image_outlined,
                  size: 18,
                  color: foreground.withValues(alpha: 0.25),
                ),
              ),
            ),
            if (index < columns - 1) const SizedBox(width: 7),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.grid) {
      return Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (var index = 0; index < 8; index++)
            Container(
              width: 48,
              height: 23,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(6),
              ),
              child: _bar(foreground.withValues(alpha: 0.55), 0.45, 5),
            ),
        ],
      );
    }

    if (style == DetailPageModuleStyle.card ||
        style == DetailPageModuleStyle.cardDouble) {
      final columns = style == DetailPageModuleStyle.cardDouble ? 2 : 1;
      return Row(
        children: [
          for (var index = 0; index < columns; index++) ...[
            Expanded(
              child: Container(
                height: 68,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        color: colors.surfaceContainerHighest,
                        child: Icon(
                          Icons.image_outlined,
                          size: 16,
                          color: foreground.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: _bar(foreground, 0.48, 5),
                    ),
                  ],
                ),
              ),
            ),
            if (index < columns - 1) const SizedBox(width: 7),
          ],
        ],
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < 2; index++)
          Padding(
            padding: EdgeInsets.only(bottom: index == 0 ? 9 : 0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: colors.surfaceContainerHigh,
                  child: Container(
                    width: 10,
                    height: 5,
                    decoration: BoxDecoration(
                      color: foreground.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(foreground, index == 0 ? 0.52 : 0.4, 6),
                      const SizedBox(height: 5),
                      _bar(muted, 0.28, 4),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _movieReviewPreview(
    ColorScheme colors,
    Color foreground,
    Color muted,
  ) {
    Widget lines({int count = 2}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bar(foreground.withValues(alpha: 0.55), 0.2, 4),
          const SizedBox(height: 6),
          for (var index = 0; index < count; index++) ...[
            _bar(muted, index == 0 ? 1 : 0.72, 5),
            if (index < count - 1) const SizedBox(height: 5),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.card) {
      return Row(
        children: [
          for (var index = 0; index < 2; index++) ...[
            Expanded(
              child: Container(
                height: 66,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: lines(),
              ),
            ),
            if (index == 0) const SizedBox(width: 9),
          ],
        ],
      );
    }

    if (style == DetailPageModuleStyle.minimal) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          lines(),
          const SizedBox(height: 8),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 8),
          _bar(muted, 0.82, 5),
        ],
      );
    }

    if (style == DetailPageModuleStyle.douban) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.format_quote_rounded, size: 18, color: muted),
          const SizedBox(width: 7),
          Expanded(child: lines(count: 3)),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: style == DetailPageModuleStyle.outline
            ? Colors.transparent
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: style == DetailPageModuleStyle.outline
            ? Border.all(color: colors.outlineVariant, width: 0.7)
            : null,
      ),
      child: lines(count: 3),
    );
  }

  Widget _review(ColorScheme colors, Color foreground, Color muted) {
    return Row(
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(Icons.star_rounded,
              size: 24, color: foreground.withValues(alpha: 0.55)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _bar(foreground, 0.42, 7),
              const SizedBox(height: 9),
              _bar(muted, 0.95, 6),
              const SizedBox(height: 7),
              _bar(muted, 0.64, 6),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actions(ColorScheme colors, Color foreground) {
    return Row(
      children: [
        for (final icon in const [
          Icons.play_circle_outline,
          Icons.collections_outlined,
          Icons.more_horiz,
        ]) ...[
          Expanded(
            child: Container(
              height: 54,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon,
                  size: 20, color: foreground.withValues(alpha: 0.52)),
            ),
          ),
          if (icon != Icons.more_horiz) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _labelValueRow(
    Color labelColor,
    Color valueColor,
    double labelWidth,
    double valueWidth,
  ) {
    return Row(
      children: [
        Expanded(flex: 2, child: _bar(labelColor, labelWidth * 3, 5)),
        const SizedBox(width: 12),
        Expanded(flex: 5, child: _bar(valueColor, valueWidth, 6)),
      ],
    );
  }

  Widget _cover(
    ColorScheme colors, {
    required double width,
    required double height,
    required double radius,
    bool dark = false,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withValues(alpha: 0.16)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        _mediaIcon(),
        size: 21,
        color: dark
            ? Colors.white.withValues(alpha: 0.48)
            : colors.onSurface.withValues(alpha: 0.25),
      ),
    );
  }

  IconData _mediaIcon() {
    return switch (mediaType) {
      DetailPageMediaType.book => Icons.menu_book_outlined,
      DetailPageMediaType.game => Icons.sports_esports_outlined,
      _ => Icons.movie_outlined,
    };
  }

  Widget _pill(ColorScheme colors, Color foreground, double width) {
    return Container(
      width: width,
      height: 22,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: foreground.withValues(alpha: 0.08),
        ),
      ),
    );
  }

  Widget _bar(Color color, double widthFactor, double height) {
    return FractionallySizedBox(
      widthFactor: widthFactor.clamp(0.08, 1.0),
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
  }
}
