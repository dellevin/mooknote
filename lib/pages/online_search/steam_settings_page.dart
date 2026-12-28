import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../l10n/app_strings.dart';
import '../../services/steam_service.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';

/// Steam 搜索设置：可启用/关闭来源，并配置 HTTP 代理。
class SteamSettingsPage extends StatefulWidget {
  const SteamSettingsPage({super.key});

  @override
  State<SteamSettingsPage> createState() => _SteamSettingsPageState();
}

class _SteamSettingsPageState extends State<SteamSettingsPage> {
  final _userPrefs = UserPrefs();
  final _proxyController = TextEditingController();

  bool _enabled = false;
  bool _busy = false;
  bool? _valid;

  @override
  void initState() {
    super.initState();
    _proxyController.text = _userPrefs.steamProxy;
    _enabled = _userPrefs.steamSearchEnabled;
  }

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _toggleEnabled(bool value) async {
    await _userPrefs.setSteamSearchEnabled(value);
    if (!mounted) return;
    setState(() => _enabled = value);
  }

  Future<void> _save() async {
    final proxy = _proxyController.text.trim();
    await _userPrefs.setSteamProxy(proxy);
    SteamService.instance.configure(proxy: proxy);
    if (!mounted) return;
    ToastUtil.show(context, '保存成功'.tr);
  }

  Future<void> _test() async {
    setState(() {
      _busy = true;
      _valid = null;
    });
    final ok = await SteamService.testConnection(_proxyController.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _valid = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('Steam 搜索'.tr),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildHeader(colors),
          const SizedBox(height: 20),
          Text('HTTP 代理地址（选填）'.tr,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface.withValues(alpha: 0.5))),
          const SizedBox(height: 8),
          _buildProxyInput(colors),
          const SizedBox(height: 28),
          _buildButtons(colors),
          if (_valid != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Row(
                children: [
                  Icon(_valid! ? Icons.check_circle : Icons.cancel,
                      size: 14,
                      color: _valid! ? const Color(0xFF16A34A) : colors.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _valid! ? '连接正常'.tr : '连接失败，请检查配置'.tr,
                      style: TextStyle(
                        fontSize: 11,
                        color: _valid! ? const Color(0xFF16A34A) : colors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 32),
          _buildTips(colors),
        ],
      ),
    );
  }

  Widget _buildButtons(ColorScheme colors) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: _busy ? null : _test,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                side: BorderSide(color: colors.outlineVariant),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: _busy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: colors.onSurface.withValues(alpha: 0.4)))
                  : Text('测试连接'.tr,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: _busy ? null : _save,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('保存'.tr,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: SvgPicture.asset('assets/svg/steam_search.svg'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Steam 搜索'.tr,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                const SizedBox(height: 2),
                Text('免登录，无需 API Key'.tr,
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.45))),
              ],
            ),
          ),
          Switch(
            value: _enabled,
            onChanged: _toggleEnabled,
          ),
        ],
      ),
    );
  }

  Widget _buildProxyInput(ColorScheme colors) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(Icons.vpn_lock_outlined,
              size: 16, color: colors.onSurface.withValues(alpha: 0.3)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _proxyController,
              style: TextStyle(fontSize: 13, color: colors.onSurface),
              decoration: InputDecoration(
                hintText: '如 127.0.0.1:7890（仅支持 HTTP 代理）'.tr,
                hintStyle: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.3)),
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _buildTips(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('说明'.tr,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface.withValues(alpha: 0.4),
                  letterSpacing: 0.5)),
          const SizedBox(height: 10),
          _tip(colors, 'Steam 商店无需登录即可搜索，无需 API Key'.tr),
          _tip(colors, '部分网络无法直连 Steam 商店，可填写 HTTP 代理后重试'.tr),
          _tip(colors, '代理仅对搜索接口生效，封面图片仍走直连（不支持 SOCKS5）'.tr),
          _tip(colors, 'Steam 未公开开放搜索接口，页面结构变化时可能解析失败'.tr),
        ],
      ),
    );
  }

  Widget _tip(ColorScheme colors, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Icon(Icons.circle,
                size: 4, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.5),
                      height: 1.5))),
        ],
      ),
    );
  }
}
