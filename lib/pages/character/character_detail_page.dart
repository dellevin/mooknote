import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/fade_in_local_image.dart';
import 'character_form_page.dart';
import '../../services/search/search_document.dart';
import '../../services/search/search_tokenizer.dart';
import '../../models/data_models.dart';

/// 跨作品角色中心使用的统一角色记录。
class CharacterAppearance {
  final String entityType;
  final String entityId;
  final String workTitle;
  final String? workCoverPath;
  final dynamic character;

  const CharacterAppearance({
    required this.entityType,
    required this.entityId,
    required this.workTitle,
    this.workCoverPath,
    required this.character,
  });

  String get id => character.id as String;
  String get name => character.name as String;
  String? get role => character.role as String?;
  String? get description => character.description as String?;
  String? get imagePath => character.imagePath as String?;
  DateTime get updatedAt => character.updatedAt as DateTime;
}

/// 角色详情页。
///
/// [entityType] = 'movie' / 'book' / 'game'
/// [entityId] = 所属作品 ID
/// [character] = MovieCharacter / BookCharacter / GameCharacter
class CharacterDetailPage extends StatefulWidget {
  final String entityType;
  final String entityId;
  final dynamic character;
  final String workTitle;
  final List<CharacterAppearance> allAppearances;

  const CharacterDetailPage({
    super.key,
    required this.entityType,
    required this.entityId,
    required this.character,
    this.workTitle = '',
    this.allAppearances = const [],
  });

  @override
  State<CharacterDetailPage> createState() => _CharacterDetailPageState();
}

class _CharacterDetailPageState extends State<CharacterDetailPage> {
  late dynamic _character = widget.character;

  List<CharacterAppearance> _otherAppearances = [];
  bool _loadingOther = true;
  bool _otherError = false;
  int _otherToken = 0;
  late String _workTitle = widget.workTitle;

  @override
  void initState() {
    super.initState();
    final names = {for (final name in [(_character.name as String), ...(_character.aliases as List<String>)])
      SearchTokenizer.normalize(name)};
    _otherAppearances = widget.allAppearances.where((item) =>
        !(item.entityType == widget.entityType && item.entityId == widget.entityId) &&
        [item.name, ...(item.character.aliases as List<String>)].any((name) =>
            SearchTokenizer.normalize(name).isNotEmpty && names.contains(SearchTokenizer.normalize(name)))).toList();
    _loadOtherAppearances();
  }

