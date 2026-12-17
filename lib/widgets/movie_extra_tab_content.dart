import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../pages/movies/movie_posters_page.dart';
import '../pages/progress/progress_pages.dart';
import '../providers/app_provider.dart';
import 'fade_in_local_image.dart';

/// Tab 模式下直接展示分集记录或海报墙内容。
class MovieExtraTabContent extends StatefulWidget {
  final Movie movie;
  final String childId;
  final String style;

  const MovieExtraTabContent({
    super.key,
    required this.movie,
    required this.childId,
    required this.style,
  });

  @override
  State<MovieExtraTabContent> createState() => _MovieExtraTabContentState();
}

class _MovieExtraTabContentState extends State<MovieExtraTabContent> {
  List<MovieEpisode> _episodes = [];
  List<MoviePoster> _posters = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MovieExtraTabContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId) _load();
  }

  Future<void> _load() async {
    final provider = context.read<AppProvider>();
    if (widget.childId == 'progress') {
      final items = await provider.getMovieEpisodes(widget.movie.id);
      if (!mounted) return;
      setState(() {
        _episodes = items;
        _loaded = true;
      });
    } else {
      final items = await provider.getMoviePosters(widget.movie.id);
      if (!mounted) return;
      setState(() {
        _posters = items;
        _loaded = true;
      });
    }
  }

  Future<void> _openAll() async {
    if (widget.childId == 'progress') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProgressListPage<MovieEpisode>(
            parentId: widget.movie.id,
            parentTitle: widget.movie.title,
            coverPath: widget.movie.posterPath,
            config: ProgressConfig.movie,
          ),
        ),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MoviePostersPage(movie: widget.movie),
        ),
      );
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final isProgress = widget.childId == 'progress';
    final count = isProgress ? _episodes.length : _posters.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isProgress
                    ? '共 {n} 条'.trf({'n': count})
                    : '共 {n} 张'.trf({'n': count}),
                style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.45),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _openAll,
                child: Text('查看全部'.tr),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (count == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  (isProgress ? '暂无记录' : '暂无海报').tr,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ),
            )
          else if (isProgress)
            _buildEpisodes(colors)
          else
            _buildPosters(colors),
        ],
      ),
    );
  }

  Widget _buildEpisodes(ColorScheme colors) {
    if (widget.style == DetailPageModuleStyle.grid) {
      return GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.75,
        children: [
          for (final episode in _episodes)
            InkWell(
              key: ValueKey('movie-episode-${episode.id}'),
              onTap: _openAll,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: episode.watched
                      ? colors.primary.withValues(alpha: 0.10)
                      : colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: episode.watched
                        ? colors.primary.withValues(alpha: 0.24)
                        : colors.outlineVariant.withValues(alpha: 0.55),
                    width: 0.7,
                  ),
                ),
                child: Text(
                  '第{n}集'.trf({'n': episode.episodeNo}),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    if (widget.style == DetailPageModuleStyle.card ||
        widget.style == DetailPageModuleStyle.cardDouble) {
      final columns = widget.style == DetailPageModuleStyle.cardDouble ? 2 : 1;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _episodes.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 154,
        ),
        itemBuilder: (context, index) {
          final episode = _episodes[index];
          final image = episode.images.firstOrNull;
          return InkWell(
            key: ValueKey('movie-episode-${episode.id}'),
            onTap: _openAll,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 88,
                    width: double.infinity,
                    child: image != null && image.isNotEmpty
                        ? FadeInLocalImage(path: image, fit: BoxFit.cover)
                        : Container(
                            color: colors.surfaceContainerHigh,
                            child: Icon(
                              Icons.play_circle_outline,
                              color: colors.onSurface.withValues(alpha: 0.3),
                            ),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _episodeTitle(episode),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          episode.watched ? '已观看'.tr : '未观看'.tr,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurface.withValues(alpha: 0.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        for (final episode in _episodes)
          Container(
            key: ValueKey('movie-episode-${episode.id}'),
            margin: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: _openAll,
              borderRadius: BorderRadius.circular(11),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: episode.watched
                            ? colors.primary.withValues(alpha: 0.10)
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: episode.watched
                              ? colors.primary.withValues(alpha: 0.24)
                              : colors.outlineVariant.withValues(alpha: 0.55),
                          width: 0.7,
                        ),
                      ),
                      child: Text(
                        '${episode.episodeNo}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _episodeTitle(episode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            episode.watched ? '已观看'.tr : '未观看'.tr,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (episode.rating != null) ...[
                      const Icon(Icons.star_rounded,
                          size: 16, color: Color(0xFFFFB800)),
                      const SizedBox(width: 3),
                      Text(
                        episode.rating!.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ] else if (episode.watched)
                      Icon(
                        Icons.check_circle,
                        size: 18,
                        color: colors.primary.withValues(alpha: 0.75),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _episodeTitle(MovieEpisode episode) {
    final numberLabel = '第{n}集'.trf({'n': episode.episodeNo});
    if (episode.title.isEmpty) return numberLabel;
    return widget.style == DetailPageModuleStyle.cardDouble
        ? '$numberLabel ${episode.title}'
        : episode.title;
  }

  Widget _buildWaterfallPosters() {
    final left = <Widget>[];
    final right = <Widget>[];
    const ratios = [0.62, 0.78, 0.70, 0.84];

    for (var index = 0; index < _posters.length; index++) {
      final poster = _posters[index];
      final card = Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          key: ValueKey('movie-poster-${poster.id}'),
          onTap: _openAll,
          borderRadius: BorderRadius.circular(10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(
              aspectRatio: ratios[index % ratios.length],
              child: FadeInLocalImage(
                path: poster.posterPath,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      );
      if (index.isEven) {
        left.add(card);
      } else {
        right.add(card);
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: left)),
        const SizedBox(width: 10),
        Expanded(child: Column(children: right)),
      ],
    );
  }

  Widget _buildPosters(ColorScheme colors) {
    if (widget.style == DetailPageModuleStyle.waterfall) {
      return _buildWaterfallPosters();
    }
    if (widget.style == DetailPageModuleStyle.card) {
      return SizedBox(
        height: 218,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _posters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final poster = _posters[index];
            return InkWell(
              key: ValueKey('movie-poster-${poster.id}'),
              onTap: _openAll,
              borderRadius: BorderRadius.circular(10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 138,
                  height: 208,
                  child: FadeInLocalImage(
                    path: poster.posterPath,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    final columns = widget.style == DetailPageModuleStyle.minimal ? 4 : 3;
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: columns,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.68,
      children: [
        for (final poster in _posters)
          InkWell(
            key: ValueKey('movie-poster-${poster.id}'),
            onTap: _openAll,
            borderRadius: BorderRadius.circular(10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: FadeInLocalImage(
                path: poster.posterPath,
                fit: BoxFit.cover,
              ),
            ),
          ),
      ],
    );
  }
}
