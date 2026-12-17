import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../pages/book/book_excerpts_page.dart';
import '../pages/game/game_screenshots_page.dart';
import '../pages/progress/progress_pages.dart';
import '../providers/app_provider.dart';
import 'fade_in_local_image.dart';

/// Tab 模式下书籍与游戏的进度、摘抄和截图预览。
class MediaExtraTabContent extends StatefulWidget {
  final Object media;
  final String mediaType;
  final String childId;
  final String style;

  const MediaExtraTabContent({
    super.key,
    required this.media,
    required this.mediaType,
    required this.childId,
    required this.style,
  });

  @override
  State<MediaExtraTabContent> createState() => _MediaExtraTabContentState();
}

class _MediaExtraTabContentState extends State<MediaExtraTabContent> {
  List<Object> _items = const [];
  bool _loaded = false;

  String get _id => switch (widget.media) {
        Book book => book.id,
        Game game => game.id,
        _ => '',
      };

  String get _title => switch (widget.media) {
        Book book => book.title,
        Game game => game.title,
        _ => '',
      };

  String? get _coverPath => switch (widget.media) {
        Book book => book.coverPath,
        Game game => game.coverPath,
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MediaExtraTabContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId ||
        oldWidget.media != widget.media) {
      _load();
    }
  }

  Future<void> _load() async {
    final provider = context.read<AppProvider>();
    final items = switch ((widget.mediaType, widget.childId)) {
      (DetailPageMediaType.book, 'progress') =>
        await provider.getBookChapters(_id),
      (DetailPageMediaType.book, 'excerpts') =>
        await provider.getBookExcerpts(_id),
      (DetailPageMediaType.game, 'progress') =>
        await provider.getGameLevels(_id),
      (DetailPageMediaType.game, 'screenshots') =>
        await provider.getGameScreenshots(_id),
      _ => <Object>[],
    };
    if (!mounted) return;
    setState(() {
      _items = items.cast<Object>();
      _loaded = true;
    });
  }

  Future<void> _openAll() async {
    if (widget.childId == 'progress') {
      if (widget.mediaType == DetailPageMediaType.book) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProgressListPage<BookChapter>(
              parentId: _id,
              parentTitle: _title,
              coverPath: _coverPath,
              config: ProgressConfig.book,
            ),
          ),
        );
      } else {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProgressListPage<GameLevel>(
              parentId: _id,
              parentTitle: _title,
              coverPath: _coverPath,
              config: ProgressConfig.game,
            ),
          ),
        );
      }
    } else if (widget.media case final Book book) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BookExcerptsPage(book: book)),
      );
    } else if (widget.media case final Game game) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => GameScreenshotsPage(game: game)),
      );
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final unit = widget.childId == 'screenshots' ? '张' : '条';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('共 {n} $unit'.trf({'n': _items.length}),
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.45))),
          const Spacer(),
          TextButton(onPressed: _openAll, child: Text('查看全部'.tr)),
        ]),
        const SizedBox(height: 6),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text('暂无记录'.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.45))),
            ),
          )
        else if (widget.childId == 'screenshots')
          _screenshots(colors)
        else if (widget.childId == 'excerpts')
          _excerpts(colors)
        else
          _progress(colors),
      ]),
    );
  }

  Widget _progress(ColorScheme colors) {
    if (widget.style == DetailPageModuleStyle.grid) {
      return GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.75,
        children: [
          for (var index = 0; index < _items.length; index++)
            _progressTile(colors, index, compact: true),
        ],
      );
    }
    if (widget.style == DetailPageModuleStyle.card ||
        widget.style == DetailPageModuleStyle.cardDouble) {
      final columns = widget.style == DetailPageModuleStyle.cardDouble ? 2 : 1;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 116,
        ),
        itemBuilder: (_, index) => _progressTile(colors, index),
      );
    }
    return Column(
      children: [
        for (var index = 0; index < _items.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _progressTile(colors, index),
          ),
      ],
    );
  }

  Widget _progressTile(ColorScheme colors, int index, {bool compact = false}) {
    final item = _items[index];
    final number = switch (item) {
      BookChapter chapter => chapter.chapterNo,
      GameLevel level => level.levelNo,
      _ => index + 1,
    };
    final numberLabel = widget.mediaType == DetailPageMediaType.book
        ? '第{n}章'.trf({'n': number})
        : '第{n}关'.trf({'n': number});
    final name = switch (item) {
      BookChapter chapter => chapter.title,
      GameLevel level => level.title,
      _ => '',
    };
    final title = name.isEmpty
        ? numberLabel
        : widget.style == DetailPageModuleStyle.cardDouble
            ? '$numberLabel $name'
            : name;
    final done = switch (item) {
      BookChapter chapter => chapter.read,
      GameLevel level => level.cleared,
      _ => false,
    };
    return InkWell(
      onTap: _openAll,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: compact ? Alignment.center : null,
        padding: compact ? const EdgeInsets.all(6) : const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: done
              ? colors.primary.withValues(alpha: 0.09)
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: done
                  ? colors.primary.withValues(alpha: 0.22)
                  : colors.outlineVariant),
        ),
        child: compact
            ? Text('$number',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))
            : Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text('$number'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child:
                      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
                if (done)
                  Icon(Icons.check_circle_outline,
                      size: 18, color: colors.primary.withValues(alpha: 0.7)),
              ]),
      ),
    );
  }

  Widget _excerpts(ColorScheme colors) {
    final excerpts = _items.cast<BookExcerpt>();
    if (widget.style == DetailPageModuleStyle.minimal) {
      return Column(
        children: [
          for (final excerpt in excerpts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: _openAll,
              title: Text(excerpt.content,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: excerpt.chapter.isEmpty ? null : Text(excerpt.chapter),
            ),
        ],
      );
    }
    return Column(
      children: [
        for (final excerpt in excerpts)
          InkWell(
            onTap: _openAll,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: widget.style == DetailPageModuleStyle.card
                    ? colors.surfaceContainerLow
                    : colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.format_quote_rounded,
                    color: colors.onSurface.withValues(alpha: 0.22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(excerpt.content,
                      maxLines: 4, overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _screenshots(ColorScheme colors) {
    final screenshots = _items.cast<GameScreenshot>();
    if (widget.style == DetailPageModuleStyle.card) {
      return SizedBox(
        height: 150,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: screenshots.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, index) => _screenshot(screenshots[index], 210, 140),
        ),
      );
    }
    if (widget.style == DetailPageModuleStyle.waterfall) {
      final left = <Widget>[];
      final right = <Widget>[];
      for (var index = 0; index < screenshots.length; index++) {
        final image = AspectRatio(
          aspectRatio: index.isEven ? 1.35 : 0.9,
          child:
              _screenshot(screenshots[index], double.infinity, double.infinity),
        );
        (index.isEven ? left : right).add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: image,
        ));
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: left)),
        const SizedBox(width: 10),
        Expanded(child: Column(children: right)),
      ]);
    }
    final columns = widget.style == DetailPageModuleStyle.minimal ? 3 : 2;
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: columns,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.35,
      children: [
        for (final screenshot in screenshots)
          _screenshot(screenshot, double.infinity, double.infinity),
      ],
    );
  }

  Widget _screenshot(GameScreenshot screenshot, double width, double height) {
    return InkWell(
      key: ValueKey('game-screenshot-${screenshot.id}'),
      onTap: _openAll,
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: width,
          height: height,
          child: FadeInLocalImage(
            path: screenshot.screenshotPath,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
