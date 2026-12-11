import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../l10n/app_strings.dart';
import '../../services/report_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';

/// 意见反馈页：提交反馈给开发者；历史反馈与回复在底部弹窗中查看
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _contentCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  bool _submitting = false;
  int _myCount = 0;

  @override
  void initState() {
    super.initState();
    _refreshCount();
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCount() async {
    final items = await ReportService.instance.fetchMyFeedback();
    if (!mounted) return;
    setState(() => _myCount = items.length);
  }

  Future<void> _submit() async {
    if (_contentCtrl.text.trim().isEmpty) {
      ToastUtil.show(context, '请填写反馈内容'.tr);
      return;
    }
    setState(() => _submitting = true);
    final ok = await ReportService.instance
        .submitFeedback(_contentCtrl.text, _contactCtrl.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      _contentCtrl.clear();
      ToastUtil.show(context, '已提交，感谢反馈'.tr);
      _refreshCount();
    } else {
      ToastUtil.show(context, '提交失败，请稍后重试'.tr);
    }
  }

  InputDecoration _fieldDeco(ColorScheme colors, String hint) {
    final rounded = OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
          fontSize: 14, color: colors.onSurface.withValues(alpha: 0.25)),
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.5),
      border: rounded,
      enabledBorder: rounded,
      focusedBorder: rounded,
      contentPadding: const EdgeInsets.all(14),
      counterText: '',
    );
  }

  Widget _sectionLabel(String label, ColorScheme colors) {
    return Text(label,
        style: TextStyle(
            fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4)));
  }

  void _showMyFeedback() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => const _MyFeedbackSheet(),
    ).then((_) => _refreshCount());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('意见反馈'.tr),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // ─── 提交反馈 ───
          _sectionLabel('反馈内容'.tr, colors),
          const SizedBox(height: 6),
          TextField(
            controller: _contentCtrl,
            minLines: 5,
            maxLines: null,
            maxLength: 2000,
            buildCounter: (ctx,
                    {required currentLength, required isFocused, maxLength}) =>
                Text('$currentLength/$maxLength',
                    style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurface.withValues(alpha: 0.3))),
            style:
                TextStyle(fontSize: 14, color: colors.onSurface, height: 1.6),
            decoration: _fieldDeco(colors, '描述你遇到的问题或建议…'.tr),
          ),
          const SizedBox(height: 12),
          _sectionLabel('联系方式（选填）'.tr, colors),
          const SizedBox(height: 6),
          TextField(
            controller: _contactCtrl,
            maxLength: 100,
            style: TextStyle(fontSize: 14, color: colors.onSurface),
            decoration: _fieldDeco(colors, 'QQ / 邮箱，方便开发者联系你'.tr),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text('提交反馈'.tr,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 28),

          // ─── 我的反馈入口（底部弹窗查看） ───
          _sectionLabel('反馈记录'.tr, colors),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: InkWell(
              onTap: _showMyFeedback,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    Icon(Icons.forum_outlined,
                        size: 18,
                        color: colors.onSurface.withValues(alpha: 0.6)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('我的反馈'.tr,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface)),
                    ),
                    if (_myCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('$_myCount',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colors.primary)),
                      ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right,
                        size: 18,
                        color: colors.onSurface.withValues(alpha: 0.35)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),

          // ─── 其他联系方式 ───
          _sectionLabel('其他联系方式'.tr, colors),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _contactRow(colors, Icons.email_outlined, '作者邮箱'.tr,
                    'dellevin99@gmail.com'),
                Divider(height: 0.5, indent: 46, color: colors.outlineVariant),
                _contactRow(
                    colors, Icons.group_outlined, 'QQ 群'.tr, '1087203310'),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _contactRow(
      ColorScheme colors, IconData icon, String label, String value) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        ToastUtil.show(context, '已复制到剪贴板'.tr);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon,
                size: 18, color: colors.onSurface.withValues(alpha: 0.6)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.45))),
                  const SizedBox(height: 1),
                  Text(value,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                ],
              ),
            ),
            Icon(Icons.copy,
                size: 14, color: colors.onSurface.withValues(alpha: 0.35)),
          ],
        ),
      ),
    );
  }
}

/// 「我的反馈」底部弹窗：自成状态，打开时拉取，支持下拉刷新
class _MyFeedbackSheet extends StatefulWidget {
  const _MyFeedbackSheet();

  @override
  State<_MyFeedbackSheet> createState() => _MyFeedbackSheetState();
}

