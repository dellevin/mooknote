import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import 'package:provider/provider.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../l10n/app_strings.dart';
import '../../utils/toast_util.dart';
import '../../widgets/fade_in_local_image.dart';
import 'character_detail_page.dart';
import 'character_form_page.dart';
import 'character_copy_page.dart';
import '../../widgets/app_overlay.dart';

/// 影视角色列表页
class MovieCharactersPage extends StatefulWidget {
  final Movie movie;
  const MovieCharactersPage({super.key, required this.movie});

  @override
  State<MovieCharactersPage> createState() => _MovieCharactersPageState();
}

class _MovieCharactersPageState extends State<MovieCharactersPage> {
  List<MovieCharacter> _characters = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    setState(() => _isLoading = true);
    final list = await context.read<AppProvider>().getMovieCharacters(widget.movie.id);
    if (!mounted) return;
    setState(() {
      _characters = list;
      _isLoading = false;
    });
  }

  Future<void> _openForm([MovieCharacter? c]) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterFormPage(
          entityType: 'movie',
          entityId: widget.movie.id,
          character: c,
        ),
      ),
    );
    if (result == true) _loadCharacters();
  }

  Future<void> _openDetails(MovieCharacter c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterDetailPage(
          entityType: 'movie',
          entityId: widget.movie.id,
          character: c,
        ),
      ),
    );
    if (mounted) _loadCharacters();
  }

  Future<void> _delete(MovieCharacter c) async {
    await context.read<AppProvider>().deleteMovieCharacter(c.id);
    _loadCharacters();
    if (mounted) ToastUtil.show(context, '已删除'.tr);
  }

  @override
  Widget build(BuildContext context) {
    return _CharacterListScaffold(
      title: '角色'.tr,
      isLoading: _isLoading,
      characters: _characters,
      onAdd: () => _showCharacterAddOptions(
        context,
        entityType: 'movie',
        entityId: widget.movie.id,
        workTitle: widget.movie.title,
        onManualAdd: () => _openForm(),
        onCopied: _loadCharacters,
      ),
      onTap: (c) => _openDetails(c),
      onDelete: (c) => _delete(c),
    );
  }
}

/// 书籍角色列表页
class BookCharactersPage extends StatefulWidget {
  final Book book;
  const BookCharactersPage({super.key, required this.book});

  @override
  State<BookCharactersPage> createState() => _BookCharactersPageState();
}

class _BookCharactersPageState extends State<BookCharactersPage> {
  List<BookCharacter> _characters = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    setState(() => _isLoading = true);
    final list = await context.read<AppProvider>().getBookCharacters(widget.book.id);
    if (!mounted) return;
    setState(() {
      _characters = list;
      _isLoading = false;
    });
  }

  Future<void> _openForm([BookCharacter? c]) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterFormPage(
          entityType: 'book',
          entityId: widget.book.id,
          character: c,
        ),
      ),
    );
    if (result == true) _loadCharacters();
  }

  Future<void> _openDetails(BookCharacter c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterDetailPage(
          entityType: 'book',
          entityId: widget.book.id,
          character: c,
        ),
      ),
    );
    if (mounted) _loadCharacters();
  }

  Future<void> _delete(BookCharacter c) async {
    await context.read<AppProvider>().deleteBookCharacter(c.id);
    _loadCharacters();
    if (mounted) ToastUtil.show(context, '已删除'.tr);
  }

  @override
  Widget build(BuildContext context) {
    return _CharacterListScaffold(
      title: '角色'.tr,
      isLoading: _isLoading,
      characters: _characters,
      onAdd: () => _showCharacterAddOptions(
        context,
        entityType: 'book',
        entityId: widget.book.id,
        workTitle: widget.book.title,
        onManualAdd: () => _openForm(),
        onCopied: _loadCharacters,
      ),
      onTap: (c) => _openDetails(c),
      onDelete: (c) => _delete(c),
    );
  }
}

/// 游戏角色列表页
class GameCharactersPage extends StatefulWidget {
  final Game game;
  const GameCharactersPage({super.key, required this.game});

  @override
  State<GameCharactersPage> createState() => _GameCharactersPageState();
}

class _GameCharactersPageState extends State<GameCharactersPage> {
  List<GameCharacter> _characters = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    setState(() => _isLoading = true);
    final list = await context.read<AppProvider>().getGameCharacters(widget.game.id);
    if (!mounted) return;
    setState(() {
      _characters = list;
      _isLoading = false;
    });
  }

  Future<void> _openForm([GameCharacter? c]) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterFormPage(
          entityType: 'game',
          entityId: widget.game.id,
          character: c,
        ),
      ),
    );
    if (result == true) _loadCharacters();
  }

  Future<void> _openDetails(GameCharacter c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterDetailPage(
          entityType: 'game',
          entityId: widget.game.id,
          character: c,
        ),
      ),
    );
    if (mounted) _loadCharacters();
  }

  Future<void> _delete(GameCharacter c) async {
    await context.read<AppProvider>().deleteGameCharacter(c.id);
    _loadCharacters();
    if (mounted) ToastUtil.show(context, '已删除'.tr);
  }

  @override
  Widget build(BuildContext context) {
    return _CharacterListScaffold(
      title: '角色'.tr,
      isLoading: _isLoading,
      characters: _characters,
      onAdd: () => _showCharacterAddOptions(
        context,
        entityType: 'game',
        entityId: widget.game.id,
        workTitle: widget.game.title,
        onManualAdd: () => _openForm(),
        onCopied: _loadCharacters,
      ),
      onTap: (c) => _openDetails(c),
      onDelete: (c) => _delete(c),
    );
  }
}

