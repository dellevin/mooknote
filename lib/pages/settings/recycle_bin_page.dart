import 'package:flutter/material.dart';
import '../../utils/markdown_utils.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/custom_module_icon.dart';
import '../../widgets/fade_in_local_image.dart';

/// 回收站页面
class RecycleBinPage extends StatefulWidget {
  const RecycleBinPage({super.key});

  @override
  State<RecycleBinPage> createState() => _RecycleBinPageState();
}

enum _ItemType {
  movie,
  book,
  note,
  game,
  movieReview,
  bookReview,
  bookExcerpt,
  gameReview,
  person,
  movieCharacter,
  bookCharacter,
  gameCharacter,
  customModule,
  customModuleDesign,
  customModuleItem,
  playlist
}

class _DeletedItem {
  final Object source;
  final _ItemType type;
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final String typeLabel;

  _DeletedItem.movie(Movie m)
      : source = m,
        type = _ItemType.movie,
        id = m.id,
        title = m.title,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(m.updatedAt)}),
        icon = Icons.movie_outlined,
        typeLabel = '影视'.tr;

  _DeletedItem.book(Book b)
      : source = b,
        type = _ItemType.book,
        id = b.id,
        title = b.title,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(b.updatedAt)}),
        icon = Icons.menu_book_outlined,
        typeLabel = '书籍'.tr;

  _DeletedItem.note(Note n)
      : source = n,
        type = _ItemType.note,
        id = n.id,
        title = n.title.isNotEmpty ? n.title : n.summary,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(n.updatedAt)}),
        icon = Icons.description_outlined,
        typeLabel = '笔记'.tr;

  _DeletedItem.movieReview(MovieReview r)
      : source = r,
        type = _ItemType.movieReview,
        id = r.id,
        title = r.content.isNotEmpty ? markdownToPlainText(r.content) : '影评'.tr,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(r.updatedAt)}),
        icon = Icons.rate_review_outlined,
        typeLabel = '影评'.tr;

  _DeletedItem.bookReview(BookReview r)
      : source = r,
        type = _ItemType.bookReview,
        id = r.id,
        title = r.content.isNotEmpty ? markdownToPlainText(r.content) : '书评'.tr,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(r.updatedAt)}),
        icon = Icons.rate_review_outlined,
        typeLabel = '书评'.tr;

  _DeletedItem.bookExcerpt(BookExcerpt e)
      : source = e,
        type = _ItemType.bookExcerpt,
        id = e.id,
        title = e.content.isNotEmpty ? e.content : '摘抄'.tr,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(e.updatedAt)}),
        icon = Icons.format_quote_outlined,
        typeLabel = '书摘'.tr;

  _DeletedItem.game(Game g)
      : source = g,
        type = _ItemType.game,
        id = g.id,
        title = g.title,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(g.updatedAt)}),
        icon = Icons.sports_esports_outlined,
        typeLabel = '游戏'.tr;

  _DeletedItem.gameReview(GameReview r)
      : source = r,
        type = _ItemType.gameReview,
        id = r.id,
        title =
            r.content.isNotEmpty ? markdownToPlainText(r.content) : '游戏评价'.tr,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(r.updatedAt)}),
        icon = Icons.rate_review_outlined,
        typeLabel = '游戏评价'.tr;

  _DeletedItem.person(Person p)
      : source = p,
        type = _ItemType.person,
        id = p.id,
        title = p.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(p.updatedAt)}),
        icon = Icons.person_outline,
        typeLabel = '人物'.tr;

  _DeletedItem.movieCharacter(MovieCharacter c)
      : source = c,
        type = _ItemType.movieCharacter,
        id = c.id,
        title = c.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(c.updatedAt)}),
        icon = Icons.movie_outlined,
        typeLabel = '影视角色'.tr;

  _DeletedItem.bookCharacter(BookCharacter c)
      : source = c,
        type = _ItemType.bookCharacter,
        id = c.id,
        title = c.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(c.updatedAt)}),
        icon = Icons.menu_book_outlined,
        typeLabel = '书籍角色'.tr;

  _DeletedItem.gameCharacter(GameCharacter c)
      : source = c,
        type = _ItemType.gameCharacter,
        id = c.id,
        title = c.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(c.updatedAt)}),
        icon = Icons.sports_esports_outlined,
        typeLabel = '游戏角色'.tr;

  _DeletedItem.customModule(CustomModule module)
      : source = module,
        type = _ItemType.customModule,
        id = module.id,
        title = module.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(module.updatedAt)}),
        icon = Icons.dashboard_customize_outlined,
        typeLabel = '自定义分类'.tr;

  _DeletedItem.customModuleDesign(CustomModuleDesign design, String moduleName)
      : source = design,
        type = _ItemType.customModuleDesign,
        id = design.id,
        title = design.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(design.updatedAt)}),
        icon = Icons.article_outlined,
        typeLabel = '{name} · 表单设计'.trf({'name': moduleName});

  _DeletedItem.customModuleItem(CustomModuleItem i, String moduleName)
      : source = i,
        type = _ItemType.customModuleItem,
        id = i.id,
        title = i.title,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(i.updatedAt)}),
        icon = Icons.dashboard_customize_outlined,
        typeLabel = moduleName;

  _DeletedItem.playlist(Playlist p)
      : source = p,
        type = _ItemType.playlist,
        id = p.id,
        title = p.name,
        subtitle = '删除于 {date}'.trf({'date': _fmtDate(p.updatedAt)}),
        icon = Icons.playlist_play_outlined,
        typeLabel = '片单'.tr;

  String? get imagePath {
    final value = source;
    if (value is Movie) return value.posterPath;
    if (value is Book) return value.coverPath;
    if (value is Note) return value.images.isEmpty ? null : value.images.first;
    if (value is Game) return value.coverPath;
    if (value is MovieReview) return value.images.isEmpty ? null : value.images.first;
    if (value is BookReview) return value.images.isEmpty ? null : value.images.first;
    if (value is GameReview) return value.images.isEmpty ? null : value.images.first;
    if (value is Person) return value.photoPath;
    if (value is MovieCharacter) return value.imagePath;
    if (value is BookCharacter) return value.imagePath;
    if (value is GameCharacter) return value.imagePath;
    if (value is CustomModuleItem) return value.coverPath;
    if (value is Playlist) return value.coverPath;
    return null;
  }

  static String _fmtDate(DateTime dt) =>
      '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
}

