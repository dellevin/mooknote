import 'package:flutter/material.dart';
import 'fade_in_local_image.dart';
import '../models/data_models.dart';
import '../l10n/app_strings.dart';
import '../utils/user_prefs.dart';

/// 详情页统一角色板块：显示数量或指定数量的角色预览，并提供角色列表入口。
/// 无角色时显示可点击的空状态。
class CharacterPreviewSection extends StatefulWidget {
  final List<dynamic> characters;
  final String workType;
  final void Function(dynamic character) onTap;
  final VoidCallback onOpenAll;
  final bool showTitle;
  final bool isOverlay;
  final String style;
  final int? previewCount;

  const CharacterPreviewSection({
    super.key,
    required this.characters,
    required this.workType,
    required this.onTap,
    required this.onOpenAll,
    this.showTitle = true,
    this.isOverlay = false,
    this.style = DetailPageModuleStyle.standard,
    this.previewCount,
  });

  @override
  State<CharacterPreviewSection> createState() =>
      _CharacterPreviewSectionState();
}

class _CharacterPreviewSectionState extends State<CharacterPreviewSection> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant CharacterPreviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewCount != widget.previewCount) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final titleColor = widget.isOverlay ? Colors.white : colors.onSurface;
    final subColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.6)
        : colors.onSurface.withValues(alpha: 0.6);
    final faintColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.4)
        : colors.onSurface.withValues(alpha: 0.4);
    final prefs = UserPrefs();
    final configuredCount = widget.previewCount;
    final showPreview = configuredCount != null ||
        prefs.detailCharacterShowPreview(widget.workType);
    final legacyCount = prefs.detailCharacterPreviewCount(widget.workType);
    final allowedCharacters = configuredCount == 0
        ? widget.characters
        : widget.characters.take(configuredCount ?? legacyCount).toList();
    final canExpand = configuredCount == 0 && allowedCharacters.length > 4;
    final visibleCharacters = canExpand && !_expanded
        ? allowedCharacters.take(4).toList()
        : allowedCharacters;
    final isHorizontal = widget.style != DetailPageModuleStyle.list &&
        widget.style != DetailPageModuleStyle.grid;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, widget.showTitle ? 20 : 12, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: widget.onOpenAll,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  if (widget.showTitle) ...[
                    Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                        color: titleColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '角色'.tr,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                  ],
                  if (widget.characters.isNotEmpty) ...[
                    if (widget.showTitle) const SizedBox(width: 8),
                    Text(
                      '共 {n} 个'.trf({'n': widget.characters.length}),
                      style: TextStyle(fontSize: 12, color: faintColor),
                    ),
                  ],
                  const Spacer(),
                  if (!widget.showTitle)
                    Text('查看全部'.tr,
                        style: TextStyle(fontSize: 12, color: subColor)),
                  Icon(Icons.chevron_right, size: 20, color: faintColor),
                ],
              ),
            ),
          ),
          if (widget.characters.isEmpty)
            InkWell(
              onTap: widget.onOpenAll,
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    '暂无角色'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: subColor),
                  ),
                ),
              ),
            )
          else if (showPreview) ...[
            SizedBox(
              height: !widget.showTitle
                  ? 12
                  : widget.style == DetailPageModuleStyle.list ||
                          widget.style == DetailPageModuleStyle.grid
                      ? 16
                      : 20,
            ),
            _buildPreview(
              visibleCharacters,
              trailing: isHorizontal && canExpand
                  ? _buildExpandTextButton(
                      allowedCharacters.length - 4,
                      vertical: true,
                    )
                  : null,
            ),
            if (canExpand && !isHorizontal)
              _buildExpandButton(allowedCharacters.length - 4),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(
    List<dynamic> visibleCharacters, {
    Widget? trailing,
  }) {
    if (widget.style == DetailPageModuleStyle.list) {
      return Column(
        children: [
          for (final character in visibleCharacters)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildCard(character),
            ),
        ],
      );
    }

    if (widget.style == DetailPageModuleStyle.grid) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final character in visibleCharacters)
                SizedBox(width: width, child: _buildCard(character)),
            ],
          );
        },
      );
    }

    final double height = switch (widget.style) {
      DetailPageModuleStyle.minimal => 108,
      DetailPageModuleStyle.douban => 176,
      _ => 132,
    };
    final double itemWidth = switch (widget.style) {
      DetailPageModuleStyle.minimal => 76,
      DetailPageModuleStyle.douban => 122,
      _ => 220,
    };

    return ShaderMask(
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
      child: SizedBox(
        height: height,
        child: ListView.separated(
          key: const ValueKey('movie-characters-horizontal-scroll'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: visibleCharacters.length + (trailing == null ? 0 : 1),
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            if (index == visibleCharacters.length) {
              return Center(child: trailing);
            }
            return SizedBox(
              width: itemWidth,
              child: _buildCard(visibleCharacters[index]),
            );
          },
        ),
      ),
    );
  }

  Widget _buildExpandButton(int remainingCount) {
    return Align(
      alignment: Alignment.centerRight,
      child: _buildExpandTextButton(remainingCount),
    );
  }

  Widget _buildExpandTextButton(
    int remainingCount, {
    bool vertical = false,
  }) {
    final label = (_expanded ? '收起' : '展开剩余 {n} 个').trf({
      'n': remainingCount,
    });
    return TextButton(
      key: const ValueKey('movie-characters-expand'),
      onPressed: () => setState(() => _expanded = !_expanded),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: const Size(32, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: vertical
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final character in label.replaceAll(' ', '').characters)
                  Text(
                    character,
                    style: const TextStyle(fontSize: 11, height: 1.15),
                  ),
              ],
            )
          : Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _buildCard(dynamic character) {
    return _CharacterCard(
      character: character,
      onTap: () => widget.onTap(character),
      isOverlay: widget.isOverlay,
      style: widget.style,
    );
  }
}

