import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../providers/app_provider.dart';
import '../utils/person_name_matcher.dart';
import '../utils/toast_util.dart';
import 'app_overlay.dart';
import 'person_avatar.dart';
import 'person_info_sheet.dart';

/// 详情页中属于人物的元数据字段。
bool isPersonMetadataLabel(String label) => const {
      '导演',
      '编剧',
      '主演',
      '演员',
      '配音',
      '作者',
      '译者',
      '开发者',
    }.contains(label);

/// 将一段由常见分隔符拼接的人物名称拆成可单独点击的文本。
List<String> splitPersonNames(String value) => value
    .split(RegExp(r'[、，,]'))
    .map((name) => name.trim())
    .where((name) => name.isNotEmpty)
    .toList();

/// 人物名称文本；点击任意姓名后查找本地人物并打开快捷面板。
class PersonNamesText extends StatefulWidget {
  final List<String> names;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final String separator;

  const PersonNamesText({
    super.key,
    required this.names,
    this.style,
    this.maxLines,
    this.overflow,
    this.separator = '，',
  });

  factory PersonNamesText.value(
    String value, {
    TextStyle? style,
    int? maxLines,
    TextOverflow? overflow,
    String separator = '，',
  }) {
    return PersonNamesText(
      names: splitPersonNames(value),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      separator: separator,
    );
  }

  @override
  State<PersonNamesText> createState() => _PersonNamesTextState();
}

class _PersonNamesTextState extends State<PersonNamesText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _rebuildRecognizers();
  }

  @override
  void didUpdateWidget(covariant PersonNamesText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeRecognizers();
    _rebuildRecognizers();
  }

  void _rebuildRecognizers() {
    for (final name in widget.names) {
      _recognizers.add(TapGestureRecognizer()
        ..onTap = () => PersonNameLookup.open(context, name));
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <InlineSpan>[];
    for (var i = 0; i < widget.names.length; i++) {
      children.add(TextSpan(
        text: widget.names[i],
        recognizer: _recognizers[i],
        mouseCursor: SystemMouseCursors.click,
      ));
      if (i < widget.names.length - 1) {
        children.add(TextSpan(text: widget.separator));
      }
    }
    return Text.rich(
      TextSpan(children: children),
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}

/// 按作品中保存的姓名查找人物：精确匹配优先，模糊匹配兜底。
class PersonNameLookup {
  static Future<void> open(BuildContext context, String name) async {
    final keyword = name.trim();
    if (keyword.isEmpty) return;
    final provider = context.read<AppProvider>();
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry loadingEntry;
    loadingEntry = OverlayEntry(
      builder: (_) => const Stack(
        children: [
          ModalBarrier(color: Colors.black26, dismissible: false),
          Center(child: CircularProgressIndicator()),
        ],
      ),
    );
    overlay.insert(loadingEntry);
    var loadingVisible = true;
    void dismissLoading() {
      if (!loadingVisible) return;
      loadingEntry.remove();
      loadingVisible = false;
    }

    try {
      await provider.ensurePeopleLoaded();
      final results = await provider.searchPeople(keyword);
      final exact = findPeopleByAnyName(results, [keyword]);
      final matches = exact.isNotEmpty ? exact : results;
      if (!context.mounted) return;
      dismissLoading();

      if (matches.isEmpty) {
        ToastUtil.show(context, '未找到匹配的人物'.tr);
        return;
      }

      Person? person;
      if (matches.length == 1) {
        person = matches.single;
      } else {
        person = await _showCandidatePicker(context, keyword, matches);
      }
      if (person != null && context.mounted) {
        await PersonInfoSheet.show(context, person);
      }
    } catch (_) {
      if (context.mounted) {
        ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
    } finally {
      dismissLoading();
    }
  }

  static Future<Person?> _showCandidatePicker(
    BuildContext context,
    String keyword,
    List<Person> people,
  ) {
    final colors = Theme.of(context).colorScheme;
    return appModalBottomSheet<Person>(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('选择人物'.tr,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        )),
                    const SizedBox(height: 3),
                    Text(keyword,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface.withValues(alpha: 0.45),
                        )),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: people.length,
                  itemBuilder: (_, index) {
                    final person = people[index];
                    final subtitle = [
                      if (person.occupation.isNotEmpty)
                        person.occupation.join(' / '),
                      if (person.alternateNames.isNotEmpty)
                        person.alternateNames.take(2).join(' / '),
                      if (person.birthPlace?.isNotEmpty ?? false)
                        person.birthPlace!,
                    ].join(' · ');
                    return ListTile(
                      leading: PersonAvatar(
                        photoPath: person.photoPath,
                        name: person.name,
                        size: 42,
                        fontSize: 17,
                      ),
                      title: Text(person.name),
                      subtitle: subtitle.isEmpty
                          ? null
                          : Text(subtitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Icon(Icons.chevron_right,
                          color: colors.onSurface.withValues(alpha: 0.25)),
                      onTap: () => Navigator.pop(sheetContext, person),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
