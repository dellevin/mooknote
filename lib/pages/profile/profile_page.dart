import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';
import '../../main.dart' show routeObserver;
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/user_prefs.dart';
import '../../utils/responsive.dart';
import '../../utils/toast_util.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/avatar_helper.dart';
import '../../utils/excel_exporter.dart';
import '../../utils/file_export_helper.dart';
import '../../services/server_export_service.dart';
import '../../services/cloud/cloud_auth_service.dart';
import '../settings/recycle_bin_page.dart';
import '../sync/backup_page.dart';
import '../../widgets/fade_in_local_image.dart';
import '../explore/statistics_page.dart';
import '../settings/tag_management_page.dart';
import '../explore/stroll_page.dart';
import '../sync/cloud_sync_page.dart';
import 'settings_page.dart';
import 'feedback_page.dart';
import '../quick_add/quick_add_page.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/icp_beian_text.dart';

/// 个人中心页面
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> with RouteAware {
  final ImagePicker _picker = ImagePicker();
  final UserPrefs _userPrefs = UserPrefs();

  String _nickname = 'Mook';
  String _motto = '好运不会眷顾一无所有之人。';
  String? _avatarPath;
  String? _heroBgPath;

  // 云端登录态资料（与本地资料互斥展示）
  bool _cloudLoggedIn = false;
  String? _cloudAvatarUrl;

  // 我的模块切换索引 (0=影视, 1=阅读, 2=游戏, 3=笔记)
  int _myModuleIndex = 0;

  // Hero 背景封面路径缓存，避免每次 build 都 shuffle 换图
  List<String> _heroCoverPaths = const [];

  @override
  void initState() {
    super.initState();
    _myModuleIndex = _userPrefs.profileModuleIndex;
    _loadUserData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() {
    // 从其他页面返回时刷新用户数据（头像、昵称等）+ 换一次背景图
    _loadUserData();
    _invalidateHeroCache();
  }

  void _invalidateHeroCache() {
    setState(() => _heroCoverPaths = const []);
  }

  Future<void> _loadUserData() async {
    try {
      setState(() {
        _cloudLoggedIn = CloudAuthService.instance.isLoggedIn;
        if (_cloudLoggedIn) {
          // 云端登录态：展示云端账号资料，不回退本地；昵称优先昵称，空则用户名
          _nickname = _userPrefs.cloudNickname.isNotEmpty
              ? _userPrefs.cloudNickname
              : (_userPrefs.cloudUsername.isNotEmpty
                  ? _userPrefs.cloudUsername
                  : _userPrefs.nickname);
          _motto = _userPrefs.cloudMotto;
          _cloudAvatarUrl =
              _userPrefs.cloudAvatar.isEmpty ? null : _userPrefs.cloudAvatar;
        } else {
          _nickname = _userPrefs.nickname;
          _motto = _userPrefs.motto;
          _avatarPath = _userPrefs.avatarPath;
          _cloudAvatarUrl = null;
        }
        _heroBgPath = _userPrefs.heroBackgroundPath;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Column(
          children: [
            AppBar(
              titleSpacing: 8,
              leadingWidth: 44,
              leading: Breakpoint.isDesktop(context)
                  ? const SizedBox.shrink()
                  : Builder(
                      builder: (context) => IconButton(
                        icon: Icon(Icons.menu, color: colors.onSurface),
                        onPressed: () => Scaffold.of(context).openDrawer(),
                      ),
                    ),
              title: Text('我的'.tr),
            ),
            Expanded(
              child: Consumer<AppProvider>(
                builder: (context, provider, child) {
                  final movies =
                      provider.movies.where((m) => !m.isDeleted).toList();
                  final books =
                      provider.books.where((b) => !b.isDeleted).toList();
                  final notes =
                      provider.notes.where((n) => !n.isDeleted).toList();
                  final games =
                      provider.games.where((g) => !g.isDeleted).toList();
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHero(movies, books, notes, games),
                        const SizedBox(height: 20),
                        _buildMyModule(movies, books, notes, games),
                        const SizedBox(height: 20),
                        _buildTagsSection(movies, books, notes),
                        const SizedBox(height: 20),
                        _buildToolsGrid(context),
                        const SizedBox(height: 20),
                        const IcpBeianText(),
                        const SizedBox(height: 120),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─── Hero 区域 ──────────────────────────────────────────────────────

  Widget _buildHero(List<Movie> movies, List<Book> books, List<Note> notes,
      List<Game> games) {
    final colors = Theme.of(context).colorScheme;
    // 仅在缓存为空时重新生成（进入页面 / 从其他页面返回），避免每次 build 都 shuffle 换图
    if (_heroCoverPaths.isEmpty) {
      _heroCoverPaths = [
        ...movies
            .where((m) => m.posterPath != null && m.posterPath!.isNotEmpty)
            .map((m) => m.posterPath!),
        ...books
            .where((b) => b.coverPath != null && b.coverPath!.isNotEmpty)
            .map((b) => b.coverPath!),
      ]..shuffle();
    }
    final coverPaths = _heroCoverPaths;

    final customBg = _heroBgPath != null &&
        _heroBgPath!.isNotEmpty &&
        File(_heroBgPath!).existsSync();
    final hasData = customBg || coverPaths.length >= 4;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          if (customBg)
            Positioned.fill(
              child: FadeInLocalImage(
                  path: _heroBgPath!,
                  fit: BoxFit.cover,
                  errorWidget: Container(
                      decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.primary,
                        colors.primary.withValues(alpha: 0.6)
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ))),
            )
          else if (coverPaths.length >= 4)
            Positioned.fill(child: _buildPosterMosaic(coverPaths))
          else
            Positioned.fill(
                child: Container(
                    decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colors.primary, colors.primary.withValues(alpha: 0.6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ))),
          Positioned.fill(
              child: Container(
                  color: hasData
                      ? Colors.black.withValues(alpha: 0.35)
                      : colors.surface.withValues(alpha: 0.82))),
          Padding(
            padding: EdgeInsets.fromLTRB(
                20, MediaQuery.of(context).padding.top + 20, 20, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => AvatarHelper.showActionSheet(context,
                          onChanged: _onAvatarChanged),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: hasData
                                  ? Colors.white.withValues(alpha: 0.6)
                                  : colors.outlineVariant,
                              width: 1.5),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _cloudAvatarUrl != null
                            ? Image.network(_cloudAvatarUrl!,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                errorBuilder: (_, __, ___) => Container(
                                    color: hasData
                                        ? Colors.white.withValues(alpha: 0.1)
                                        : colors.surfaceContainerHighest,
                                    child: Icon(Icons.person_outline,
                                        size: 28,
                                        color: hasData
                                            ? Colors.white
                                                .withValues(alpha: 0.5)
                                            : colors.onSurface
                                                .withValues(alpha: 0.3))))
                            : (_avatarPath != null && _avatarPath!.isNotEmpty
                                ? FadeInLocalImage(
                                    path: _avatarPath,
                                    fit: BoxFit.cover,
                                    errorWidget: Icon(Icons.person_outline,
                                        size: 28,
                                        color: hasData
                                            ? Colors.white
                                                .withValues(alpha: 0.5)
                                            : colors.onSurface
                                                .withValues(alpha: 0.3)))
                                : Container(color: hasData ? Colors.white.withValues(alpha: 0.1) : colors.surfaceContainerHighest, child: Icon(Icons.person_outline, size: 28, color: hasData ? Colors.white.withValues(alpha: 0.5) : colors.onSurface.withValues(alpha: 0.3)))),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_nickname,
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: hasData
                                      ? Colors.white
                                      : colors.onSurface)),
                          // 云端座右铭为用户输入的普通文本，不走 i18n；未设置时隐藏整行
                          if (!_cloudLoggedIn || _motto.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(_cloudLoggedIn ? _motto : _motto.tr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: hasData
                                        ? Colors.white.withValues(alpha: 0.85)
                                        : colors.onSurface
                                            .withValues(alpha: 0.6))),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Builder(builder: (context) {
                  final p = context.read<AppProvider>();
                  return Row(
                    children: [
                      if (_userPrefs.showMovieTab)
                        _buildHeroStat(
                            _formatCount(p.cloudMovieTotal ?? movies.length),
                            '观影'.tr,
                            hasData),
                      if (_userPrefs.showBookTab)
                        _buildHeroStat(
                            _formatCount(p.cloudBookTotal ?? books.length),
                            '阅读'.tr,
                            hasData),
                      if (_userPrefs.showGameTab)
                        _buildHeroStat(
                            _formatCount(p.cloudGameTotal ?? games.length),
                            '游戏'.tr,
                            hasData),
                      if (_userPrefs.showNoteTab)
                        _buildHeroStat(
                            _formatCount(notes.length), '笔记'.tr, hasData),
                    ],
                  );
                }),
              ],
            ),
          ),
          // 右上角：编辑 Hero 背景（置于最上层，避免被压暗层挡住点击）
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.25),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _pickHeroBackground,
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Icon(Icons.image_outlined,
                      size: 17, color: Colors.white.withValues(alpha: 0.85)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPosterMosaic(List<String> paths) {
    const cellCount = 30;
    final posters = paths.take(cellCount).toList();
    while (posters.length < cellCount) {
      posters.add(posters[posters.length % paths.length]);
    }
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 1.5,
        crossAxisSpacing: 1.5,
      ),
      itemCount: cellCount,
      itemBuilder: (_, i) =>
          FadeInLocalImage(path: posters[i], fit: BoxFit.cover),
    );
  }

  Widget _buildHeroStat(String value, String label, bool hasData) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: hasData
                      ? Colors.white
                      : Theme.of(context).colorScheme.onSurface)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: hasData
                      ? Colors.white.withValues(alpha: 0.85)
                      : Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6))),
        ],
      ),
    );
  }

  // 我的模块数据
  static const _moduleDefs = <(String, IconData)>[
    ('影视', Icons.movie_outlined),
    ('阅读', Icons.menu_book_outlined),
    ('游戏', Icons.sports_esports_outlined),
    ('笔记', Icons.sticky_note_2_outlined),
  ];

  List<(String, IconData)> get _visibleModules {
    final result = <(String, IconData)>[];
    if (_userPrefs.showMovieTab) result.add(_moduleDefs[0]);
    if (_userPrefs.showBookTab) result.add(_moduleDefs[1]);
    if (_userPrefs.showGameTab) result.add(_moduleDefs[2]);
    if (_userPrefs.showNoteTab) result.add(_moduleDefs[3]);
    return result;
  }

  // 我的模块分发
  Widget _buildMyModule(List<Movie> movies, List<Book> books, List<Note> notes,
      List<Game> games) {
    final modules = _visibleModules;
    if (modules.isEmpty) return const SizedBox.shrink();
    // _myModuleIndex 是 _moduleDefs 下标（跨界面持久化），映射到当前可见下标；
    // 所选模块的标签被隐藏时回退到第一个可见模块
    var index = modules
        .indexOf(_moduleDefs[_myModuleIndex.clamp(0, _moduleDefs.length - 1)]);
    if (index < 0) index = 0;
    final (title, _) = modules[index];

    Widget content;
    switch (title) {
      case '阅读':
        content = _buildBookModule(books);
        break;
      case '笔记':
        content = _buildNoteModule(notes);
        break;
      case '游戏':
        content = _buildGameModule(games);
        break;
      default:
        content = _buildMovieModule(movies);
    }

    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(title.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
              const Spacer(),
              // 图标切换器
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < modules.length; i++) ...[
                    if (i != 0) const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () {
                        setState(() =>
                            _myModuleIndex = _moduleDefs.indexOf(modules[i]));
                        _userPrefs.setProfileModuleIndex(_myModuleIndex);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color:
                              i == index ? colors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(modules[i].$2,
                            size: 16,
                            color: i == index
                                ? colors.onPrimary
                                : colors.onSurface.withValues(alpha: 0.4)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        content,
      ],
    );
  }

  // ─── 游戏模块 ──────────────────────────────────────────────────────

  Widget _buildGameModule(List<Game> games) {
    final colors = Theme.of(context).colorScheme;
    final completed = games.where((g) => g.status == 'completed').length;
    final playing = games.where((g) => g.status == 'playing').length;
    final wantTo = games.where((g) => g.status == 'want_to_play').length;
    final recent = games.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: context.read<AppProvider>().isCloudGameMode
              ? _buildCloudStatusTags(
                  'games',
                  const ['completed', 'playing', 'want_to_play'],
                  'game',
                  colors)
              : Row(children: [
                  _buildStatusTag(StatusLabels.label('game', 'completed'),
                      completed, true, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('game', 'playing'),
                      playing, false, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('game', 'want_to_play'),
                      wantTo, false, colors),
                ]),
        ),
        const SizedBox(height: 10),
        if (recent.isNotEmpty)
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: recent.take(15).length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _buildCoverCard(
                title: recent[i].title,
                imagePath: recent[i].coverPath,
                onTap: () => Navigator.pushNamed(context, '/game-detail',
                    arguments: recent[i]),
              ),
            ),
          )
        else
          _buildEmptyHint('暂无游戏记录'.tr),
      ],
    );
  }

  // ─── 影视模块 ──────────────────────────────────────────────────────

  Widget _buildMovieModule(List<Movie> movies) {
    final colors = Theme.of(context).colorScheme;
    final watched = movies.where((m) => m.status == 'watched').length;
    final watching = movies.where((m) => m.status == 'watching').length;
    final wantTo = movies.where((m) => m.status == 'want_to_watch').length;
    final recent = movies.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: context.read<AppProvider>().isCloudMovieMode
              ? _buildCloudStatusTags(
                  'movies',
                  const ['watched', 'watching', 'want_to_watch'],
                  'movie',
                  colors)
              : Row(children: [
                  _buildStatusTag(StatusLabels.label('movie', 'watched'),
                      watched, true, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('movie', 'watching'),
                      watching, false, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('movie', 'want_to_watch'),
                      wantTo, false, colors),
                ]),
        ),
        const SizedBox(height: 10),
        if (recent.isNotEmpty)
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: recent.take(15).length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _buildCoverCard(
                title: recent[i].title,
                imagePath: recent[i].posterPath,
                onTap: () => Navigator.pushNamed(context, '/movie-detail',
                    arguments: recent[i]),
              ),
            ),
          )
        else
          _buildEmptyHint('暂无影视记录'.tr),
      ],
    );
  }

  // ─── 阅读模块 ──────────────────────────────────────────────────────

  Widget _buildBookModule(List<Book> books) {
    final colors = Theme.of(context).colorScheme;
    final read = books.where((b) => b.status == 'read').length;
    final reading = books.where((b) => b.status == 'reading').length;
    final wantTo = books.where((b) => b.status == 'want_to_read').length;
    final recent = books.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: context.read<AppProvider>().isCloudBookMode
              ? _buildCloudStatusTags('books',
                  const ['read', 'reading', 'want_to_read'], 'book', colors)
              : Row(children: [
                  _buildStatusTag(
                      StatusLabels.label('book', 'read'), read, true, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('book', 'reading'),
                      reading, false, colors),
                  const SizedBox(width: 10),
                  _buildStatusTag(StatusLabels.label('book', 'want_to_read'),
                      wantTo, false, colors),
                ]),
        ),
        const SizedBox(height: 10),
        if (recent.isNotEmpty)
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: recent.take(15).length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _buildCoverCard(
                title: recent[i].title,
                imagePath: recent[i].coverPath,
                onTap: () => Navigator.pushNamed(context, '/book-detail',
                    arguments: recent[i]),
              ),
            ),
          )
        else
          _buildEmptyHint('暂无阅读记录'.tr),
      ],
    );
  }

  // ─── 笔记模块 ──────────────────────────────────────────────────────

  Widget _buildNoteModule(List<Note> notes) {
    final recent = notes.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (recent.isEmpty) return _buildEmptyHint('暂无笔记记录'.tr);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: recent.take(10).length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _buildNoteCard(
              title: recent[i].title,
              content: recent[i].content,
              onTap: () => Navigator.pushNamed(context, '/note-detail',
                  arguments: recent[i]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNoteCard({
    required String title,
    required String content,
    VoidCallback? onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 115,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty) ...[
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
              const SizedBox(height: 6),
            ],
            Expanded(
              child: Text(content,
                  maxLines: title.isNotEmpty ? 5 : 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: colors.onSurface.withValues(alpha: 0.55))),
            ),
          ],
        ),
      ),
    );
  }

  /// 云端模式状态分布：三个状态各走一次 page(status, limit:1).total（provider 内有缓存）
  Widget _buildCloudStatusTags(
      String domain, List<String> statuses, String type, ColorScheme colors) {
    return FutureBuilder<Map<String, int>>(
      future:
          context.read<AppProvider>().fetchCloudStatusCounts(domain, statuses),
      builder: (context, snap) {
        final counts = snap.data;
        return Row(children: [
          for (var i = 0; i < statuses.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            _buildStatusTag(StatusLabels.label(type, statuses[i]),
                counts?[statuses[i]] ?? 0, i == 0, colors),
          ],
        ]);
      },
    );
  }

  Widget _buildStatusTag(
      String label, int count, bool active, ColorScheme colors) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? colors.primary
                : colors.onSurface.withValues(alpha: 0.25),
          ),
        ),
        const SizedBox(width: 4),
        Text('$label $count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active
                  ? colors.onSurface
                  : colors.onSurface.withValues(alpha: 0.5),
            )),
      ],
    );
  }

  Widget _buildCoverCard(
      {required String title, String? imagePath, VoidCallback? onTap}) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: 78,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: imagePath != null && imagePath.isNotEmpty
                    ? FadeInLocalImage(
                        path: imagePath,
                        fit: BoxFit.cover,
                        errorWidget: Icon(Icons.image_outlined,
                            size: 20,
                            color: colors.onSurface.withValues(alpha: 0.2)))
                    : Icon(Icons.image_outlined,
                        size: 20,
                        color: colors.onSurface.withValues(alpha: 0.2)),
              ),
            ),
            const SizedBox(height: 4),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurface.withValues(alpha: 0.6))),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHint(String text) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Center(
          child: Text(text,
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.3)))),
    );
  }

  // ─── 标签模块 ──────────────────────────────────────────────────────

  Widget _buildTagsSection(
      List<Movie> movies, List<Book> books, List<Note> notes) {
    final colors = Theme.of(context).colorScheme;
    final freq = <String, int>{};
    for (final m in movies) {
      for (final g in m.genres) {
        freq[g] = (freq[g] ?? 0) + 1;
      }
    }
    for (final b in books) {
      for (final g in b.genres) {
        freq[g] = (freq[g] ?? 0) + 1;
      }
    }
    for (final n in notes) {
      for (final t in n.tags) {
        freq[t] = (freq[t] ?? 0) + 1;
      }
    }
    final sorted = freq.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topTags = sorted.take(10).map((e) => e.key).toList();

    if (topTags.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text('常用标签'.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
              const Spacer(),
              GestureDetector(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const TagManagementPage())),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('管理'.tr,
                        style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.4))),
                    Icon(Icons.chevron_right,
                        size: 16,
                        color: colors.onSurface.withValues(alpha: 0.3)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: topTags
                .map((tag) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(tag,
                          style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurface.withValues(alpha: 0.7))),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }

  // ─── 工具栏 ────────────────────────────────────────────────────────

  Widget _buildToolsGrid(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 与底部 dock / 抽屉同一套 assets/svg 实心图标，经 srcIn 着色
    final tools = <(String, String, VoidCallback)>[
      if (_userPrefs.showProfileToolStroll)
        (
          'assets/svg/man_bu.svg',
          '漫步'.tr,
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const StrollPage()))
        ),
      if (_userPrefs.showProfileToolQuickAdd)
        (
          'assets/svg/tian_jia.svg',
          '快捷添加'.tr,
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const QuickAddPage()))
        ),
      if (_userPrefs.showProfileToolStats)
        (
          'assets/svg/tong_ji.svg',
          '数据统计'.tr,
          () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const StatisticsPage()))
        ),
      if (_userPrefs.showProfileToolBackup)
        (
          'assets/svg/bei_fen.svg',
          '数据备份'.tr,
          () => _showBackupOptions(context)
        ),
      if (_userPrefs.showProfileToolExport)
        (
          'assets/svg/excel_export.svg',
          'EXCEL导出'.tr,
          () => _showExportOptions(context)
        ),
      if (_userPrefs.showProfileToolRecycleBin)
        (
          'assets/svg/hui_shou.svg',
          '回收站'.tr,
          () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const RecycleBinPage()))
        ),
      if (_userPrefs.showProfileToolSettings)
        (
          'assets/svg/setting.svg',
          '设置'.tr,
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const SettingsPage()))
        ),
      if (_userPrefs.showProfileToolFeedback)
        (
          'assets/svg/bug-report.svg',
          'BUG反馈'.tr,
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const FeedbackPage()))
        ),
    ];

    if (tools.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: tools.asMap().entries.map((e) {
            final isLast = e.key == tools.length - 1;
            return Column(
              children: [
                InkWell(
                  onTap: e.value.$3,
                  borderRadius: BorderRadius.only(
                    topLeft:
                        e.key == 0 ? const Radius.circular(12) : Radius.zero,
                    topRight:
                        e.key == 0 ? const Radius.circular(12) : Radius.zero,
                    bottomLeft:
                        isLast ? const Radius.circular(12) : Radius.zero,
                    bottomRight:
                        isLast ? const Radius.circular(12) : Radius.zero,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        SvgPicture.asset(
                          e.value.$1,
                          width: 18,
                          height: 18,
                          colorFilter: ColorFilter.mode(
                              colors.onSurface.withValues(alpha: 0.6),
                              BlendMode.srcIn),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(e.value.$2,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onSurface
                                        .withValues(alpha: 0.7)))),
                        Icon(Icons.chevron_right,
                            size: 16,
                            color: colors.onSurface.withValues(alpha: 0.2)),
                      ],
                    ),
                  ),
                ),
                if (!isLast)
                  Divider(
                      height: 1,
                      indent: 46,
                      endIndent: 16,
                      color: colors.outlineVariant),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // ─── 辅助方法 ──────────────────────────────────────────────────────

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  String _formatCount(int count) {
    if (count >= 10000) {
      return AppStrings.isEnglish
          ? '${(count / 1000000).toStringAsFixed(1)}M'
          : '${(count / 10000).toStringAsFixed(1)}万';
    }
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}k';
    return count.toString();
  }

  // ─── Hero 背景图 ─────────────────────────────────────────────────────

  Future<void> _pickHeroBackground() async {
    final colors = Theme.of(context).colorScheme;
    await appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 16),
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('编辑背景'.tr,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)))),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.folder_outlined,
                    size: 20, color: colors.onSurface.withValues(alpha: 0.6))),
            title: Text('从文件管理器选择'.tr,
                style: TextStyle(fontSize: 14, color: colors.onSurface)),
            trailing: Icon(Icons.chevron_right,
                color: colors.onSurface.withValues(alpha: 0.25)),
            onTap: () async {
              Navigator.pop(ctx);
              await _pickHeroBgFromFile();
            },
          ),
          if (_heroBgPath != null && _heroBgPath!.isNotEmpty) ...[
            Divider(
                height: 0.5,
                indent: 24,
                endIndent: 24,
                color: colors.outlineVariant),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.restart_alt_outlined,
                      size: 20, color: colors.error)),
              title: Text('恢复默认背景'.tr,
                  style: TextStyle(fontSize: 14, color: colors.error)),
              trailing: Icon(Icons.chevron_right,
                  color: colors.onSurface.withValues(alpha: 0.25)),
              onTap: () async {
                Navigator.pop(ctx);
                final oldPath = _userPrefs.heroBackgroundPath;
                await _userPrefs.clearHeroBackgroundPath();
                await ImagePathHelper.deleteOwnedImage(oldPath, 'hero_bg');
                if (!mounted) return;
                setState(() => _heroBgPath = null);
              },
            ),
          ],
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _pickHeroBgFromFile() async {
    try {
      final pickedFile = await _picker.pickImage(source: ImageSource.gallery);
      if (pickedFile == null) return;
      final appDirPath = await ImagePathHelper.getAppDir();
      final bgDir = Directory(path.join(appDirPath, 'hero_bg'));
      if (!await bgDir.exists()) await bgDir.create(recursive: true);
      final ext = path.extension(pickedFile.path);
      final fileName =
          'hero_${DateTime.now().millisecondsSinceEpoch}${ext.isNotEmpty ? ext : '.jpg'}';
      final savedPath = path.join(bgDir.path, fileName);
      await File(pickedFile.path).copy(savedPath);
      final oldPath = _userPrefs.heroBackgroundPath;
      await _userPrefs.setHeroBackgroundPath(savedPath);
      await ImagePathHelper.deleteOwnedImage(oldPath, 'hero_bg');
      if (!mounted) return;
      setState(() => _heroBgPath = savedPath);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择图片失败: {e}'.trf({'e': e}));
    }
  }

  // ─── 头像 ────────────────────────────────────────────────────────────

  void _onAvatarChanged() {
    setState(() => _avatarPath = _userPrefs.avatarPath);
    context.read<AppProvider>().notifyUserInfoChanged();
  }

  // ─── 备份弹窗 ────────────────────────────────────────────────────────

  void _showBackupOptions(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final options = <(IconData, String, String, Widget)>[
      (
        Icons.folder_outlined,
        '本地备份'.tr,
        '备份到本地文件夹，支持恢复'.tr,
        const BackupPage(),
      ),
      (
        Icons.cloud_outlined,
        '云备份'.tr,
        '云端存储备份数据，多端同步更方便'.tr,
        const CloudSyncPage(),
      ),
    ];
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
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
              child: Text('选择备份方式'.tr,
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
                    InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        _push(context, options[i].$4);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 13),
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
                              child: Icon(options[i].$1,
                                  size: 17, color: colors.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(options[i].$2,
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: colors.onSurface)),
                                  const SizedBox(height: 2),
                                  Text(options[i].$3,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: colors.onSurface
                                              .withValues(alpha: 0.4))),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                size: 18,
                                color:
                                    colors.onSurface.withValues(alpha: 0.25)),
                          ],
                        ),
                      ),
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

  void _showExportOptions(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final provider = context.read<AppProvider>();
    final userPrefs = UserPrefs();

    final options = <(String, IconData, int)>[];
    if (userPrefs.showMovieTab) {
      options.add((
        '影视',
        Icons.movie_outlined,
        provider.cloudMovieTotal ??
            provider.movies.where((m) => !m.isDeleted).length
      ));
    }
    if (userPrefs.showBookTab) {
      options.add((
        '阅读',
        Icons.menu_book_outlined,
        provider.cloudBookTotal ??
            provider.books.where((b) => !b.isDeleted).length
      ));
    }
    if (userPrefs.showGameTab) {
      options.add((
        '游戏',
        Icons.sports_esports_outlined,
        provider.cloudGameTotal ??
            provider.games.where((g) => !g.isDeleted).length
      ));
    }
    options.add((
      '笔记',
      Icons.sticky_note_2_outlined,
      provider.notes.where((n) => !n.isDeleted).length
    ));

    bool withImages = userPrefs.exportWithImages;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 20),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text('选择导出类型'.tr,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface))),
              const SizedBox(height: 4),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text('导出为 Excel (.xlsx) 格式'.tr,
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.4)))),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: withImages,
                onChanged: (v) async {
                  if (v) {
                    final ok = await _confirmEnableOnlineExport(ctx);
                    if (!ok) return;
                  }
                  setSheetState(() => withImages = v);
                  UserPrefs().setExportWithImages(v);
                },
                title: Text('附带图片缩略图（在线生成）'.tr,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface)),
                subtitle: Text('需要增强搜索 Token，上传数据后由服务器生成'.tr,
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.4))),
              ),
              Divider(height: 0.5, color: colors.outlineVariant),
              for (final (label, icon, count) in options) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10)),
                      child: Icon(icon,
                          size: 18,
                          color: colors.onSurface.withValues(alpha: 0.6))),
                  title: Text(label.tr,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface)),
                  subtitle: Text('{n} 条记录'.trf({'n': count}),
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.4))),
                  trailing: Icon(Icons.chevron_right,
                      color: colors.onSurface.withValues(alpha: 0.25)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    const reviewLabels = {'影视': '影评', '阅读': '书评', '游戏': '游戏评价'};
                    final reviewLabel = reviewLabels[label];
                    var withReviews = false;
                    if (reviewLabel != null) {
                      final entityLabel = label == '阅读' ? '书籍' : label;
                      final r = await _askExportWithReviews(
                          context, entityLabel, reviewLabel);
                      if (r == null) return; // 取消导出
                      withReviews = r;
                    }
                    if (!context.mounted) return;
                    _doExport(context, label,
                        withImages: withImages, withReviews: withReviews);
                  },
                ),
                if (label != options.last.$1)
                  Divider(height: 0.5, color: colors.outlineVariant),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _doExport(BuildContext context, String type,
      {bool withImages = false, bool withReviews = false}) async {
    if (withImages) {
      return _doOnlineExport(context, type, withReviews: withReviews);
    }
    if (!context.mounted) return;
    final provider = context.read<AppProvider>();
    try {
      File file;
      switch (type) {
        case '影视':
          // 云模式内存只有首页分片，导出必须走服务端全量接口
          final cloudMode = UserPrefs().cloudMovieMode;
          final movieRows = cloudMode
              ? await provider.cloudAllMovies()
              : provider.movies.where((m) => !m.isDeleted).toList();
          file = await ExcelExporter.exportMovies(
            movieRows,
            reviews: withReviews
                ? (cloudMode
                    ? await provider.cloudAllMovieReviews()
                    : await provider.getAllMovieReviews())
                : null,
            episodes: cloudMode
                ? await provider.cloudAllMovieEpisodes()
                : await provider.getAllMovieEpisodes(),
          );
          break;
        case '阅读':
          // 云模式内存只有首页分片，导出必须走服务端全量接口
          final bookCloudMode = UserPrefs().cloudBookMode;
          file = await ExcelExporter.exportBooks(
            bookCloudMode
                ? await provider.cloudAllBooks()
                : provider.books.where((b) => !b.isDeleted).toList(),
            reviews: withReviews ? await provider.getAllBookReviews() : null,
            chapters: await provider.getAllBookChapters(),
          );
          break;
        case '游戏':
          final gameCloudMode = UserPrefs().cloudGameMode;
          file = await ExcelExporter.exportGames(
            gameCloudMode
                ? await provider.cloudAllGames()
                : provider.games.where((g) => !g.isDeleted).toList(),
            reviews: withReviews ? await provider.getAllGameReviews() : null,
            completions: await provider.getGameCompletionsMap(),
            levels: await provider.getAllGameLevels(),
          );
          break;
        default:
          file = await ExcelExporter.exportNotes(UserPrefs().cloudNoteMode
              ? await provider.cloudAllNotes()
              : provider.notes.where((n) => !n.isDeleted).toList());
      }
      if (!context.mounted) return;
      final savedPath = await FileExportHelper.saveFile(
        source: file,
        fileName: path.basename(file.path),
        dialogTitle: '保存导出文件'.tr,
        allowedExtensions: const ['xlsx'],
      );
      try {
        await file.delete();
      } catch (_) {}
      if (!context.mounted || savedPath == null) return;
      _showExportResult(context, true, '已导出到 {path}'.trf({'path': savedPath}));
    } catch (e) {
      if (!context.mounted) return;
      _showExportResult(context, false, '导出失败：{e}'.trf({'e': e}));
    }
  }

  /// 导出前询问是否连同评论一起导出（影视/阅读/游戏）；返回 null 表示取消
  Future<bool?> _askExportWithReviews(
      BuildContext context, String entityLabel, String reviewLabel) async {
    final colors = Theme.of(context).colorScheme;
    final options = <(IconData, String, String, bool)>[
      (
        Icons.table_chart_outlined,
        '仅导出{entity}'.trf({'entity': entityLabel.tr}),
        '不附带{reviewLabel}工作表'.trf({'reviewLabel': reviewLabel.tr}),
        false,
      ),
      (
        Icons.rate_review_outlined,
        '连同{reviewLabel}一起导出'.trf({'reviewLabel': reviewLabel.tr}),
        '额外附带{reviewLabel}工作表'.trf({'reviewLabel': reviewLabel.tr}),
        true,
      ),
    ];
    return appModalBottomSheet<bool>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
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
                child: Text(
                  '是否连同{reviewLabel}一起导出？'.trf({'reviewLabel': reviewLabel.tr}),
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface),
                ),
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
                      InkWell(
                        onTap: () => Navigator.pop(sheetContext, options[i].$4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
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
                                child: Icon(options[i].$1,
                                    size: 17, color: colors.primary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      options[i].$2,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      options[i].$3,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: colors.onSurface
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  size: 18,
                                  color:
                                      colors.onSurface.withValues(alpha: 0.25)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 打开"附带封面图片"开关前的告知确认（涉及数据上传云端）
  Future<bool> _confirmEnableOnlineExport(BuildContext context) async {
    final colors = Theme.of(context).colorScheme;
    final ok = await appModalBottomSheet<bool>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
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
                child: Text(
                  '在线带图导出'.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface),
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline,
                        size: 17, color: colors.primary.withValues(alpha: 0.8)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '开启后，导出时会将本地数据库与图片打包上传至服务器，由服务器生成附带封面图片的 Excel 后回传下载。请知悉：\n'
                                '· 需增强搜索的影视与书籍 Token 均有效\n'
                                '· 涉及本地数据上传云端，请酌情使用\n'
                                '· 数据仅用于生成文件，下载完成后服务器将立即删除'
                            .tr,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.7,
                            color: colors.onSurface.withValues(alpha: 0.65)),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: FilledButton.tonal(
                          onPressed: () => Navigator.pop(sheetContext, false),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: Text('取消'.tr,
                              style: const TextStyle(
                                  fontSize: 14.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(sheetContext, true),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: Text('开启'.tr,
                              style: const TextStyle(
                                  fontSize: 14.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    return ok ?? false;
  }

  /// 在线带图导出：进度弹窗 → 打包/上传/排队/生成/下载 → 复用结果弹窗
  Future<void> _doOnlineExport(BuildContext context, String label,
      {bool withReviews = false}) async {
    const typeMap = {
      '影视': 'movies',
      '阅读': 'books',
      '游戏': 'games',
      '笔记': 'notes'
    };
    final type = typeMap[label] ?? 'movies';

    ServerExportEstimate estimate;
    if (!context.mounted) return;
    unawaited(appDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: Theme.of(dialogContext).colorScheme.surface,
          content: const Row(children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 16),
            Expanded(child: Text('正在检查导出数据...')),
          ]),
        ),
      ),
    ));
    try {
      estimate = await ServerExportService.estimate(type);
    } catch (error) {
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        _showExportResult(
            context, false, '导出失败：{e}'.trf({'e': error.toString()}));
      }
      return;
    }
    if (context.mounted) Navigator.of(context).pop();
    if (!context.mounted) return;
    if (estimate.isLarge) {
      final choice = await _confirmLargeOnlineExport(context, estimate);
      if (!context.mounted || choice == 0) return;
      if (choice == 1) {
        await _doExport(context, label,
            withImages: false, withReviews: withReviews);
        return;
      }
    }

    String statusText = '正在打包数据...'.tr;
    String detailText = '{records} 条记录 · {images} 张图片 · {size}'.trf({
      'records': estimate.records,
      'images': estimate.images,
      'size': _formatExportBytes(estimate.imageBytes),
    });
    double? progressValue;
    StateSetter? dialogSetState;
    BuildContext? dialogCtx;
    bool exportFinished = false;
    final stopwatch = Stopwatch()..start();
    Timer? elapsedTimer;

    final exportFuture = ServerExportService.export(
      type: type,
      withReviews: withReviews,
      onProgress: (stage,
          {percent = 0,
          position = 0,
          processed = 0,
          total = 0,
          bytes = 0,
          phase = ''}) {
        switch (stage) {
          case ServerExportStage.packing:
            statusText = '正在打包数据...'.tr;
            progressValue = total > 0 ? processed / total : null;
            detailText = total > 0
                ? '已处理 {processed}/{total} 张图片 · {size}'.trf({
                    'processed': processed,
                    'total': total,
                    'size': _formatExportBytes(bytes),
                  })
                : '{records} 条记录 · 无有效图片'.trf({
                    'records': estimate.records,
                  });
          case ServerExportStage.uploading:
            statusText = '正在上传...'.tr;
            progressValue = null;
            detailText = '图片原始大小 {size} · 请保持网络连接'.trf({
              'size': _formatExportBytes(estimate.imageBytes),
            });
          case ServerExportStage.queued:
            statusText = position > 0
                ? '排队中（第 {n} 位）...'.trf({'n': position})
                : '排队中...'.tr;
            progressValue = null;
            detailText = '上传完成，服务器任务已创建'.tr;
          case ServerExportStage.processing:
            statusText =
                phase == 'saving' ? '正在写入 Excel...'.tr : '服务器生成中...'.tr;
            progressValue = percent > 0 ? percent / 100 : null;
            detailText = total > 0
                ? '已处理 {processed}/{total} 条记录'.trf({
                    'processed': processed,
                    'total': total,
                  })
                : '服务器正在准备数据'.tr;
          case ServerExportStage.downloading:
            statusText = '正在下载结果...'.tr;
            progressValue = null;
            detailText = '文件生成完成，正在下载'.tr;
        }
        final ctx = dialogCtx;
        if (ctx != null && ctx.mounted) dialogSetState?.call(() {});
      },
    );

    File? resultFile;
    Object? exportError;
    exportFuture.then((file) {
      resultFile = file;
    }).catchError((e) {
      exportError = e;
    }).whenComplete(() {
      exportFinished = true;
      final ctx = dialogCtx;
      if (ctx != null && ctx.mounted) Navigator.pop(ctx);
    });

    elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      dialogSetState?.call(() {});
    });

    await appDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogCtx = ctx;
        if (exportFinished) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ctx.mounted) Navigator.pop(ctx);
          });
        }
        return StatefulBuilder(
          builder: (ctx, setState) {
            dialogSetState = setState;
            final colors = Theme.of(ctx).colorScheme;
            return AlertDialog(
              backgroundColor: colors.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              title: Text('带图导出'.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: progressValue,
                    minHeight: 4,
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    statusText,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface.withValues(alpha: 0.7)),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    detailText,
                    style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: colors.onSurface.withValues(alpha: 0.48)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '已用时 {time} · 请保持应用运行'.trf({
                      'time': _formatExportElapsed(stopwatch.elapsed),
                    }),
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.38)),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    elapsedTimer.cancel();
    stopwatch.stop();
    dialogSetState = null;

    if (!context.mounted) return;
    if (resultFile != null) {
      final source = resultFile!;
      try {
        final savedPath = await FileExportHelper.saveFile(
          source: source,
          fileName: path.basename(source.path),
          dialogTitle: '保存导出文件'.tr,
          allowedExtensions: const ['xlsx'],
        );
        if (!context.mounted || savedPath == null) return;
        _showExportResult(
            context, true, '已导出到 {path}'.trf({'path': savedPath}));
      } catch (e) {
        if (context.mounted) {
          _showExportResult(context, false, '保存导出文件失败：{e}'.trf({'e': e}));
        }
      } finally {
        try {
          await source.delete();
        } catch (_) {}
      }
    } else {
      _showExportResult(
          context, false, '导出失败：{e}'.trf({'e': exportError ?? ''}));
    }
  }

  Future<int> _confirmLargeOnlineExport(
      BuildContext context, ServerExportEstimate estimate) async {
    final colors = Theme.of(context).colorScheme;
    final choice = await appDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('导出数据量较大'.tr),
        content: Text(
          '{records} 条记录，{images} 张图片，图片原始大小约 {size}。\n带图导出可能耗时较长，请连接稳定网络并保持应用运行。'
              .trf({
            'records': estimate.records,
            'images': estimate.images,
            'size': _formatExportBytes(estimate.imageBytes),
          }),
          style: const TextStyle(fontSize: 13, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 0),
            child: Text('取消'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 1),
            child: Text('不带图片导出'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 2),
            child: Text('继续带图导出'.tr),
          ),
        ],
      ),
    );
    return choice ?? 0;
  }

  String _formatExportBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatExportElapsed(Duration elapsed) {
    final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _showExportResult(BuildContext context, bool success, String message) {
    final colors = Theme.of(context).colorScheme;
    final accent = success ? colors.primary : colors.error;
    appDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: colors.surface,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      success
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: accent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    (success ? '导出成功' : '导出失败').tr,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.6,
                          color: colors.onSurface.withValues(alpha: 0.6)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: Text('确定'.tr,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
