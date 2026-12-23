import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/data_models.dart';
import '../providers/app_provider.dart';
import 'fade_in_local_image.dart';
import 'person_avatar.dart';
import 'person_info_sheet.dart';
import '../l10n/app_strings.dart';

/// 作品详情页使用的"关联人物"区块
/// 根据 workType + workId 加载关联的 Person 列表并展示
class WorkPeopleSection extends StatefulWidget {
  final String workId;
  final String workType; // 'movie' / 'book' / 'game'
  final bool showTitle;
  final bool isOverlay; // 叠层模式（深色毛玻璃背景）下用白色文字
  final String style;
  final int? previewCount;

  const WorkPeopleSection({
    super.key,
    required this.workId,
    required this.workType,
    this.showTitle = true,
    this.isOverlay = false,
    this.style = DetailPageModuleStyle.standard,
    this.previewCount,
  });

  @override
  State<WorkPeopleSection> createState() => _WorkPeopleSectionState();
}

class _WorkPeopleSectionState extends State<WorkPeopleSection> {
  List<_PersonRole> _items = [];
  bool _loading = true;
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant WorkPeopleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewCount != widget.previewCount) {
      _expanded = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = context.read<AppProvider>();
    // 确保 people 已加载，否则 person 查找全部失败
    if (provider.people.isEmpty) {
      await provider.loadPeople();
    }
    final people = provider.people;

    // 按 personId 聚合：同一个人可能有多条关联（导演/编剧/演员等）
    final Map<String, _PersonRole> byPerson = {};
    void addRelation(dynamic r, {bool withCharacter = false}) {
      final personId = r.personId as String;
      final roleType = r.roleType as String;
      final person = people.where((p) => p.id == personId).firstOrNull;
      if (person == null) return;
      final existing = byPerson[personId];
      if (withCharacter) {
        final c = r.characterName as String?;
        if (c != null && c.isNotEmpty) {
          existing?.characters.putIfAbsent(roleType, () => []).add(c);
        }
      }
      if (existing != null) {
        existing.roleTypes.add(roleType);
        return;
      }
      final characters = <String, List<String>>{};
      if (withCharacter) {
        final c = r.characterName as String?;
        if (c != null && c.isNotEmpty) {
          characters[roleType] = [c];
        }
      }
      byPerson[personId] = _PersonRole(
        person: person,
        roleTypes: [roleType],
        characters: characters,
      );
    }

    switch (widget.workType) {
      case 'movie':
        final rels = await provider.getMoviePeople(widget.workId);
        for (final r in rels) {
          addRelation(r, withCharacter: true);
        }
        break;
      case 'book':
        final rels = await provider.getBookPeople(widget.workId);
        for (final r in rels) {
          addRelation(r);
        }
        break;
      case 'game':
        final rels = await provider.getGamePeople(widget.workId);
        for (final r in rels) {
          addRelation(r);
        }
        break;
    }

    // 按角色权重排序：导演/编剧/作者等优先，纯演员最后
    // 每个人取其所有角色中的最小权重（最高优先级）作为排序依据
    final items = byPerson.values.toList()
      ..sort((a, b) {
        final aWeight = a.roleTypes.map(_roleWeight).reduce(min);
        final bWeight = b.roleTypes.map(_roleWeight).reduce(min);
        return aWeight.compareTo(bWeight);
      });
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  String _roleLabel(String roleType) {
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

  /// 角色排序权重：演员/配音放最后
  int _roleWeight(String roleType) {
    return switch (roleType) {
      'director' => 0,
      'writer' => 1,
      'author' => 2,
      'translator' => 3,
      'developer' => 4,
      'actor' => 99,
      'voiceActor' => 99,
      _ => 50,
    };
  }

  /// 拼接角色描述：
  /// 「导演 / 编剧」
  /// 「导演 / 演员 饰 唐僧 / 演员 饰 孙悟空」
  String _buildRoleText(_PersonRole item) {
    final parts = <String>[];
    final perfRoleTypes = ['actor', 'voiceActor'];
    // 非演员/配音角色：去重后按权重排序
    final nonPerf = item.roleTypes
        .where((r) => !perfRoleTypes.contains(r))
        .toSet()
        .toList()
      ..sort((a, b) => _roleWeight(a).compareTo(_roleWeight(b)));
    parts.addAll(nonPerf.map((r) => _roleLabel(r).tr));

    // 演员/配音角色：每个饰演角色名单独成段
    for (final roleType in perfRoleTypes) {
      if (!item.roleTypes.contains(roleType)) continue;
      final label = _roleLabel(roleType);
      final names = item.characters[roleType] ?? const [];
      if (names.isEmpty) {
        parts.add(label.tr);
      } else {
        for (final c in names) {
          parts.add('{label} 饰 {name}'.trf({'label': label.tr, 'name': c}));
        }
      }
    }
    return parts.join(' / ');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;
    final primaryColor = widget.isOverlay ? Colors.white : colors.onSurface;
    final secondaryColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.5)
        : colors.onSurface.withValues(alpha: 0.4);
    final allMode = widget.previewCount == null || widget.previewCount == 0;
    final allowedItems =
        allMode ? _items : _items.take(widget.previewCount!).toList();
    final canExpand = allMode && _items.length > 4;
    final visibleItems =
        canExpand && !_expanded ? allowedItems.take(4).toList() : allowedItems;
    final isHorizontal = widget.style == DetailPageModuleStyle.standard ||
        widget.style == DetailPageModuleStyle.douban ||
        widget.style == DetailPageModuleStyle.personPoster;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, widget.showTitle ? 20 : 12, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showTitle) ...[
            Row(
              children: [
                Container(
                  width: 4,
                  height: 16,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '人物'.tr,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          if (_items.isEmpty)
            SizedBox(
              width: double.infinity,
              child: Text(
                '暂无人物'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: secondaryColor),
              ),
            )
          else ...[
            _buildPeopleContent(
              primaryColor,
              secondaryColor,
              visibleItems,
              trailing: isHorizontal && canExpand
                  ? _buildExpandTextButton(
                      _items.length - 4,
                      vertical: true,
                    )
                  : null,
            ),
            if (canExpand && !isHorizontal)
              _buildExpandButton(_items.length - 4),
          ],
        ],
      ),
    );
  }

  Widget _buildPeopleContent(
    Color primaryColor,
    Color secondaryColor,
    List<_PersonRole> items, {
    Widget? trailing,
  }) {
    if (widget.style == DetailPageModuleStyle.minimal) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in items)
            GestureDetector(
              onTap: () => PersonInfoSheet.show(context, item.person),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: item.person.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: primaryColor,
                          ),
                        ),
                        TextSpan(
                          text: '  ${_buildRoleText(item)}',
                          style: TextStyle(fontSize: 10, color: secondaryColor),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    if (widget.style == DetailPageModuleStyle.list) {
      return Column(
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildPersonCard(
                item,
                primaryColor,
                secondaryColor,
                grid: false,
              ),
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
              for (final item in items)
                SizedBox(
                  width: width,
                  child: _buildPersonCard(
                    item,
                    primaryColor,
                    secondaryColor,
                    grid: true,
                  ),
                ),
            ],
          );
        },
      );
    }

    if (widget.style == DetailPageModuleStyle.personPoster) {
      return SizedBox(
        height: 176,
        child: ListView.separated(
          key: const ValueKey('work-people-poster-scroll'),
          scrollDirection: Axis.horizontal,
          itemCount: items.length + (trailing == null ? 0 : 1),
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            if (index == items.length) {
              return Center(child: trailing);
            }
            return SizedBox(
              width: 122,
              child: _buildPersonPoster(
                items[index],
                secondaryColor,
              ),
            );
          },
        ),
      );
    }

    if (widget.style == DetailPageModuleStyle.douban) {
      return SizedBox(
        height: 108,
        child: ListView.separated(
          key: const ValueKey('movie-people-horizontal-scroll'),
          scrollDirection: Axis.horizontal,
          itemCount: items.length + (trailing == null ? 0 : 1),
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            if (index == items.length) {
              return Center(child: trailing);
            }
            return SizedBox(
              width: 204,
              child: _buildPersonCard(
                items[index],
                primaryColor,
                secondaryColor,
                grid: false,
              ),
            );
          },
        ),
      );
    }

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
      child: SingleChildScrollView(
        key: const ValueKey('movie-people-horizontal-scroll'),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++)
              Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 16),
                child: _buildPersonChip(
                  items[index],
                  primaryColor,
                  secondaryColor,
                ),
              ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: trailing,
              ),
          ],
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
      key: const ValueKey('movie-people-expand'),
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

  Widget _buildPersonPoster(
    _PersonRole item,
    Color secondaryColor,
  ) {
    final colors = Theme.of(context).colorScheme;
    final person = item.person;
    final photoPath = person.photoPath;
    final role = _buildRoleText(item);
    final cardColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.08)
        : colors.surfaceContainerHigh;

    return GestureDetector(
      key: ValueKey('work-person-poster-${person.id}'),
      onTap: () => PersonInfoSheet.show(context, person),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: cardColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (photoPath != null && photoPath.isNotEmpty)
                FadeInLocalImage(path: photoPath, fit: BoxFit.cover)
              else
                Center(
                  child: Text(
                    person.name.isNotEmpty ? person.name.characters.first : '?',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w600,
                      color: secondaryColor,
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
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    if (role.isNotEmpty) ...[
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

  Widget _buildPersonCard(
    _PersonRole item,
    Color primaryColor,
    Color secondaryColor, {
    required bool grid,
  }) {
    final colors = Theme.of(context).colorScheme;
    final person = item.person;
    final cardColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.08)
        : colors.surfaceContainerLow;
    final borderColor = widget.isOverlay
        ? Colors.white.withValues(alpha: 0.12)
        : colors.outlineVariant.withValues(alpha: 0.55);
    final name = Text(
      person.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: grid ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: primaryColor,
      ),
    );
    final role = Text(
      _buildRoleText(item),
      maxLines: grid ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      textAlign: grid ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        fontSize: 11,
        height: 1.35,
        color: secondaryColor,
      ),
    );

    return GestureDetector(
      onTap: () => PersonInfoSheet.show(context, person),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 0.6),
        ),
        child: grid
            ? Column(
                children: [
                  PersonAvatar(
                    photoPath: person.photoPath,
                    name: person.name,
                    size: 46,
                    fontSize: 18,
                  ),
                  const SizedBox(height: 8),
                  name,
                  const SizedBox(height: 4),
                  role,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonAvatar(
                    photoPath: person.photoPath,
                    name: person.name,
                    size: 46,
                    fontSize: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        name,
                        const SizedBox(height: 5),
                        role,
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildPersonChip(
      _PersonRole item, Color primaryColor, Color secondaryColor) {
    final person = item.person;
    return GestureDetector(
      onTap: () => PersonInfoSheet.show(context, person),
      child: SizedBox(
        width: 84,
        child: Column(
          children: [
            PersonAvatar(
              photoPath: person.photoPath,
              name: person.name,
              size: 60,
              fontSize: 24,
            ),
            const SizedBox(height: 8),
            Text(
              person.name,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: primaryColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              _buildRoleText(item),
              style: TextStyle(
                fontSize: 10,
                color: secondaryColor,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonRole {
  final Person person;
  final List<String> roleTypes;
  final Map<String, List<String>>
      characters; // roleType → 角色名列表（actor/voiceActor）

  _PersonRole({
    required this.person,
    required this.roleTypes,
    required this.characters,
  });
}
