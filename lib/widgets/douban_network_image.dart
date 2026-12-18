import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/douban_service.dart';
import '../utils/image_decode_size.dart';

/// 豆瓣封面加载组件。
/// doubanio 防盗链同时校验 Referer 与浏览器 UA，Flutter 自带
/// Image.network 的内部 HttpClient 即使带 header 仍会被 403/418 拦截，
/// 故统一用 package:http（与搜索接口同链路，已验证 200）拉取字节后
/// 交由 Image.memory 渲染。
class DoubanNetworkImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final Widget placeholder;
  final int? cacheWidth;
  final int? cacheHeight;

  const DoubanNetworkImage({
    super.key,
    required this.url,
    required this.placeholder,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  State<DoubanNetworkImage> createState() => _DoubanNetworkImageState();
}

class _DoubanNetworkImageState extends State<DoubanNetworkImage> {
  Uint8List? _bytes;
  Object? _error;
  http.Client? _activeClient;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DoubanNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _cancelActiveLoad();
      _bytes = null;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _cancelActiveLoad();
    super.dispose();
  }

  void _cancelActiveLoad() {
    _loadGeneration++;
    _activeClient?.close();
    _activeClient = null;
  }

  Future<void> _load() async {
    if (widget.url.isEmpty) return;
    final generation = ++_loadGeneration;
    final client = http.Client();
    _activeClient = client;
    try {
      final resp = await client
          .get(Uri.parse(widget.url), headers: doubanImageHeaders)
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
        // ── 临时诊断：确认稳定后删除 ──
        debugPrint('[Douban][img] fetch non-200 url=${widget.url} '
            'status=${resp.statusCode} bytes=${resp.bodyBytes.length}');
        if (mounted && generation == _loadGeneration) {
          setState(() => _error = resp.statusCode);
        }
        return;
      }
      if (mounted && generation == _loadGeneration) {
        setState(() => _bytes = resp.bodyBytes);
      }
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        // ── 临时诊断：确认稳定后删除 ──
        debugPrint('[Douban][img] fetch exception url=${widget.url} '
            'error=${e.runtimeType}: $e');
        setState(() => _error = e);
      }
    } finally {
      if (identical(_activeClient, client)) _activeClient = null;
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null || _bytes == null) return widget.placeholder;
    return LayoutBuilder(
      builder: (context, constraints) {
        final decodeSize = calculateImageDecodeSize(
          constraints: constraints,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
        return Image.memory(
          _bytes!,
          fit: widget.fit,
          cacheWidth: widget.cacheWidth ?? decodeSize.cacheWidth,
          cacheHeight: widget.cacheHeight ?? decodeSize.cacheHeight,
          errorBuilder: (_, __, ___) => widget.placeholder,
        );
      },
    );
  }
}
