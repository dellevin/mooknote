import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_strings.dart';
import '../../utils/server_config.dart';
import '../../utils/user_prefs.dart';

class CoverSearchResult {
  const CoverSearchResult({
    required this.imageUrl,
    required this.title,
    required this.source,
    required this.sourcePage,
  });

  final String imageUrl;
  final String title;
  final String source;
  final String sourcePage;
}

class CoverWebSearchPage extends StatefulWidget {
  const CoverWebSearchPage({
    super.key,
    required this.mediaType,
    required this.initialKeyword,
  });

  final String mediaType;
  final String initialKeyword;

  @override
  State<CoverWebSearchPage> createState() => _CoverWebSearchPageState();
}

class _CoverWebSearchPageState extends State<CoverWebSearchPage> {
  WebUri? _initialUrl;
  String? _error;
  bool _webLoading = true;
  bool _resultHandled = false;

  Uri get _serverOrigin => Uri.parse(ServerConfig.baseUrl);

  @override
  void initState() {
    super.initState();
    _createSession();
  }

  Future<void> _createSession() async {
    try {
      final prefs = UserPrefs();
      final response = await http
          .post(
            Uri.parse('${ServerConfig.apiBase}/cover-search/session'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'movie_token': prefs.movieSearchToken.trim(),
              'book_token': prefs.bookSearchToken.trim(),
              'media_type': widget.mediaType,
              'keyword': widget.initialKeyword.trim(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload is! Map ||
          response.statusCode != 200 ||
          payload['code'] != 0) {
        throw Exception(
          payload is Map ? payload['message'] ?? '创建搜索页面失败'.tr : '创建搜索页面失败'.tr,
        );
      }
      final data = payload['data'];
      final webPath = data is Map ? data['web_url']?.toString() : null;
      if (webPath == null || webPath.isEmpty) {
        throw Exception('创建搜索页面失败'.tr);
      }
      final url = _serverOrigin.resolve(webPath);
      if (!_isServerUrl(url) || url.path != '/cover-search') {
        throw Exception('搜索页面地址无效'.tr);
      }
      if (!mounted) return;
      setState(() => _initialUrl = WebUri(url.toString()));
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      setState(() => _error = message);
    }
  }

  bool _isServerUrl(Uri url) =>
      url.scheme == _serverOrigin.scheme &&
      url.host == _serverOrigin.host &&
      url.port == _serverOrigin.port;

  void _handleSelection(List<dynamic> arguments) {
    if (_resultHandled || arguments.isEmpty || arguments.first is! Map) return;
    final data = arguments.first as Map;
    final imageUrl = Uri.tryParse(data['image_url']?.toString() ?? '');
    if (imageUrl == null ||
        !_isServerUrl(imageUrl) ||
        imageUrl.path != '/api/cover-search/image') {
      return;
    }
    _resultHandled = true;
    Navigator.of(context).pop(CoverSearchResult(
      imageUrl: imageUrl.toString(),
      title: data['title']?.toString() ?? '',
      source: data['source']?.toString() ?? '',
      sourcePage: data['source_page']?.toString() ?? '',
    ));
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final initialUrl = _initialUrl;
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: Text('在线搜索封面'.tr)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.image_search_outlined,
                  size: 48,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.35),
                ),
                const SizedBox(height: 16),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.tonal(
                  onPressed: () {
                    setState(() => _error = null);
                    _createSession();
                  },
                  child: Text('重试'.tr),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (initialUrl == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    return PopScope(
      canPop: true,
      child: Scaffold(
        appBar: AppBar(
          title: Text('在线搜索封面'.tr),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        body: Stack(
          children: [
            InAppWebView(
              initialUrlRequest: URLRequest(url: initialUrl),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                supportMultipleWindows: false,
                javaScriptCanOpenWindowsAutomatically: false,
                mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                useShouldOverrideUrlLoading: true,
              ),
              onWebViewCreated: (controller) {
                controller.addJavaScriptHandler(
                  handlerName: 'coverSelected',
                  callback: (arguments) {
                    _handleSelection(arguments);
                    return {'handled': true};
                  },
                );
              },
              shouldOverrideUrlLoading: (_, action) async {
                final url = action.request.url;
                if (url == null) return NavigationActionPolicy.CANCEL;
                if (url.scheme == 'about') {
                  return NavigationActionPolicy.ALLOW;
                }
                return _isServerUrl(Uri.parse(url.toString()))
                    ? NavigationActionPolicy.ALLOW
                    : NavigationActionPolicy.CANCEL;
              },
              onLoadStart: (_, __) {
                if (mounted) setState(() => _webLoading = true);
              },
              onLoadStop: (_, __) {
                if (mounted) setState(() => _webLoading = false);
              },
              onReceivedError: (_, request, error) {
                if (request.isForMainFrame == true && mounted) {
                  setState(() {
                    _webLoading = false;
                    _error = '搜索页面加载失败，请稍后重试'.tr;
                  });
                }
              },
            ),
            if (_webLoading)
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: LinearProgressIndicator(minHeight: 2),
              ),
          ],
        ),
      ),
    );
  }
}