Future<void> _showCharacterAddOptions(
  BuildContext context, {
  required String entityType,
  required String entityId,
  required String workTitle,
  required VoidCallback onManualAdd,
  required Future<void> Function() onCopied,
}) async {
  final colors = Theme.of(context).colorScheme;
  final copy = await appModalBottomSheet<bool>(
    context: context,
    backgroundColor: colors.surface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final colors = Theme.of(ctx).colorScheme;
      Widget option({
        required IconData icon,
        required String title,
        required String subtitle,
        required bool copy,
      }) {
        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          horizontalTitleGap: 10,
          minLeadingWidth: 32,
          dense: false,
          leading: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: colors.onSurface),
          ),
          title: Text(title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
              )),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurface.withValues(alpha: 0.45),
                  height: 1.4,
                )),
          ),
          trailing: Icon(Icons.chevron_right,
              size: 16, color: colors.onSurface.withValues(alpha: 0.25)),
          onTap: () => Navigator.pop(ctx, copy),
        );
      }

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 2, bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text('添加角色'.tr,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ))),
                      IconButton(
                        tooltip: '关闭'.tr,
                        icon: Icon(Icons.close,
                            size: 18,
                            color: colors.onSurface.withValues(alpha: 0.45)),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                Material(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      option(
                        icon: Icons.person_add_outlined,
                        title: '手动添加'.tr,
                        subtitle: '填写角色名称、定位和简介'.tr,
                        copy: false,
                      ),
                      Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 54,
                        color: colors.outlineVariant.withValues(alpha: 0.3),
                      ),
                      option(
                        icon: Icons.copy_outlined,
                        title: '从其他作品复制角色'.tr,
                        subtitle: '新建独立角色，图片也会复制'.tr,
                        copy: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  if (copy == null || !context.mounted) return;
  if (!copy) {
    onManualAdd();
    return;
  }
  final result = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
        builder: (_) => CharacterCopyPage(
              entityType: entityType,
              entityId: entityId,
              workTitle: workTitle,
            )),
  );
  if (result == true && context.mounted) {
    await onCopied();
    if (context.mounted) ToastUtil.show(context, '添加成功'.tr);
  }
}

/// 通用角色列表 UI（接收 dynamic 角色列表，访问 .name/.aliases/.tags/.imagePath/.description）
class _CharacterListScaffold extends StatelessWidget {
  final String title;
  final bool isLoading;
  final List<dynamic> characters;
  final VoidCallback onAdd;
  final void Function(dynamic) onTap;
  final Future<void> Function(dynamic) onDelete;

  const _CharacterListScaffold({
    required this.title,
    required this.isLoading,
    required this.characters,
    required this.onAdd,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(leading: const AppBackButton(), title: Text(title)),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        onPressed: onAdd,
        child: const Icon(Icons.add),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : characters.isEmpty
              ? _buildEmpty(colors)
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: characters.length,
                  separatorBuilder: (_, __) => Divider(height: 1, thickness: 0.5, color: colors.outlineVariant),
                  itemBuilder: (context, index) {
                    final c = characters[index];
                    return _CharacterTile(
                      name: c.name as String,
                      aliases: c.aliases as List<String>,
                      tags: c.tags as List<String>,
                      description: c.description as String?,
                      imagePath: c.imagePath as String?,
                      onTap: () => onTap(c),
                      onDelete: () => onDelete(c),
                    );
                  },
                ),
    );
  }

  Widget _buildEmpty(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.people_outline, size: 40, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(height: 20),
          Text('暂无角色'.tr, style: TextStyle(fontSize: 16, color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 8),
          Text('点击右下角 + 添加角色'.tr, style: TextStyle(fontSize: 13, color: colors.onSurface.withValues(alpha: 0.3))),
        ],
      ),
    );
  }
}

class _CharacterTile extends StatelessWidget {
  final String name;
  final List<String> aliases;
  final List<String> tags;
  final String? description;
  final String? imagePath;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _CharacterTile({
    required this.name,
    required this.aliases,
    required this.tags,
    required this.description,
    required this.imagePath,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      onLongPress: () => _showDeleteDialog(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: _buildAvatar(colors),
      title: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (aliases.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(aliases.join('、'),
                  style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
            ),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: tags.map((t) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(t, style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.6))),
                )).toList(),
              ),
            ),
          if (description != null && description!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4), height: 1.4)),
            ),
        ],
      ),
      trailing: Icon(Icons.chevron_right, size: 18, color: colors.onSurface.withValues(alpha: 0.25)),
    );
  }

  Widget _buildAvatar(ColorScheme colors) {
    final hasImage = imagePath != null && imagePath!.isNotEmpty;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasImage
          ? FadeInLocalImage(path: imagePath, fit: BoxFit.cover)
          : Center(
              child: Text(
                name.isNotEmpty ? name.characters.first : '?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: colors.onSurface.withValues(alpha: 0.5)),
              ),
            ),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: colors.onSurface)),
        content: Text('确定要删除"{name}"吗？'.trf({'name': name}),
            style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6), height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消'.tr, style: TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              onDelete();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
