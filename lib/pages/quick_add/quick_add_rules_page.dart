import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../services/quick_add_local_rule_store.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/local_rule_code_editor.dart';

class QuickAddRulesPage extends StatefulWidget {
  const QuickAddRulesPage({super.key});

  @override
  State<QuickAddRulesPage> createState() => _QuickAddRulesPageState();
}

class _QuickAddRulesPageState extends State<QuickAddRulesPage> {
  final _store = QuickAddLocalRuleStore();
  List<QuickAddLocalRule> _rules = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() => _rules = _store.getAll());
  }

  Future<void> _editRule([QuickAddLocalRule? rule]) async {
    final saved = await Navigator.of(context).push(
      SlideUpPageRoute(page: QuickAddRuleEditorPage(rule: rule)),
    );
    if (saved == true && mounted) {
      _reload();
      ToastUtil.show(context, '规则已保存'.tr);
    }
  }

  Future<void> _deleteRule(QuickAddLocalRule rule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除本地规则'.tr),
        content: Text('确定删除规则“{name}”吗？'.trf({'name': rule.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除'.tr),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _store.delete(rule.id);
      if (mounted) _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('本地解析规则'.tr),
        actions: [
          IconButton(
            onPressed: _editRule,
            icon: const Icon(Icons.add),
            tooltip: '新增规则'.tr,
          ),
        ],
      ),
      body: _rules.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.rule_folder_outlined,
                      size: 42, color: colors.onSurfaceVariant),
                  const SizedBox(height: 12),
                  Text('还没有自定义规则'.tr,
                      style: TextStyle(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.onPrimary,
                    ),
                    onPressed: _editRule,
                    icon: const Icon(Icons.add),
                    label: Text('新增规则'.tr),
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _rules.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, index) {
                final rule = _rules[index];
                return ListTile(
                  leading: Icon(Icons.javascript, color: colors.primary),
                  title: Text(rule.name),
                  subtitle: Text('JavaScript 解析规则'.tr),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'edit') _editRule(rule);
                      if (action == 'delete') _deleteRule(rule);
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(value: 'edit', child: Text('编辑'.tr)),
                      PopupMenuItem(value: 'delete', child: Text('删除'.tr)),
                    ],
                  ),
                  onTap: () => _editRule(rule),
                );
              },
            ),
      floatingActionButton: _rules.isEmpty
          ? null
          : FloatingActionButton.extended(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              onPressed: _editRule,
              icon: const Icon(Icons.add),
              label: Text('新增规则'.tr),
            ),
    );
  }
}

class QuickAddRuleEditorPage extends StatefulWidget {
  const QuickAddRuleEditorPage({super.key, this.rule});

  final QuickAddLocalRule? rule;

  @override
  State<QuickAddRuleEditorPage> createState() => _QuickAddRuleEditorPageState();
}

class _QuickAddRuleEditorPageState extends State<QuickAddRuleEditorPage> {
  final _store = QuickAddLocalRuleStore();
  final _nameForm = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final LocalRuleCodeController _scriptController;
  String? _name;
  bool _saving = false;
  bool _allowPop = false;
  bool _confirmingExit = false;

  bool get _dirty =>
      _name != null &&
      (_name != widget.rule?.name ||
          _scriptController.text != (widget.rule?.script ?? ''));

  @override
  void initState() {
    super.initState();
    final name = widget.rule?.name.trim() ?? '';
    _name = name.isEmpty ? null : name;
    _nameController = TextEditingController(text: name);
    _scriptController =
        LocalRuleCodeController(text: widget.rule?.script ?? '');
    _scriptController.addListener(_onScriptChanged);
  }

  void _onScriptChanged() => setState(() {});

  @override
  void dispose() {
    _nameController.dispose();
    _scriptController.removeListener(_onScriptChanged);
    _scriptController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) =>
      value == null || value.trim().isEmpty ? '请先填写规则名称'.tr : null;

  void _beginEditing() {
    if (!_nameForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _name = _nameController.text.trim());
  }

