import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/fade_in_local_image.dart';
import 'character_form_page.dart';

/// 角色详情页。
///
/// [entityType] = 'movie' / 'book' / 'game'
/// [entityId] = 所属作品 ID
/// [character] = MovieCharacter / BookCharacter / GameCharacter
class CharacterDetailPage extends StatefulWidget {
  final String entityType;
  final String entityId;
  final dynamic character;

  const CharacterDetailPage({
    super.key,
    required this.entityType,
    required this.entityId,
    required this.character,
  });

  @override
  State<CharacterDetailPage> createState() => _CharacterDetailPageState();
}

class _CharacterDetailPageState extends State<CharacterDetailPage> {
  late dynamic _character = widget.character;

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
              _buildSectionTitle('简介'.tr, colors),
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
          ],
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
