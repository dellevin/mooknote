import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../pages/playlist/playlist_detail_page.dart';
import '../providers/app_provider.dart';
import '../utils/slide_up_page_route.dart';

/// 内置详情样式的片单收录入口，不加载片单内的作品数据。
class WorkPlaylistSection extends StatefulWidget {
  final String workId;
  final String workType;
  final bool isOverlay;
  final EdgeInsetsGeometry padding;

  const WorkPlaylistSection({
    super.key,
    required this.workId,
    required this.workType,
    this.isOverlay = false,
    this.padding = const EdgeInsets.fromLTRB(24, 8, 24, 20),
  });

  @override
  State<WorkPlaylistSection> createState() => _WorkPlaylistSectionState();
}

class _WorkPlaylistSectionState extends State<WorkPlaylistSection> {
  late Future<List<Playlist>> _playlists;

  Future<List<Playlist>> _load() => context
      .read<AppProvider>()
      .getPlaylistsContainingItem(widget.workId, widget.workType);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.watch<AppProvider>();
    _playlists = _load();
  }

  @override
  void didUpdateWidget(covariant WorkPlaylistSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workId != widget.workId ||
        oldWidget.workType != widget.workType) {
      _playlists = _load();
    }
  }

  Future<void> _openPlaylist(Playlist playlist) async {
    await Navigator.of(context).push(SlideUpPageRoute(
      page: PlaylistDetailPage(playlist: playlist, initialLayoutStyle: 0),
      withFade: !context.read<AppProvider>().frostedActive,
    ));
    if (mounted) setState(() => _playlists = _load());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final foreground = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.88)
        : colors.onSurface.withValues(alpha: 0.78);
    final gold = widget.isOverlay || dark
        ? const Color(0xFFD4BB83)
        : const Color(0xFFB99A5C);
    final background = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.08)
        : dark
            ? colors.onSurface.withValues(alpha: 0.06)
            : const Color(0xFFF4F3F0);
    return FutureBuilder<List<Playlist>>(
      future: _playlists,
      builder: (context, snapshot) {
        final playlists =
            snapshot.hasError ? <Playlist>[] : snapshot.data ?? [];
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: playlists.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: widget.padding,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < playlists.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Tooltip(
                            message: '收录于'.tr,
                            child: Material(
                              color: background,
                              shape: const StadiumBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: ValueKey(
                                    'included-playlist-${playlists[i].id}'),
                                onTap: () => _openPlaylist(playlists[i]),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(context).width * 0.72,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SvgPicture.asset(
                                          'assets/svg/collection.svg',
                                          width: 14,
                                          height: 14,
                                          colorFilter: ColorFilter.mode(
                                              gold, BlendMode.srcIn),
                                        ),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: Text(
                                            playlists[i].name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w400,
                                                color: foreground),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