  Future<void> _rename() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RuleNameDialog(name: _name!),
    );
    if (name != null && mounted) setState(() => _name = name);
  }

  Future<void> _leave() async {
    if (_saving || _confirmingExit) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    _confirmingExit = true;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('放弃未保存的修改？'.tr),
        content: Text('离开后，本次对规则的修改将不会保存。'.tr),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text('继续编辑'.tr)),
          TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: Text('放弃修改'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: Text('保存并离开'.tr)),
        ],
      ),
    );
    _confirmingExit = false;
    if (!mounted) return;
    if (action == 'discard') {
      await _pop();
    } else if (action == 'save') {
      await _save();
    }
  }

  Future<void> _pop([bool? saved]) async {
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop(saved);
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name?.trim() ?? '';
    final script = _scriptController.text;
    if (name.isEmpty || script.trim().isEmpty) {
      ToastUtil.show(context, '规则名称和解析脚本不能为空'.tr);
      return;
    }
    setState(() => _saving = true);
    try {
      await _store.save(QuickAddLocalRule(
        id: widget.rule?.id ?? _store.createId(),
        name: name,
        script: script,
      ));
      if (mounted) await _pop(true);
    } catch (error) {
      if (mounted) {
        ToastUtil.show(context, '保存失败：{error}'.trf({'error': error}));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: _allowPop || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
              onPressed: _saving ? null : _leave,
              tooltip: '返回'.tr,
              icon: const Icon(Icons.arrow_back_rounded)),
          title: _name == null
              ? Text('新增本地规则'.tr)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_name!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600)),
                    Text(_dirty ? '未保存'.tr : '已保存'.tr,
                        style: TextStyle(
                            fontSize: 11, color: colors.onSurfaceVariant)),
                  ],
                ),
          actions: _name == null
              ? null
              : [
                  IconButton(
                      onPressed: _saving ? null : _rename,
                      tooltip: '重命名规则'.tr,
                      icon: const Icon(Icons.drive_file_rename_outline,
                          size: 21)),
                  TextButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? '正在保存'.tr : '保存'.tr),
                  ),
                  const SizedBox(width: 8),
                ],
        ),
        body: SafeArea(
          top: false,
          child: _name == null
              ? Form(
                  key: _nameForm,
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text('先为规则起个名字'.tr,
                          style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text('确认名称后，即可开始编写 JavaScript 脚本。'.tr,
                          style: TextStyle(color: colors.onSurfaceVariant)),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _nameController,
                        autofocus: true,
                        validator: _validateName,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _beginEditing(),
                        decoration: InputDecoration(
                            labelText: '规则名称'.tr,
                            prefixIcon:
                                const Icon(Icons.label_outline_rounded)),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _beginEditing,
                        icon: const Icon(Icons.code_rounded),
                        label: Text('开始编写脚本'.tr),
                      ),
                    ],
                  ),
                )
              : Column(children: [
                  Container(
                    width: double.infinity,
                    color: colors.surfaceContainerLow,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text('脚本需返回对象，至少包含 title 字段'.tr,
                        style: TextStyle(
                            fontSize: 12, color: colors.onSurfaceVariant)),
                  ),
                  Expanded(
                      child: LocalRuleCodeEditor(
                          controller: _scriptController, enabled: !_saving)),
                ]),
        ),
      ),
    );
  }
}

class _RuleNameDialog extends StatefulWidget {
  const _RuleNameDialog({required this.name});
  final String name;

  @override
  State<_RuleNameDialog> createState() => _RuleNameDialogState();
}

class _RuleNameDialogState extends State<_RuleNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.name);

  void _confirm() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('重命名规则'.tr),
        content: Form(
          key: _form,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            validator: (value) =>
                value == null || value.trim().isEmpty ? '请先填写规则名称'.tr : null,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _confirm(),
            decoration: InputDecoration(labelText: '规则名称'.tr),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text('取消'.tr)),
          FilledButton(onPressed: _confirm, child: Text('确认'.tr)),
        ],
      );
}