class _MyFeedbackSheetState extends State<_MyFeedbackSheet> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ReportService.instance.fetchMyFeedback();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 14),
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text('我的反馈'.tr,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                const SizedBox(width: 8),
                if (!_loading)
                  Text('${_items.length}',
                      style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface.withValues(alpha: 0.35))),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(
                    child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 90),
                              Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.chat_bubble_outline,
                                        size: 32,
                                        color: colors.onSurface
                                            .withValues(alpha: 0.15)),
                                    const SizedBox(height: 10),
                                    Text('暂无反馈记录'.tr,
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: colors.onSurface
                                                .withValues(alpha: 0.4))),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            itemCount: _items.length,
                            itemBuilder: (ctx, i) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _FeedbackItem(
                                item: _items[i],
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => _FeedbackConversationPage(
                                        initialItem: _items[i],
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                              ),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 单条反馈会话卡片：展示首条反馈、消息统计和会话时间。
class _FeedbackItem extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  const _FeedbackItem({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pending = item['status'] == 'pending';
    final messages = _feedbackMessages(item);
    final userMessages =
        messages.where((message) => message['sender'] == 'user').toList();
    final developerCount =
        messages.where((message) => message['sender'] == 'developer').length;
    final firstMessage = userMessages.isEmpty ? null : userMessages.first;
    final latestReply = messages.length > 1 ? messages.last : null;
    final statusColor =
        pending ? const Color(0xFFFFB300) : const Color(0xFF66BB6A);
    return Material(
      color: colors.surfaceContainerHigh.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      pending ? '待处理'.tr : '已处理'.tr,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '{n} 条消息'.trf({'n': '${messages.length}'}),
                    style: TextStyle(
                      fontSize: 10,
                      color: colors.onSurface.withValues(alpha: 0.35),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: colors.onSurface.withValues(alpha: 0.3),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                firstMessage?['content']?.toString() ?? '',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _FeedbackCountLabel(
                    icon: Icons.person_outline_rounded,
                    text: '用户发送 {n} 条'.trf({'n': '${userMessages.length}'}),
                  ),
                  _FeedbackCountLabel(
                    icon: Icons.support_agent_rounded,
                    text: '开发者回复 {n} 条'.trf({'n': '$developerCount'}),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.outlineVariant),
              const SizedBox(height: 9),
              Text(
                '创建时间：{time}'.trf({
                  'time': _formatFeedbackTime(item['created_at']?.toString()),
                }),
                style: TextStyle(
                  fontSize: 10,
                  color: colors.onSurface.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '最新回复：{time}'.trf({
                  'time': latestReply == null
                      ? '暂无回复'.tr
                      : _formatFeedbackTime(
                          latestReply['created_at']?.toString(),
                        ),
                }),
                style: TextStyle(
                  fontSize: 10,
                  color: colors.onSurface.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackCountLabel extends StatelessWidget {
  final IconData icon;
  final String text;
  const _FeedbackCountLabel({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: colors.onSurface.withValues(alpha: 0.45),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: colors.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

class _FeedbackConversationPage extends StatefulWidget {
  final Map<String, dynamic> initialItem;
  const _FeedbackConversationPage({required this.initialItem});

  @override
  State<_FeedbackConversationPage> createState() =>
      _FeedbackConversationPageState();
}

class _FeedbackConversationPageState extends State<_FeedbackConversationPage> {
  final _replyCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  late Map<String, dynamic> _item;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _item = Map<String, dynamic>.from(widget.initialItem);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final items = await ReportService.instance.fetchMyFeedback();
    if (!mounted) return;
    final id = _item['id'];
    for (final item in items) {
      if (item['id'] == id) {
        setState(() => _item = item);
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
        break;
      }
    }
  }

  Future<void> _send() async {
    final content = _replyCtrl.text.trim();
    if (content.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await ReportService.instance
        .sendFeedbackMessage(_item['id'] as int, content);
    if (!mounted) return;
    setState(() => _sending = false);
    if (!ok) {
      ToastUtil.show(context, '发送失败，请稍后重试'.tr);
      return;
    }
    _replyCtrl.clear();
    await _reload();
  }

  void _scrollToEnd() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final messages = _feedbackMessages(_item);
    final pending = _item['status'] == 'pending';
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('反馈对话'.tr),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                pending ? '待处理'.tr : '已处理'.tr,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: pending
                      ? const Color(0xFFE49B00)
                      : const Color(0xFF43A047),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: ListView.builder(
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                itemCount: messages.length,
                itemBuilder: (context, index) => _FeedbackMessageBubble(
                  message: messages[index],
                ),
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              12,
              10,
              12,
              10 + MediaQuery.paddingOf(context).bottom,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(
                top: BorderSide(color: colors.outlineVariant, width: 0.6),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _replyCtrl,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 2000,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: colors.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: '输入回复内容…'.tr,
                      counterText: '',
                      filled: true,
                      fillColor: colors.surfaceContainerHigh,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(
                          color: colors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 42,
                  height: 42,
                  child: IconButton(
                    onPressed: _sending ? null : _send,
                    tooltip: '发送'.tr,
                    style: IconButton.styleFrom(
                      foregroundColor: colors.primary,
                      disabledForegroundColor:
                          colors.onSurface.withValues(alpha: 0.25),
                    ),
                    icon: _sending
                        ? SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.primary,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 21),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackMessageBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  const _FeedbackMessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mine = message['sender'] == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                mine ? '我'.tr : '开发者'.tr,
                style: TextStyle(
                  fontSize: 10,
                  color: colors.onSurface.withValues(alpha: 0.4),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: mine ? colors.primary : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(mine ? 14 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 14),
                ),
              ),
              child: Text(
                message['content']?.toString() ?? '',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: mine ? colors.onPrimary : colors.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _formatFeedbackTime(message['created_at']?.toString()),
                style: TextStyle(
                  fontSize: 9,
                  color: colors.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

List<Map<String, dynamic>> _feedbackMessages(Map<String, dynamic> item) {
  final raw = item['messages'];
  if (raw is List && raw.isNotEmpty) {
    return raw
        .whereType<Map>()
        .map((message) => Map<String, dynamic>.from(message))
        .toList();
  }
  final messages = <Map<String, dynamic>>[
    {
      'sender': 'user',
      'content': item['content']?.toString() ?? '',
      'created_at': item['created_at'],
    },
  ];
  final reply = item['reply']?.toString().trim() ?? '';
  if (reply.isNotEmpty) {
    messages.add({
      'sender': 'developer',
      'content': reply,
      'created_at': item['updated_at'],
    });
  }
  return messages;
}

String _formatFeedbackTime(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso.substring(0, iso.length.clamp(0, 16));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}';
}