  Future<void> _loadOtherAppearances() async {
    final token = ++_otherToken;
    setState(() { _loadingOther = true; _otherError = false; });
    try {
      final provider = context.read<AppProvider>();
      final hits = await provider.searchLibrary(_character.name as String,
          kinds: {'movieCharacter', 'bookCharacter', 'gameCharacter'},
          mode: SearchMode.sameCharacter, names: _character.aliases as List<String>);
      final parents = await provider.searchDocuments(kinds: {'movie', 'book', 'game'},
          keys: {'${widget.entityType}:${widget.entityId}',
            for (final hit in hits) '${hit.document.parentKind}:${hit.document.parentId}'});
      final byKey = {for (final parent in parents) parent.key: parent};
      final appearances = <CharacterAppearance>[];
      for (final hit in hits) {
        final doc = hit.document;
        if (doc.parentKind == widget.entityType && doc.parentId == widget.entityId) continue;
        final parent = byKey['${doc.parentKind}:${doc.parentId}'];
        if (parent == null) continue;
        final character = switch (doc.kind) {
          'movieCharacter' => MovieCharacter.fromJson(doc.data),
          'bookCharacter' => BookCharacter.fromJson(doc.data),
          _ => GameCharacter.fromJson(doc.data),
        };
        appearances.add(CharacterAppearance(entityType: doc.parentKind!, entityId: doc.parentId!,
            workTitle: parent.title, workCoverPath: (parent.data['poster_path'] ?? parent.data['cover_path']) as String?,
            character: character));
      }
      if (!mounted || token != _otherToken) return;
      setState(() {
        _otherAppearances = appearances;
        _workTitle = byKey['${widget.entityType}:${widget.entityId}']?.title ?? _workTitle;
      });
    } catch (_) {
      if (mounted && token == _otherToken) setState(() => _otherError = true);
    } finally {
      if (mounted && token == _otherToken) setState(() => _loadingOther = false);
    }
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

  Future<void> _edit() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CharacterFormPage(
          entityType: widget.entityType,
          entityId: widget.entityId,
          character: _character,
        ),
      ),
    );
    if (result != true || !mounted) return;

    final provider = context.read<AppProvider>();
    final List<dynamic> characters = switch (widget.entityType) {
      'movie' => await provider.getMovieCharacters(widget.entityId),
      'book' => await provider.getBookCharacters(widget.entityId),
      'game' => await provider.getGameCharacters(widget.entityId),
      _ => const [],
    };
    final updated = characters.where((c) => c.id == _character.id).firstOrNull;
    if (updated != null) {
      setState(() => _character = updated);
      _loadOtherAppearances();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = _character.name as String;
    final role = _character.role as String?;
    final aliases = _character.aliases as List<String>;
    final tags = _character.tags as List<String>;
    final description = _character.description as String?;
    final imagePath = _character.imagePath as String?;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(name),
        actions: [
          IconButton(
            onPressed: _edit,
            tooltip: '编辑'.tr,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: _buildAvatar(name, imagePath, colors)),
            const SizedBox(height: 16),
            Center(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            if (role != null && role.isNotEmpty) ...[
              const SizedBox(height: 6),
              Center(
                child: Text(
                  role,
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurface.withValues(alpha: 0.5),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (_workTitle.isNotEmpty) ...[
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_typeIcon(widget.entityType),
                        size: 14, color: colors.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Text('${_typeLabel(widget.entityType)} · $_workTitle',
                        style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant)),
                  ]),
                ),
              ),
            ],
            if (aliases.isNotEmpty || tags.isNotEmpty) ...[
              const SizedBox(height: 28),
              if (aliases.isNotEmpty)
                _buildInfoRow('别名'.tr, aliases.join('、'), colors),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 14),
                _buildTags(tags, colors),
              ],
            ],
            if (description != null && description.isNotEmpty) ...[
              const SizedBox(height: 28),
              Divider(height: 0.5, thickness: 0.5, color: colors.outline),
              const SizedBox(height: 20),
              _buildSectionTitle(
                  _workTitle.isEmpty
                      ? '简介'.tr
                      : '在《{title}》中的简介'
                          .trf({'title': _workTitle}),
                  colors),
              const SizedBox(height: 12),
              Text(
                description,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.7,
                  color: colors.onSurface,
                ),
              ),
            ],
            if (_loadingOther || _otherError || _otherAppearances.isNotEmpty) ...[
              const SizedBox(height: 32),
              Divider(height: 0.5, thickness: 0.5, color: colors.outline),
              const SizedBox(height: 20),
              _buildSectionTitle('同名角色的其他作品'.tr, colors),
              const SizedBox(height: 12),
              if (_loadingOther)
                const Center(child: SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)))
              else if (_otherError)
                TextButton(onPressed: _loadOtherAppearances,
                    child: Text('同名角色加载失败，点击重试'.tr)),
              for (final item in _otherAppearances)
                _buildAppearanceCard(item, colors),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAppearanceCard(
      CharacterAppearance item, ColorScheme colors) {
    final description = item.description?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CharacterDetailPage(
              entityType: item.entityType,
              entityId: item.entityId,
              character: item.character,
              workTitle: item.workTitle,
              allAppearances: widget.allAppearances,
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 52,
              height: 72,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: item.workCoverPath?.isNotEmpty == true
                    ? FadeInLocalImage(
                        path: item.workCoverPath!, fit: BoxFit.cover)
                    : ColoredBox(
                        color: colors.surfaceContainerHigh,
                        child: Icon(_typeIcon(item.entityType),
                            size: 22, color: colors.onSurfaceVariant),
                      ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.workTitle,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 3),
                  Row(children: [
                    Icon(_typeIcon(item.entityType),
                        size: 12, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(_typeLabel(item.entityType),
                        style: TextStyle(
                            fontSize: 11, color: colors.onSurfaceVariant)),
                  ]),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Text(description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: colors.onSurface.withValues(alpha: 0.62))),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                size: 18, color: colors.onSurface.withValues(alpha: 0.25)),
          ]),
        ),
      ),
    );
  }

  Widget _buildAvatar(String name, String? imagePath, ColorScheme colors) {
    final hasImage = imagePath != null && imagePath.isNotEmpty;
    return Container(
      width: 112,
      height: 112,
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
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ),
    );
  }

  Widget _buildInfoRow(String label, String value, ColorScheme colors) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style:
                TextStyle(fontSize: 14, height: 1.5, color: colors.onSurface),
          ),
        ),
      ],
    );
  }

  Widget _buildTags(List<String> tags, ColorScheme colors) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 56,
          child: Text(
            '标签'.tr,
            style: TextStyle(
              fontSize: 13,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tags
                .map(
                  (tag) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, ColorScheme colors) {
    return Row(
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
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }
}
