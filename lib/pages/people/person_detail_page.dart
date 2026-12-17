import 'package:flutter/material.dart';
import 'package:lpinyin/lpinyin.dart';
import 'package:provider/provider.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../l10n/app_strings.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/work_selector_page.dart';
import '../movies/movie_detail_page.dart';
import '../book/book_detail_page.dart';
import '../game/game_detail_page.dart';
import 'person_form_page.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/app_back_button.dart';

/// 人物档案详情页
class PersonDetailPage extends StatefulWidget {
  final Person person;

  const PersonDetailPage({super.key, required this.person});

  @override
  State<PersonDetailPage> createState() => _PersonDetailPageState();
}

class _PersonDetailPageState extends State<PersonDetailPage> {
  List<MoviePerson> _moviePeople = [];
  List<BookPerson> _bookPeople = [];
  List<GamePerson> _gamePeople = [];
  // 云模式下内存只有首页分片，人物参与的作品主行单独全量拉取
  List<Movie> _cloudMovies = const [];
  List<Book> _cloudBooks = const [];
  List<Game> _cloudGames = const [];
  bool _loading = true;
  bool _summaryExpanded = false;
  String _worksSortMode = UserPrefs().personWorksSortMode;
  final Map<String, String> _titlePinyinCache = {};

  @override
  void initState() {
    super.initState();
    _loadRelations();
  }