class _CharacterCard extends StatelessWidget {
  final dynamic character;
  final VoidCallback onTap;
  final bool isOverlay;
  final String style;

  const _CharacterCard({
    required this.character,
    required this.onTap,
    required this.isOverlay,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = character.name as String;
    final role = character.role as String?;
    final aliases = character.aliases as List<String>;
    final tags = character.tags as List<String>;
    final description = character.description as String?;
    final imagePath = character.imagePath as String?;

    final cardColor = isOverlay
        ? Colors.white.withValues(alpha: 0.08)
        : colors.surfaceContainerHigh;
    final borderColor = isOverlay
        ? Colors.white.withValues(alpha: 0.12)
        : colors.outlineVariant;
    final primaryText = isOverlay ? Colors.white : colors.onSurface;
    final secondaryText = isOverlay
        ? Colors.white.withValues(alpha: 0.5)
        : colors.onSurface.withValues(alpha: 0.4);
    final tagText = isOverlay
        ? Colors.white.withValues(alpha: 0.7)
        : colors.onSurface.withValues(alpha: 0.6);
    final avatarBg = isOverlay
        ? Colors.white.withValues(alpha: 0.1)
        : colors.surfaceContainerHighest;

    if (style == DetailPageModuleStyle.minimal) {
      return GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            _buildAvatar(54, avatarBg, secondaryText),
            const SizedBox(height: 8),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: primaryText,
              ),
            ),
            if (role != null && role.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                role,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: secondaryText),
              ),
            ],
          ],
        ),
      );
    }

    if (style == DetailPageModuleStyle.douban) {
      return GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            color: cardColor,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imagePath != null && imagePath.isNotEmpty)
                  FadeInLocalImage(path: imagePath, fit: BoxFit.cover)
                else
                  Center(
                    child: Text(
                      name.isNotEmpty ? name.characters.first : '?',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                        color: secondaryText,
                      ),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                      stops: [0.42, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      if (role != null && role.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (style == DetailPageModuleStyle.grid) {
      final details = [...tags, ...aliases].join(' | ');
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(40, avatarBg, secondaryText),
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: primaryText,
                ),
              ),
              if (role != null && role.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: secondaryText),
                ),
              ],
              if (details.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: tagText),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: style == DetailPageModuleStyle.standard ? 220 : double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 第一行：头像 + 名称 + 角色定位
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: avatarBg,
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imagePath != null && imagePath.isNotEmpty
                      ? FadeInLocalImage(path: imagePath, fit: BoxFit.cover)
                      : Center(
                          child: Text(
                            name.isNotEmpty ? name.characters.first : '?',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: secondaryText,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: primaryText,
                        ),
                      ),
                      if (role != null && role.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 11, color: secondaryText),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            // 第二行：标签用 | 分割
            if (tags.isNotEmpty || aliases.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  [...tags, ...aliases].join(' | '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: tagText, height: 1.3),
                ),
              ),
            // 第三行：简介，最多两行
            if (description != null && description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11, color: secondaryText, height: 1.35),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(
    double size,
    Color avatarBg,
    Color secondaryText,
  ) {
    final name = character.name as String;
    final imagePath = character.imagePath as String?;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: avatarBg, shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      child: imagePath != null && imagePath.isNotEmpty
          ? FadeInLocalImage(path: imagePath, fit: BoxFit.cover)
          : Center(
              child: Text(
                name.isNotEmpty ? name.characters.first : '?',
                style: TextStyle(
                  fontSize: size * 0.38,
                  fontWeight: FontWeight.w600,
                  color: secondaryText,
                ),
              ),
            ),
    );
  }
}
