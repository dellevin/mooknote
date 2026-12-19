import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_strings.dart';
import '../../utils/server_config.dart';
import '../../utils/user_prefs.dart';

String? _checkedMovieToken;
bool? _cachedMovieTokenValid;
DateTime? _movieTokenCheckedAt;

const _adDomains = <String>{
  'tagivi.com',
  'createlouisville.org',
  'mamshirt.com',
  'show-sb.com',
  'cloudpiko.com',
  'doubleclick.net',
  'googlesyndication.com',
  'googleadservices.com',
  'googletagservices.com',
  'adnxs.com',
  'popads.net',
  'popcash.net',
  'propellerads.com',
  'hilltopads.net',
  'exoclick.com',
  'juicyads.com',
};

bool _isAdHost(String host) {
  final lower = host.toLowerCase();
  return _adDomains
      .any((domain) => lower == domain || lower.endsWith('.$domain'));
}

/// 校验影视增强搜索 Token。成功响应缓存 10 分钟，网络失败不缓存。
Future<bool> checkMovieWebSearchToken({bool force = false}) async {
  final token = UserPrefs().movieSearchToken.trim();
  if (token.isEmpty) return false;
  final checkedAt = _movieTokenCheckedAt;
  if (!force &&
      _checkedMovieToken == token &&
      _cachedMovieTokenValid != null &&
      checkedAt != null &&
      DateTime.now().difference(checkedAt) < const Duration(minutes: 10)) {
    return _cachedMovieTokenValid!;
  }

  try {
    final uri = Uri.parse('${ServerConfig.vipBaseUrl}/api/token/check')
        .replace(queryParameters: {'token': token, 'type': 'movie'});
    final resp = await http.get(uri).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return false;
    final data = json.decode(utf8.decode(resp.bodyBytes));
    if (data['code'] != 0) return false;
    final valid = data['data']?['valid'] == true;
    _checkedMovieToken = token;
    _cachedMovieTokenValid = valid;
    _movieTokenCheckedAt = DateTime.now();
    return valid;
  } catch (_) {
    return false;
  }
}

/// 服务端影视搜索页：搜索、源解析和播放都由 Flask 页面完成。
class MovieWebSearchPage extends StatefulWidget {
  final String keyword;

  const MovieWebSearchPage({super.key, required this.keyword});

  @override
  State<MovieWebSearchPage> createState() => _MovieWebSearchPageState();
}

class _MovieWebSearchPageState extends State<MovieWebSearchPage> {
  InAppWebViewController? _controller;
  late final WebUri _initialUrl;
  bool _loading = true;
  String _currentPath = '/search';

  @override
  void initState() {
    super.initState();
    final token = UserPrefs().movieSearchToken.trim();
    final uri = Uri.parse('${ServerConfig.baseUrl}/search').replace(
      queryParameters: {'token': token, 'keyword': widget.keyword},
    );
    _initialUrl = WebUri(uri.toString());
  }

  Future<void> _handleBack() async {
    final controller = _controller;
    if (controller != null &&
        (_currentPath != '/search' || await controller.canGoBack())) {
      // 部分 Android WebView 上原生 goBack 无效，直接走页面历史。
      await controller.evaluateJavascript(source: 'window.history.back()');
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _handleBack),
          title: Text('影视搜索'.tr),
          elevation: 0,
          scrolledUnderElevation: 0,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: SizedBox(
              height: 2,
              child:
                  _loading ? const LinearProgressIndicator(minHeight: 2) : null,
            ),
          ),
        ),
        body: InAppWebView(
          initialUrlRequest: URLRequest(url: _initialUrl),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            supportMultipleWindows: false,
            javaScriptCanOpenWindowsAutomatically: false,
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
            useShouldOverrideUrlLoading: true,
            useShouldInterceptRequest: true,
          ),
          onWebViewCreated: (controller) => _controller = controller,
          shouldInterceptRequest: (_, request) async {
            if (_isAdHost(request.url.host)) {
              return WebResourceResponse(
                contentType: 'text/plain',
                contentEncoding: 'utf-8',
                data: Uint8List(0),
                statusCode: 403,
                reasonPhrase: 'Blocked',
                headers: const {'Content-Type': 'text/plain'},
              );
            }
            return null;
          },
          shouldOverrideUrlLoading: (_, action) async {
            final url = action.request.url;
            if (url == null) return NavigationActionPolicy.ALLOW;
            const allowedSchemes = {'http', 'https', 'about', 'data', 'blob'};
            if (_isAdHost(url.host) ||
                !allowedSchemes.contains(url.scheme.toLowerCase())) {
              return NavigationActionPolicy.CANCEL;
            }
            return NavigationActionPolicy.ALLOW;
          },
          onLoadStart: (_, url) {
            if (url != null) _currentPath = url.path;
            if (mounted) setState(() => _loading = true);
          },
          onLoadStop: (controller, url) async {
            if (url != null && url.host.endsWith('cupfox.in')) {
              await controller.injectCSSCode(source: '''
                iframe[src*="tagivi.com"],
                iframe[src*="doubleclick.net"],
                iframe[src*="googlesyndication.com"],
                iframe[src*="adnxs.com"],
                iframe[src*="popads.net"],
                .adsbygoogle,
                .advertisement,
                .ad-banner,
                #ad-banner,
                [id^="div-gpt-ad"],
                iframe[style*="z-index: 2147483647"] {
                  display: none !important;
                }
              ''');
            }
            if (mounted) setState(() => _loading = false);
          },
        ),
      ),
    );
  }
}
