import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/fade_in_local_image.dart';
import 'character_detail_page.dart';

/// 聚合影视、书籍、游戏角色的全局浏览页。
class CharacterBrowsePage extends StatefulWidget {
  const CharacterBrowsePage({super.key});

  @override
  State<CharacterBrowsePage> createState() => _CharacterBrowsePageState();
}

class _CharacterBrowsePageState extends State<CharacterBrowsePage> {
  bool _isLoading = true;
  bool _loadError = false;
  List<CharacterAppearance> _items = const [];
  late int _layoutStyle;
  bool _isSearching = false;
  final _searchController = TextEditingController();
  String _searchKeyword = '';

  @override
  void initState() {
    super.initState();
    _layoutStyle = UserPrefs().characterBrowseLayoutStyle;
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    final provider = context.read<AppProvider>();
    try {
      final List<Movie> movies = provider.isCloudMovieMode
          ? await provider.cloudAllMovies()
          : provider.movies.where((item) => !item.isDeleted).toList();
      final List<Book> books = provider.isCloudBookMode
          ? await provider.cloudAllBooks()
          : provider.books.where((item) => !item.isDeleted).toList();
      final List<Game> games = provider.isCloudGameMode
          ? await provider.cloudAllGames()
          : provider.games.where((item) => !item.isDeleted).toList();
      final movieTitles = {for (final item in movies) item.id: item.title};
      final movieCovers = {for (final item in movies) item.id: item.posterPath};
      final bookTitles = {for (final item in books) item.id: item.title};
      final bookCovers = {for (final item in books) item.id: item.coverPath};
      final gameTitles = {for (final item in games) item.id: item.title};
      final gameCovers = {for (final item in games) item.id: item.coverPath};

      final movieCharacters = await provider.getAllMovieCharacters();
      final bookCharacters = await provider.getAllBookCharacters();
      final gameCharacters = await provider.getAllGameCharacters();
      final items = <CharacterAppearance>[
        for (final character in movieCharacters)
          if (movieTitles.containsKey(character.movieId))
            CharacterAppearance(
              entityType: 'movie',
              entityId: character.movieId,
              workTitle: movieTitles[character.movieId]!,
              workCoverPath: movieCovers[character.movieId],
              character: character,
            ),
        for (final character in bookCharacters)
          if (bookTitles.containsKey(character.bookId))
            CharacterAppearance(
              entityType: 'book',
              entityId: character.bookId,
              workTitle: bookTitles[character.bookId]!,
              workCoverPath: bookCovers[character.bookId],
              character: character,
            ),
        for (final character in gameCharacters)
          if (gameTitles.containsKey(character.gameId))
            CharacterAppearance(
              entityType: 'game',
              entityId: character.gameId,
              workTitle: gameTitles[character.gameId]!,
              workCoverPath: gameCovers[character.gameId],
              character: character,
            ),
      ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _showLayoutSheet() async {
    final colors = Theme.of(context).colorScheme;
    final options = <(int, IconData, String)>[
      (0, Icons.grid_view_rounded, '瀑布流'.tr),
      (1, Icons.view_agenda_rounded, '列表'.tr),
    ];
    await appModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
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
              child: Text('显示方式'.tr,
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
                    _buildLayoutOption(sheetContext, options[i], colors),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutOption(
    BuildContext sheetContext,
    (int, IconData, String) option,
    ColorScheme colors,
  ) {
    final selected = _layoutStyle == option.$1;
    return InkWell(
      onTap: () async {
        final navigator = Navigator.of(sheetContext);
        await UserPrefs().setCharacterBrowseLayoutStyle(option.$1);
        if (!mounted) return;
        setState(() => _layoutStyle = option.$1);
        navigator.pop();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(option.$2, size: 17, color: colors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(option.$3,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.w400,
                    color: colors.onSurface)),
          ),
          if (selected)
            Icon(Icons.check_rounded, size: 19, color: colors.primary),
        ]),
      ),
    );
  }

  String _typeLabel(String type) => switch (type) {
        'movie' => '影视'.tr,
        'book' => '书籍'.tr,
        'game' => '游戏'.tr,
        _ => '',
      };

  IconData _typeIcon(String type) => switch (type) {
        'movie' => Icons.movie_outlined,
        'book' => Icons.menu_book_outlined,
        'game' => Icons.sports_esports_outlined,
        _ => Icons.category_outlined,
      };

  List<CharacterAppearance> get _filteredItems {
    final keyword = _searchKeyword.trim().toLowerCase();
    if (keyword.isEmpty) return _items;
    return _items.where((item) {
      final aliases = item.character.aliases as List<String>;
      return item.name.toLowerCase().contains(keyword) ||
          aliases.any((alias) => alias.toLowerCase().contains(keyword));
    }).toList();
  }

  void _openDetail(CharacterAppearance item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterDetailPage(
          entityType: item.entityType,
          entityId: item.entityId,
          character: item.character,
          workTitle: item.workTitle,
          allAppearances: _items,
        ),
      ),
    ).then((_) => _loadItems());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final searchWidth =
        (MediaQuery.of(context).size.width - 132).clamp(180.0, 320.0);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('角色'.tr),
        actions: [
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerRight,
            child: _isSearching
                ? Container(
                    width: searchWidth,
                    height: 40,
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(children: [
                      Icon(Icons.search,
                          size: 19,
                          color: colors.onSurface.withValues(alpha: 0.4)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          autofocus: true,
                          cursorColor: colors.primary,
                          style:
                              TextStyle(color: colors.onSurface, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: '搜索角色名称或别名'.tr,
                            hintStyle: TextStyle(
                                fontSize: 13,
                                color:
                                    colors.onSurface.withValues(alpha: 0.35)),
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            filled: false,
                          ),
                          onChanged: (value) =>
                              setState(() => _searchKeyword = value),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() {
                            _searchKeyword = '';
                            _isSearching = false;
                          });
                        },
                        child: Icon(Icons.close,
                            size: 17,
                            color: colors.onSurface.withValues(alpha: 0.45)),
                      ),
                    ]),
                  )
                : IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: '搜索'.tr,
                    onPressed: () => setState(() => _isSearching = true),
                  ),
          ),
          if (!_isSearching)
            IconButton(
              icon: const Icon(Icons.more_vert),
              tooltip: '显示方式'.tr,
              onPressed: _showLayoutSheet,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(colors),
    );
  }

  Widget _buildBody(ColorScheme colors) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: colors.primary));
    }
    if (_loadError) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_outlined,
              size: 42, color: colors.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 12),
          Text('加载失败，请重试'.tr, style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 12),
          TextButton(onPressed: _loadItems, child: Text('重试'.tr)),
        ]),
      );
    }
    if (_items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.theater_comedy_outlined,
                size: 40, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(height: 18),
          Text('暂无角色'.tr,
              style: TextStyle(
                  fontSize: 15,
                  color: colors.onSurface.withValues(alpha: 0.45))),
          const SizedBox(height: 6),
          Text('在影视、书籍或游戏详情中添加角色'.tr,
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.3))),
        ]),
      );
    }

    final filteredItems = _filteredItems;
    if (filteredItems.isEmpty) return _buildSearchEmptyState(colors);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _layoutStyle == 0
          ? _buildMasonry(colors, filteredItems)
          : _buildList(colors, filteredItems),
    );
  }

  Widget _buildSearchEmptyState(ColorScheme colors) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.search_off_rounded,
            size: 42, color: colors.onSurface.withValues(alpha: 0.25)),
        const SizedBox(height: 12),
        Text('未找到匹配的角色'.tr,
            style: TextStyle(color: colors.onSurfaceVariant)),
      ]),
    );
  }

  Widget _buildMasonry(
      ColorScheme colors, List<CharacterAppearance> items) {
    return LayoutBuilder(
      key: const ValueKey('masonry'),
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 4
            : constraints.maxWidth >= 520
                ? 3
                : 2;
        return MasonryGridView.count(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 24),
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          itemCount: items.length,
          itemBuilder: (_, index) => _buildGridCard(items[index], colors),
        );
      },
    );
  }

  Widget _buildList(ColorScheme colors, List<CharacterAppearance> items) {
    return ListView.separated(
      key: const ValueKey('list'),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 5),
      itemBuilder: (_, index) => _buildListCard(items[index], colors),
    );
  }

  Widget _buildGridCard(CharacterAppearance item, ColorScheme colors) {
    final description = item.description?.trim() ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () => _openDetail(item),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 1.3,
            child: _buildCharacterImage(item, colors),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                if (item.role?.isNotEmpty == true) ...[
                  const SizedBox(height: 3),
                  Text(item.role!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10.5, color: colors.onSurfaceVariant)),
                ],
                const SizedBox(height: 6),
                _buildSource(item, colors),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: colors.onSurface.withValues(alpha: 0.58))),
                ],
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildListCard(CharacterAppearance item, ColorScheme colors) {
    final description = item.description?.trim() ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () => _openDetail(item),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 58,
            height: 68,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _buildCharacterImage(item, colors),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                if (item.role?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(item.role!,
                      style: TextStyle(
                          fontSize: 10.5, color: colors.onSurfaceVariant)),
                ],
                const SizedBox(height: 5),
                _buildSource(item, colors),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          color: colors.onSurface.withValues(alpha: 0.56))),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right,
              size: 18, color: colors.onSurface.withValues(alpha: 0.22)),
        ]),
      ),
    );
  }

  Widget _buildSource(CharacterAppearance item, ColorScheme colors) {
    return Row(children: [
      Icon(_typeIcon(item.entityType),
          size: 13, color: colors.onSurfaceVariant),
      const SizedBox(width: 4),
      Expanded(
        child: Text('${_typeLabel(item.entityType)} · ${item.workTitle}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant)),
      ),
    ]);
  }

  Widget _buildCharacterImage(CharacterAppearance item, ColorScheme colors) {
    final path = item.imagePath;
    if (path != null && path.isNotEmpty) {
      return FadeInLocalImage(path: path, fit: BoxFit.cover);
    }
    return ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Text(
          item.name.isNotEmpty ? item.name.characters.first : '?',
          style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: colors.onSurface.withValues(alpha: 0.24)),
        ),
      ),
    );
  }
}