  Future<void> _loadRelations() async {
    final provider = context.read<AppProvider>();
    final personId = widget.person.id;
    final movies = provider.getPersonMovies(personId);
    final books = provider.getPersonBooks(personId);
    final games = provider.getPersonGames(personId);
    final cloudMovies = UserPrefs().cloudMovieMode
        ? provider.cloudPersonMovies(personId)
        : Future.value(<Movie>[]);
    final cloudBooks = UserPrefs().cloudBookMode
        ? provider.cloudPersonBooks(personId)
        : Future.value(<Book>[]);
    final cloudGames = UserPrefs().cloudGameMode
        ? provider.cloudPersonGames(personId)
        : Future.value(<Game>[]);
    final results = await Future.wait(
        [movies, books, games, cloudMovies, cloudBooks, cloudGames]);
    if (!mounted) return;
    setState(() {
      _moviePeople = results[0] as List<MoviePerson>;
      _bookPeople = results[1] as List<BookPerson>;
      _gamePeople = results[2] as List<GamePerson>;
      _cloudMovies = results[3] as List<Movie>;
      _cloudBooks = results[4] as List<Book>;
      _cloudGames = results[5] as List<Game>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final person = context
            .watch<AppProvider>()
            .people
            .where((p) => p.id == widget.person.id)
            .firstOrNull ??
        widget.person;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(person.name),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 头部：头像 + 基本信息
                _buildHeader(person, colors),
                if (person.photoPaths.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _buildPosterStrip(person, colors),
                ],
                const SizedBox(height: 24),

                // 详细信息
                if (person.gender != null)
                  _buildInfoRow(
                      '性别'.tr, _genderLabel(person.gender!).tr, colors),
                if (person.occupation.isNotEmpty)
                  _buildInfoRow('职业'.tr,
                      person.occupation.map((o) => o.tr).join(' / '), colors),
                if (person.birthPlace != null)
                  _buildInfoRow('出生地'.tr, person.birthPlace!, colors),
                if (person.birthDate != null)
                  _buildInfoRow(
                      '出生日期'.tr, _formatDate(person.birthDate!), colors),
                if (person.alternateNames.isNotEmpty)
                  _buildInfoRow(
                      '其他名称'.tr, person.alternateNames.join('、'), colors),

                // 简介
                if (person.summary != null && person.summary!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Divider(height: 0.5, thickness: 0.5, color: colors.outline),
                  const SizedBox(height: 16),
                  Row(children: [
                    Container(
                        width: 4,
                        height: 16,
                        decoration: BoxDecoration(
                            color: colors.onSurface,
                            borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 8),
                    Text('简介'.tr,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                  ]),
                  const SizedBox(height: 12),
                  _buildSummary(person.summary!, colors),
                ],

                // 作品列表
                if (!_loading) ...[
                  const SizedBox(height: 16),
                  Divider(height: 0.5, thickness: 0.5, color: colors.outline),
                  const SizedBox(height: 16),
                  Row(children: [
                    Container(
                        width: 4,
                        height: 16,
                        decoration: BoxDecoration(
                            color: colors.onSurface,
                            borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 8),
                    Text('作品'.tr,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _showWorksSortSheet,
                      icon: const Icon(Icons.sort_rounded, size: 16),
                      label: Text(_worksSortLabel),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onSurfaceVariant,
                        textStyle: const TextStyle(fontSize: 12),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  _buildWorksSection(colors),
                ],
              ],
            ),
          ),
          Positioned(
              right: 16, bottom: 24, child: _buildFloatingButtons(person)),
        ],
      ),
    );
  }

  /// 右下角悬浮操作按钮（样式与影视详情页一致）
  Widget _buildFloatingButtons(Person person) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildFloatingButton(
          icon: Icons.edit_outlined,
          onPressed: () => _navigateToEdit(person),
          tooltip: '编辑',
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
        ),
        const SizedBox(height: 12),
        _buildFloatingButton(
          icon: Icons.add_link_outlined,
          onPressed: () => _editWorks(),
          tooltip: '关联作品',
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
        ),
        const SizedBox(height: 12),
        _buildFloatingButton(
          icon: Icons.delete_outline,
          onPressed: () => _showDeleteDialog(person),
          tooltip: '删除',
          backgroundColor: colors.error,
          foregroundColor: colors.onError,
        ),
      ],
    );
  }

  Widget _buildFloatingButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
    required Color backgroundColor,
    required Color foregroundColor,
  }) {
    return Tooltip(
      message: tooltip.tr,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: backgroundColor.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(icon, size: 18, color: foregroundColor),
        ),
      ),
    );
  }

  Widget _buildPosterStrip(Person person, ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('人物海报'.tr,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        const SizedBox(height: 10),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: person.photoPaths.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              return Container(
                width: 90,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: colors.outline.withValues(alpha: 0.3)),
                ),
                clipBehavior: Clip.antiAlias,
                child: FadeInLocalImage(
                    path: person.photoPaths[index], fit: BoxFit.cover),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(Person person, ColorScheme colors) {
    final hasPhoto = person.photoPath != null && person.photoPath!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 头像
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          clipBehavior: Clip.antiAlias,
          child: hasPhoto
              ? FadeInLocalImage(path: person.photoPath, fit: BoxFit.cover)
              : Center(
                  child: Text(
                    person.name.isNotEmpty ? person.name[0] : '?',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface.withValues(alpha: 0.3),
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(
                person.name,
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface),
              ),
              if (person.occupation.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: person.occupation
                      .map((occ) => Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(occ.tr,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurface
                                        .withValues(alpha: 0.6))),
                          ))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    fontSize: 15, color: colors.onSurface, height: 1.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(String summary, ColorScheme colors) {
    const int previewLimit = 100;
    final needsToggle = summary.length > previewLimit;
    final displayText = _summaryExpanded || !needsToggle
        ? summary
        : '${summary.substring(0, previewLimit)}…';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(displayText,
            style:
                TextStyle(fontSize: 15, color: colors.onSurface, height: 1.8)),
        if (needsToggle) ...[
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => setState(() => _summaryExpanded = !_summaryExpanded),
            child: Text(
              _summaryExpanded ? '收起'.tr : '展开'.tr,
              style: TextStyle(fontSize: 13, color: colors.primary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWorksSection(ColorScheme colors) {
    final provider = context.read<AppProvider>();

    // 按作品 ID 分组，合并多角色
    final movieGroups = <String, List<MoviePerson>>{};
    for (final mp in _moviePeople) {
      movieGroups.putIfAbsent(mp.movieId, () => []).add(mp);
    }
    final bookGroups = <String, List<BookPerson>>{};
    for (final bp in _bookPeople) {
      bookGroups.putIfAbsent(bp.bookId, () => []).add(bp);
    }
    final gameGroups = <String, List<GamePerson>>{};
    for (final gp in _gamePeople) {
      gameGroups.putIfAbsent(gp.gameId, () => []).add(gp);
    }

    final bookVisible = bookGroups.isNotEmpty;
    final gameVisible = gameGroups.isNotEmpty;
    final totalWorks = movieGroups.length +
        (bookVisible ? bookGroups.length : 0) +
        (gameVisible ? gameGroups.length : 0);

    if (totalWorks == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text('暂无关联作品'.tr,
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.3))),
        ),
      );
    }

    final movieSource =
        UserPrefs().cloudMovieMode ? _cloudMovies : provider.movies;
    final bookSource = UserPrefs().cloudBookMode ? _cloudBooks : provider.books;
    final gameSource = UserPrefs().cloudGameMode ? _cloudGames : provider.games;
    final movieById = {for (final movie in movieSource) movie.id: movie};
    final bookById = {for (final book in bookSource) book.id: book};
    final gameById = {for (final game in gameSource) game.id: game};
    final movieEntries = movieGroups.entries.toList();
    final bookEntries = bookGroups.entries.toList();
    final gameEntries = gameGroups.entries.toList();
    _sortEntries(
      movieEntries,
      releaseDateOf: (id) => movieById[id]?.releaseDate,
      createdAtOf: (id) => movieById[id]?.createdAt,
      titleOf: (id) => movieById[id]?.title,
    );
    _sortEntries(
      bookEntries,
      releaseDateOf: (id) => bookById[id]?.publishDate,
      createdAtOf: (id) => bookById[id]?.createdAt,
      titleOf: (id) => bookById[id]?.title,
    );
    _sortEntries(
      gameEntries,
      releaseDateOf: (id) => gameById[id]?.releaseDate,
      createdAtOf: (id) => gameById[id]?.createdAt,
      titleOf: (id) => gameById[id]?.title,
    );

    String joinRoles(List<String> roles) => roles.join(' / ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 影视作品
        if (movieGroups.isNotEmpty) ...[
          Text('影视 ({n})'.trf({'n': movieGroups.length}),
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 8),
          ...movieEntries.map((entry) {
            final movie = movieById[entry.key];
            if (movie == null) return const SizedBox.shrink();
            // 按 (roleType, characterName) 去重
            final seen = <String>{};
            final roles = <String>[];
            for (final mp in entry.value) {
              final key = '${mp.roleType}|${mp.characterName ?? ''}';
              if (!seen.add(key)) continue;
              final label = _roleTypeLabel(mp.roleType).tr;
              if (mp.characterName != null && mp.characterName!.isNotEmpty) {
                roles.add('{label} 饰 {name}'
                    .trf({'label': label, 'name': mp.characterName}));
              } else {
                roles.add(label);
              }
            }
            return _buildWorkItem(
              title: movie.title,
              subtitle: joinRoles(roles),
              posterPath: movie.posterPath,
              colors: colors,
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MovieDetailPage(movie: movie),
                  )),
            );
          }),
          const SizedBox(height: 16),
        ],
        // 书籍作品
        if (bookVisible) ...[
          Text('书籍 ({n})'.trf({'n': bookGroups.length}),
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 8),
          ...bookEntries.map((entry) {
            final book = bookById[entry.key];
            if (book == null) return const SizedBox.shrink();
            final seen = <String>{};
            final roles = <String>[];
            for (final bp in entry.value) {
              if (!seen.add(bp.roleType)) continue;
              roles.add(_roleTypeLabel(bp.roleType).tr);
            }
            return _buildWorkItem(
              title: book.title,
              subtitle: joinRoles(roles),
              posterPath: book.coverPath,
              colors: colors,
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BookDetailPage(book: book),
                  )),
            );
          }),
          const SizedBox(height: 16),
        ],
        // 游戏作品
        if (gameVisible) ...[
          Text('游戏 ({n})'.trf({'n': gameGroups.length}),
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 8),
          ...gameEntries.map((entry) {
            final game = gameById[entry.key];
            if (game == null) return const SizedBox.shrink();
            final seen = <String>{};
            final roles = <String>[];
            for (final gp in entry.value) {
              if (!seen.add(gp.roleType)) continue;
              roles.add(_roleTypeLabel(gp.roleType).tr);
            }
            return _buildWorkItem(
              title: game.title,
              subtitle: joinRoles(roles),
              posterPath: game.coverPath,
              colors: colors,
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GameDetailPage(game: game),
                  )),
            );
          }),
        ],
      ],
    );
  }

  String get _worksSortLabel => switch (_worksSortMode) {
        'releaseDate' => '上映/出版/发售时间'.tr,
        'createdAt' => '创建时间'.tr,
        'title' => '作品名称'.tr,
        _ => '默认排序'.tr,
      };

  void _sortEntries<R>(
    List<MapEntry<String, List<R>>> entries, {
    required DateTime? Function(String id) releaseDateOf,
    required DateTime? Function(String id) createdAtOf,
    required String? Function(String id) titleOf,
  }) {
    if (_worksSortMode == 'manual') return;
    entries.sort((a, b) {
      final aTitle = titleOf(a.key);
      final bTitle = titleOf(b.key);
      if (aTitle == null || bTitle == null) {
        if (aTitle == null && bTitle != null) return 1;
        if (aTitle != null && bTitle == null) return -1;
        return a.key.compareTo(b.key);
      }
      if (_worksSortMode == 'title') {
        return _compareWorkTitles(aTitle, bTitle);
      }

      final aDate = _worksSortMode == 'createdAt'
          ? createdAtOf(a.key)
          : releaseDateOf(a.key);
      final bDate = _worksSortMode == 'createdAt'
          ? createdAtOf(b.key)
          : releaseDateOf(b.key);
      if (aDate == null || bDate == null) {
        if (aDate == null && bDate != null) return 1;
        if (aDate != null && bDate == null) return -1;
      } else {
        final result = bDate.compareTo(aDate);
        if (result != 0) return result;
      }
      return _compareWorkTitles(aTitle, bTitle);
    });
  }

  int _compareWorkTitles(String a, String b) {
    String sortKey(String title) => _titlePinyinCache.putIfAbsent(
          title,
          () => PinyinHelper.getPinyinE(title, separator: '').toLowerCase(),
        );
    final result = sortKey(a).compareTo(sortKey(b));
    return result != 0 ? result : a.compareTo(b);
  }

  void _showWorksSortSheet() {
    final colors = Theme.of(context).colorScheme;
    const options = [
      ('manual', '默认排序', Icons.reorder_rounded),
      ('releaseDate', '上映/出版/发售时间', Icons.event_outlined),
      ('createdAt', '创建时间', Icons.schedule_outlined),
      ('title', '作品名称', Icons.sort_by_alpha_rounded),
    ];
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text('作品排序'.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 56,
                        color: colors.outlineVariant.withValues(alpha: 0.3),
                      ),
                    _buildWorksSortOption(
                      ctx,
                      value: options[i].$1,
                      label: options[i].$2,
                      icon: options[i].$3,
                      colors: colors,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorksSortOption(
    BuildContext ctx, {
    required String value,
    required String label,
    required IconData icon,
    required ColorScheme colors,
  }) {
    final selected = _worksSortMode == value;
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        if (selected) return;
        setState(() => _worksSortMode = value);
        UserPrefs().setPersonWorksSortMode(value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 17, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label.tr,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: colors.onSurface,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 19, color: colors.primary),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkItem({
    required String title,
    required String subtitle,
    String? posterPath,
    required ColorScheme colors,
    VoidCallback? onTap,
  }) {
    final hasPoster = posterPath != null && posterPath.isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 50,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              clipBehavior: Clip.antiAlias,
              child: hasPoster
                  ? FadeInLocalImage(path: posterPath, fit: BoxFit.cover)
                  : Center(
                      child: Icon(Icons.movie_outlined,
                          size: 16,
                          color: colors.onSurface.withValues(alpha: 0.2))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.4)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _genderLabel(String gender) {
    return switch (gender) {
      'male' => '男',
      'female' => '女',
      'other' => '其他',
      _ => gender,
    };
  }

  String _roleTypeLabel(String roleType) {
    return switch (roleType) {
      'director' => '导演',
      'writer' => '编剧',
      'actor' => '演员',
      'voiceActor' => '配音',
      'author' => '作者',
      'translator' => '译者',
      'developer' => '开发者',
      _ => roleType,
    };
  }

  String _formatDate(DateTime date) {
    return '{y}年{m}月{d}日'.trf({
      'y': date.year,
      'm': date.month.toString().padLeft(2, '0'),
      'd': date.day.toString().padLeft(2, '0'),
    });
  }

  void _navigateToEdit(Person person) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PersonFormPage(person: person),
      ),
    ).then((_) {
      if (mounted) {
        context.read<AppProvider>().loadPeople();
        _loadRelations();
      }
    });
  }

  Future<void> _editWorks() async {
    final result = await WorkSelectorPage.show(
      context: context,
      personId: widget.person.id,
      initialMovies: _moviePeople,
      initialBooks: _bookPeople,
      initialGames: _gamePeople,
    );
    if (result == null || !mounted) return;

    final provider = context.read<AppProvider>();
    await Future.wait([
      provider.savePersonMovieRelations(widget.person.id, result.movies),
      provider.savePersonBookRelations(widget.person.id, result.books),
      provider.savePersonGameRelations(widget.person.id, result.games),
    ]);
    if (!mounted) return;
    await _loadRelations();
    if (mounted) ToastUtil.show(context, '作品关联已更新'.tr);
  }

  void _showDeleteDialog(Person person) {
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('确定要删除"{name}"吗？删除后可在回收站恢复。'.trf({'name': person.name}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () async {
              final provider = this.context.read<AppProvider>();
              await provider.removePerson(person.id);
              if (!mounted || !context.mounted) return;
              ToastUtil.show(this.context, '已删除'.tr);
              Navigator.pop(context); // close dialog
              Navigator.pop(this.context); // close detail page
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('删除'.tr),
          ),
        ],
      ),
    );
  }
}
