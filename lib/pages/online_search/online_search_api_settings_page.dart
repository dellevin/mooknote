import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../l10n/app_strings.dart';
import '../movies/movie_web_search_page.dart';
import 'enhanced_search_settings_page.dart';
import 'tmdb_settings_page.dart';
import 'bangumi_settings_page.dart';
import 'douban_settings_page.dart';
import 'steam_settings_page.dart';

/// 在线搜索 API 设置入口：聚合增强搜索 / TMDB / Bangumi / 豆瓣四个数据源
class OnlineSearchApiSettingsPage extends StatefulWidget {
  const OnlineSearchApiSettingsPage({super.key});

  @override
  State<OnlineSearchApiSettingsPage> createState() =>
      _OnlineSearchApiSettingsPageState();
}

class _OnlineSearchApiSettingsPageState
    extends State<OnlineSearchApiSettingsPage> {
  bool _movieTokenValid = false;
  bool _checkingMovieToken = true;
  bool _movieSearchEnabled = UserPrefs().movieWebSearchEnabled;

  @override
  void initState() {
    super.initState();
    _verifyMovieToken();
  }

  Future<void> _verifyMovieToken({bool force = false}) async {
    if (!mounted) return;
    setState(() => _checkingMovieToken = true);
    final valid = await checkMovieWebSearchToken(force: force);
    if (!mounted) return;
    setState(() {
      _movieTokenValid = valid;
      _checkingMovieToken = false;
    });
  }

  Future<void> _toggleMovieSearch(bool value) async {
    await UserPrefs().setMovieWebSearchEnabled(value);
    if (!mounted) return;
    setState(() => _movieSearchEnabled = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('在线搜索 API'.tr),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text('详情页入口'.tr,
                style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ),
          _buildMovieSearchFeature(colors),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text('选择数据源进行配置'.tr,
                style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _buildItem(
                  context,
                  icon: Icons.manage_search,
                  title: '增强搜索'.tr,
                  subtitle: '在线搜索影视和书籍信息'.tr,
                  page: const EnhancedSearchSettingsPage(),
                  onReturn: () => _verifyMovieToken(force: true),
                ),
                _divider(colors),
                _buildItem(
                  context,
                  icon: Icons.movie_filter_outlined,
                  svgAsset: 'assets/svg/tmdb_search.svg',
                  title: 'TMDB 搜索'.tr,
                  subtitle: '使用 TMDB API 搜索电影和剧集'.tr,
                  page: const TmdbSettingsPage(),
                ),
                _divider(colors),
                _buildItem(
                  context,
                  icon: Icons.explore_outlined,
                  title: 'Bangumi 搜索'.tr,
                  svgAsset: 'assets/svg/bangumi_search.svg',
                  subtitle: '使用 Bangumi API 搜索动画、书籍和游戏'.tr,
                  page: const BangumiSettingsPage(),
                ),
                _divider(colors),
                _buildItem(
                  context,
                  icon: Icons.menu_book_outlined,
                  svgAsset: 'assets/svg/douban_search.svg',
                  title: '豆瓣搜索'.tr,
                  subtitle: '登录豆瓣后搜索影视和书籍，支持翻页'.tr,
                  page: const DoubanSettingsPage(),
                ),
                _divider(colors),
                _buildItem(
                  context,
                  icon: Icons.sports_esports_outlined,
                  svgAsset: 'assets/svg/steam_search.svg',
                  title: 'Steam 搜索'.tr,
                  subtitle: '搜索 Steam 商店游戏，免登录'.tr,
                  page: const SteamSettingsPage(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(
              '在线数据来自豆瓣、TMDB、Bangumi、Steam、微信读书等第三方网站，仅供个人整理收藏使用；请遵守各平台用户协议，勿用于商业用途。'
                  .tr,
              style: TextStyle(
                fontSize: 11,
                height: 1.6,
                color: colors.onSurface.withValues(alpha: 0.35),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMovieSearchFeature(ColorScheme colors) {
    final String status;
    final Color statusColor;
    final IconData statusIcon;
    if (_checkingMovieToken) {
      status = '正在校验影视增强搜索 Token...'.tr;
      statusColor = colors.onSurface.withValues(alpha: 0.45);
      statusIcon = Icons.hourglass_top_rounded;
    } else if (_movieTokenValid) {
      status = '影视增强搜索 Token 有效，可开启或关闭详情页入口'.tr;
      statusColor = const Color(0xFF16A34A);
      statusIcon = Icons.check_circle_outline;
    } else {
      status = '影视增强搜索 Token 无效或未配置，无法开启；详情页入口已自动隐藏'.tr;
      statusColor = colors.error;
      statusIcon = Icons.info_outline;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.travel_explore,
                    color: colors.onSurface.withValues(alpha: 0.6), size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('影视搜索'.tr,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: colors.onSurface)),
                    const SizedBox(height: 2),
                    Text('在影视详情页更多菜单中显示搜索入口'.tr,
                        style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurface.withValues(alpha: 0.4))),
                  ],
                ),
              ),
              Switch(
                value: _movieTokenValid && _movieSearchEnabled,
                onChanged: _movieTokenValid && !_checkingMovieToken
                    ? _toggleMovieSearch
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(statusIcon, size: 15, color: statusColor),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider(ColorScheme colors) => Divider(
        height: 0.5,
        indent: 68,
        endIndent: 20,
        color: colors.outlineVariant,
      );

  Widget _buildItem(
    BuildContext context, {
    required IconData icon,
    String? svgAsset,
    required String title,
    required String subtitle,
    required Widget page,
    VoidCallback? onReturn,
  }) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
        if (!context.mounted) return;
        onReturn?.call();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10)),
              child: svgAsset != null
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: SvgPicture.asset(svgAsset),
                    )
                  : Icon(icon,
                      color: colors.onSurface.withValues(alpha: 0.6), size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.4))),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                size: 20, color: colors.onSurface.withValues(alpha: 0.25)),
          ],
        ),
      ),
    );
  }
}