class _RecycleBinPageState extends State<RecycleBinPage> {
  List<_DeletedItem> _allItems = [];
  _ItemType? _filterType;
  bool _isLoading = true;
  bool _isClearing = false;

  List<_DeletedItem> get _filteredItems => _filterType == null
      ? _allItems
      : _allItems.where((i) => i.type == _filterType).toList();

  @override
  void initState() {
    super.initState();
    _loadDeletedItems();
  }

  Future<void> _loadDeletedItems({bool showLoading = true, bool finishClearing = false}) async {
    if (!mounted) return;
    if (showLoading) setState(() => _isLoading = true);
    final provider = context.read<AppProvider>();
    final movies = await provider.getDeletedMovies();
    final books = await provider.getDeletedBooks();
    final notes = await provider.getDeletedNotes();
    final games = await provider.getDeletedGames();
    final movieReviews = await provider.getDeletedMovieReviews();
    final bookReviews = await provider.getDeletedBookReviews();
    final bookExcerpts = await provider.getDeletedBookExcerpts();
    final gameReviews = await provider.getDeletedGameReviews();
    final people = await provider.getDeletedPeople();
    final movieCharacters = await provider.getDeletedMovieCharacters();
    final bookCharacters = await provider.getDeletedBookCharacters();
    final gameCharacters = await provider.getDeletedGameCharacters();
    final customModules = await provider.getDeletedCustomModules();
    final customDesigns = await provider.getDeletedCustomModuleDesigns();
    final customItems = await provider.getDeletedCustomModuleItems();
    final playlists = await provider.getDeletedPlaylists();
    // 只显示删除树根：分类删除时隐藏其级联删除的设计和条目，避免重复恢复/彻底删除。
    final activeModuleNames = {for (final m in provider.customModules) m.id: m.name};
    final deletedModuleNames = {for (final m in customModules) m.id: m.name};
    final moduleNames = {...activeModuleNames, ...deletedModuleNames};
    final deletedModuleIds = deletedModuleNames.keys.toSet();
    if (!mounted) return;
    setState(() {
      _allItems = [
        for (final m in movies) _DeletedItem.movie(m),
        for (final b in books) _DeletedItem.book(b),
        for (final n in notes) _DeletedItem.note(n),
        for (final g in games) _DeletedItem.game(g),
        for (final r in movieReviews) _DeletedItem.movieReview(r),
        for (final r in bookReviews) _DeletedItem.bookReview(r),
        for (final e in bookExcerpts) _DeletedItem.bookExcerpt(e),
        for (final r in gameReviews) _DeletedItem.gameReview(r),
        for (final p in people) _DeletedItem.person(p),
        for (final c in movieCharacters) _DeletedItem.movieCharacter(c),
        for (final c in bookCharacters) _DeletedItem.bookCharacter(c),
        for (final c in gameCharacters) _DeletedItem.gameCharacter(c),
        for (final m in customModules) _DeletedItem.customModule(m),
        for (final d in customDesigns)
          if (!deletedModuleIds.contains(d.moduleId) && moduleNames.containsKey(d.moduleId))
            _DeletedItem.customModuleDesign(d, moduleNames[d.moduleId]!),
        for (final i in customItems)
          if (!deletedModuleIds.contains(i.moduleId) && activeModuleNames.containsKey(i.moduleId))
            _DeletedItem.customModuleItem(i, activeModuleNames[i.moduleId]!),
        for (final p in playlists) _DeletedItem.playlist(p),
      ];
      _isLoading = false;
      if (finishClearing) _isClearing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('回收站'.tr),
        actions: [
          if (_allItems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: _isClearing ? null : _showClearAllDialog,
                style: TextButton.styleFrom(
                  backgroundColor: colors.surface,
                  foregroundColor: Colors.red,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                        color: colors.error.withValues(alpha: 0.15),
                        width: 0.5),
                  ),
                  minimumSize: Size.zero,
                ),
                child: _isClearing
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: colors.error),
                      )
                    : Text('清空'.tr,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: colors.primary))
          : Column(
              children: [
                _buildFilterRow(),
                if (_isClearing) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: _filteredItems.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadDeletedItems,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: _filteredItems.length,
                            itemBuilder: (_, i) =>
                                _buildCard(_filteredItems[i]),
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterRow() {
    final colors = Theme.of(context).colorScheme;
    final chips = <Widget>[
      _filterChip('全部'.tr, null),
      _filterChip('影视'.tr, _ItemType.movie),
      _filterChip('书籍'.tr, _ItemType.book),
      _filterChip('笔记'.tr, _ItemType.note),
      _filterChip('游戏'.tr, _ItemType.game),
      _filterChip('影评'.tr, _ItemType.movieReview),
      _filterChip('书评'.tr, _ItemType.bookReview),
      _filterChip('书摘'.tr, _ItemType.bookExcerpt),
      _filterChip('游戏评价'.tr, _ItemType.gameReview),
      _filterChip('人物'.tr, _ItemType.person),
      _filterChip('影视角色'.tr, _ItemType.movieCharacter),
      _filterChip('书籍角色'.tr, _ItemType.bookCharacter),
      _filterChip('游戏角色'.tr, _ItemType.gameCharacter),
      _filterChip('自定义分类'.tr, _ItemType.customModule),
      _filterChip('表单设计'.tr, _ItemType.customModuleDesign),
      _filterChip('自定义条目'.tr, _ItemType.customModuleItem),
      _filterChip('片单'.tr, _ItemType.playlist),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(color: colors.outlineVariant, width: 0.5)),
      ),
      child: ShaderMask(
        shaderCallback: (Rect bounds) {
          return const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: [0.0, 0.04, 0.96, 1.0],
          ).createShader(bounds);
        },
        blendMode: BlendMode.dstIn,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (var i = 0; i < chips.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                chips[i],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String label, _ItemType? type) {
    final colors = Theme.of(context).colorScheme;
    final active = _filterType == type;
    final count = type == null
        ? _allItems.length
        : _allItems.where((i) => i.type == type).length;
    return GestureDetector(
      onTap: _isClearing ? null : () => setState(() => _filterType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          '$label · $count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: active
                ? colors.onPrimary
                : colors.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(_DeletedItem item) {
    final colors = Theme.of(context).colorScheme;
    return Dismissible(
      key: Key('${item.type.name}_${item.id}'),
      direction: DismissDirection.endToStart,
      background: _buildDismissBackground(),
      confirmDismiss: (_) async => _showConfirmDialog('确定要彻底删除吗？此操作不可恢复。'.tr),
      // 确认弹窗已在 confirmDismiss 完成，这里直接执行删除，避免二次确认
      onDismissed: (_) {
        setState(() => _allItems
            .removeWhere((e) => e.id == item.id && e.type == item.type));
        _doPermanentDelete(item);
      },
      child: GestureDetector(
        onTap: () => _showPreview(item),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant, width: 0.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant, width: 0.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: item.imagePath != null && item.imagePath!.isNotEmpty
                      ? FadeInLocalImage(
                          path: item.imagePath,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorWidget: _buildFallbackVisual(item, colors),
                        )
                      : _buildFallbackVisual(item, colors),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: colors.onSurface,
                                height: 1.3),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                                color: colors.outlineVariant, width: 0.5),
                          ),
                          child: Text(
                            item.typeLabel,
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface.withValues(alpha: 0.4)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.subtitle,
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.35)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _actionBtn(
                  Icons.restore, '恢复'.tr, colors.primary, () => _restore(item)),
              const SizedBox(width: 6),
              _actionBtn(Icons.delete_outline, '删除'.tr, colors.error,
                  () => _permanentDelete(item)),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildFallbackVisual(_DeletedItem item, ColorScheme colors) {
    final source = item.source;
    if (source is CustomModule) {
      return Center(
        child: buildCustomModuleIcon(
          source.icon,
          size: 18,
          color: colors.onSurface.withValues(alpha: 0.5),
          fallback: item.icon,
        ),
      );
    }
    return Center(
      child: Icon(item.icon, size: 20, color: colors.onSurface.withValues(alpha: 0.5)),
    );
  }

  List<(String, String)> _previewDetails(_DeletedItem item) {
    final value = item.source;
    final details = <(String, String)>[];
    void add(String label, Object? content) {
      final text = content?.toString().trim() ?? '';
      if (text.isNotEmpty) details.add((label, text));
    }

    if (value is Movie) {
      add('导演'.tr, value.directors.join(' / '));
      add('类型'.tr, value.genres.join(' / '));
      add('评分'.tr, value.rating);
      add('简介'.tr, value.summary);
    } else if (value is Book) {
      add('作者'.tr, value.authors.join(' / '));
      add('出版社'.tr, value.publisher);
      add('类型'.tr, value.genres.join(' / '));
      add('评分'.tr, value.rating);
      add('简介'.tr, value.summary);
    } else if (value is Note) {
      add('标签'.tr, value.tags.join(' / '));
      add('内容'.tr, markdownToPlainText(value.content));
    } else if (value is Game) {
      add('平台'.tr, value.platforms.join(' / '));
      add('开发者'.tr, value.developer.join(' / '));
      add('类型'.tr, value.genres.join(' / '));
      add('评分'.tr, value.rating);
      add('简介'.tr, value.summary);
    } else if (value is MovieReview) {
      add('作者'.tr, value.reviewer);
      add('来源'.tr, value.source);
      add('内容'.tr, markdownToPlainText(value.content));
    } else if (value is BookReview) {
      add('作者'.tr, value.reviewer);
      add('来源'.tr, value.source);
      add('内容'.tr, markdownToPlainText(value.content));
    } else if (value is GameReview) {
      add('内容'.tr, markdownToPlainText(value.content));
    } else if (value is BookExcerpt) {
      add('章节'.tr, value.chapter);
      add('摘抄'.tr, value.content);
      add('感想'.tr, value.comment);
    } else if (value is Person) {
      add('职业'.tr, value.occupation.join(' / '));
      add('出生地'.tr, value.birthPlace);
      add('简介'.tr, value.summary);
    } else if (value is MovieCharacter) {
      add('角色'.tr, value.role);
      add('标签'.tr, value.tags.join(' / '));
      add('简介'.tr, value.description);
    } else if (value is BookCharacter) {
      add('角色'.tr, value.role);
      add('标签'.tr, value.tags.join(' / '));
      add('简介'.tr, value.description);
    } else if (value is GameCharacter) {
      add('角色'.tr, value.role);
      add('标签'.tr, value.tags.join(' / '));
      add('简介'.tr, value.description);
    } else if (value is CustomModule) {
      add('状态'.tr, value.isEnabled ? '已启用'.tr : '已停用'.tr);
    } else if (value is CustomModuleDesign) {
      add('字段'.tr, value.fields.map((f) => f.label).join(' / '));
    } else if (value is CustomModuleItem) {
      for (final entry in value.data.entries) {
        add(entry.key, entry.value is List ? (entry.value as List).join(' / ') : entry.value);
      }
    } else if (value is Playlist) {
      add('类型'.tr, value.typeLabel.tr);
      add('条目数量'.tr, value.itemCount);
      add('简介'.tr, value.description);
    }
    return details;
  }

  void _showPreview(_DeletedItem item) {
    final colors = Theme.of(context).colorScheme;
    final details = _previewDetails(item);
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: colors.onSurface.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 88,
                      height: 112,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: item.imagePath != null && item.imagePath!.isNotEmpty
                          ? FadeInLocalImage(
                              path: item.imagePath,
                              width: 88,
                              height: 112,
                              fit: BoxFit.cover,
                              errorWidget: _buildFallbackVisual(item, colors),
                            )
                          : _buildFallbackVisual(item, colors),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title,
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: colors.onSurface)),
                          const SizedBox(height: 8),
                          Text(item.typeLabel,
                              style: TextStyle(fontSize: 13, color: colors.primary, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Text(item.subtitle,
                              style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.45))),
                        ],
                      ),
                    ),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Divider(height: 1, color: colors.outlineVariant),
                  const SizedBox(height: 8),
                  for (final detail in details)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 64,
                            child: Text(detail.$1,
                                style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.45))),
                          ),
                          Expanded(
                            child: Text(detail.$2,
                                style: TextStyle(fontSize: 13, height: 1.45, color: colors.onSurface.withValues(alpha: 0.8))),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _restore(item);
                    },
                    icon: const Icon(Icons.restore, size: 18),
                    label: Text('恢复'.tr),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDismissBackground() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.red,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 24),
      child: const Icon(Icons.delete_forever, color: Colors.white, size: 22),
    );
  }

  Widget _actionBtn(
      IconData icon, String tooltip, Color color, VoidCallback onTap) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Tooltip(
          message: tooltip,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: colors.outlineVariant, width: 0.5),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(Icons.delete_outline,
                size: 32, color: colors.onSurface.withValues(alpha: 0.15)),
          ),
          const SizedBox(height: 16),
          Text(
            (_filterType == null ? '回收站是空的' : '没有删除的项目').tr,
            style: TextStyle(
                fontSize: 14, color: colors.onSurface.withValues(alpha: 0.35)),
          ),
          const SizedBox(height: 4),
          Text('删除的项目会显示在这里'.tr,
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.25))),
        ],
      ),
    );
  }

  Future<void> _restore(_DeletedItem item) async {
    final confirmed = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认恢复'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface)),
        content: Text(
          '确定要恢复"{title}"到{type}里面吗？'
              .trf({'title': item.title, 'type': item.typeLabel}),
          style: TextStyle(
              fontSize: 14,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.6)),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('恢复'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
    if (confirmed != true || !mounted) return;
    final provider = context.read<AppProvider>();
    // 清空回收站进行中，单条恢复可能被随后的批量硬删覆盖
    if (provider.isClearingRecycleBin) return;
    switch (item.type) {
      case _ItemType.movie:
        await provider.restoreMovie(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '影视'.tr}));
      case _ItemType.book:
        await provider.restoreBook(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '书籍'.tr}));
      case _ItemType.note:
        await provider.restoreNote(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '笔记'.tr}));
      case _ItemType.game:
        await provider.restoreGame(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '游戏'.tr}));
      case _ItemType.movieReview:
        await provider.restoreMovieReview(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '影评'.tr}));
      case _ItemType.bookReview:
        await provider.restoreBookReview(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '书评'.tr}));
      case _ItemType.bookExcerpt:
        await provider.restoreBookExcerpt(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '书摘'.tr}));
      case _ItemType.gameReview:
        await provider.restoreGameReview(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '游戏评价'.tr}));
      case _ItemType.person:
        await provider.restorePerson(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '人物'.tr}));
      case _ItemType.movieCharacter:
        await provider.restoreMovieCharacter(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '影视角色'.tr}));
      case _ItemType.bookCharacter:
        await provider.restoreBookCharacter(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '书籍角色'.tr}));
      case _ItemType.gameCharacter:
        await provider.restoreGameCharacter(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '游戏角色'.tr}));
      case _ItemType.customModule:
        await provider.restoreCustomModule(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '自定义分类'.tr}));
      case _ItemType.customModuleDesign:
        await provider.restoreCustomModuleDesign(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '表单设计'.tr}));
      case _ItemType.customModuleItem:
        await provider.restoreCustomModuleItem(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': item.typeLabel}));
      case _ItemType.playlist:
        await provider.restorePlaylist(item.id);
        if (mounted)
          ToastUtil.show(context, '{type}已恢复'.trf({'type': '片单'.tr}));
    }
    _loadDeletedItems();
  }

  Future<void> _permanentDelete(_DeletedItem item) async {
    final confirmed = await _showConfirmDialog('确定要彻底删除吗？此操作不可恢复。'.tr);
    if (!confirmed) return;
    await _doPermanentDelete(item);
  }

  Future<void> _doPermanentDelete(_DeletedItem item) async {
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    // 清空回收站进行中，跳过单条删除（批量操作会统一处理）
    if (provider.isClearingRecycleBin) {
      _loadDeletedItems();
      return;
    }
    switch (item.type) {
      case _ItemType.movie:
        await provider.permanentDeleteMovie(item.id);
      case _ItemType.book:
        await provider.permanentDeleteBook(item.id);
      case _ItemType.note:
        await provider.permanentDeleteNote(item.id);
      case _ItemType.game:
        await provider.permanentDeleteGame(item.id);
      case _ItemType.movieReview:
        await provider.permanentDeleteMovieReview(item.id);
      case _ItemType.bookReview:
        await provider.permanentDeleteBookReview(item.id);
      case _ItemType.bookExcerpt:
        await provider.permanentDeleteBookExcerpt(item.id);
      case _ItemType.gameReview:
        await provider.permanentDeleteGameReview(item.id);
      case _ItemType.person:
        await provider.permanentDeletePerson(item.id);
      case _ItemType.movieCharacter:
        await provider.permanentDeleteMovieCharacter(item.id);
      case _ItemType.bookCharacter:
        await provider.permanentDeleteBookCharacter(item.id);
      case _ItemType.gameCharacter:
        await provider.permanentDeleteGameCharacter(item.id);
      case _ItemType.customModule:
        await provider.permanentDeleteCustomModule(item.id);
      case _ItemType.customModuleDesign:
        await provider.permanentDeleteCustomModuleDesign(item.id);
      case _ItemType.customModuleItem:
        await provider.permanentDeleteCustomModuleItem(item.id);
      case _ItemType.playlist:
        await provider.permanentDeletePlaylist(item.id);
    }
    _loadDeletedItems();
    if (mounted) ToastUtil.show(context, '已彻底删除'.tr);
  }

  Future<bool> _showConfirmDialog(String message) async {
    final colors = Theme.of(context).colorScheme;
    final result = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text(message,
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
                foregroundColor: colors.onSurface.withValues(alpha: 0.6)),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
    return result ?? false;
  }

  void _showClearAllDialog() {
    final pageContext = context;
    final colors = Theme.of(pageContext).colorScheme;
    appDialog(
      context: pageContext,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.red, size: 22),
            const SizedBox(width: 8),
            Text('清空回收站'.tr,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
          ],
        ),
        content: Text(
          '确定要清空回收站吗？所有项目将被彻底删除，此操作不可恢复。'.tr,
          style: TextStyle(
              fontSize: 14,
              color: colors.onSurface.withValues(alpha: 0.6),
              height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(
                foregroundColor: colors.onSurface.withValues(alpha: 0.6)),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (!pageContext.mounted) return;
              setState(() => _isClearing = true);
              try {
                await pageContext.read<AppProvider>().clearRecycleBin();
                await _loadDeletedItems(showLoading: false, finishClearing: true);
                if (pageContext.mounted) ToastUtil.show(pageContext, '回收站已清空'.tr);
              } finally {
                if (mounted && _isClearing) setState(() => _isClearing = false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('清空'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
