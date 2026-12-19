import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/debug_stats_channel.dart';
import '../utils/user_prefs.dart';

/// 调试模式下显示应用实时内存占用与进程数；不拦截任何触摸事件。
class DebugMemoryOverlay extends StatefulWidget {
  const DebugMemoryOverlay({super.key});

  @override
  State<DebugMemoryOverlay> createState() => _DebugMemoryOverlayState();
}

class _DebugMemoryOverlayState extends State<DebugMemoryOverlay> {
  Timer? _timer;
  int? _totalPssKb;
  int? _processCount;
  bool _refreshing = false;

  bool get _enabled => Platform.isAndroid && UserPrefs().debugMode;

  @override
  void initState() {
    super.initState();
    UserPrefs().addListener(_onPrefsChanged);
    if (_enabled) _startPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    UserPrefs().removeListener(_onPrefsChanged);
    super.dispose();
  }

  void _onPrefsChanged() {
    if (!mounted) return;
    setState(() {
      if (_enabled) {
        _startPolling();
      } else {
        _stopPolling();
      }
    });
  }

  void _startPolling() {
    if (_timer != null) return;
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
    _totalPssKb = null;
    _processCount = null;
  }

  Future<void> _refresh() async {
    if (_refreshing || !_enabled) return;
    _refreshing = true;
    final stats = await DebugStatsChannel.getMemoryStats();
    _refreshing = false;
    if (!mounted || stats == null || !_enabled) return;
    setState(() {
      _totalPssKb = stats.totalPssKb;
      _processCount = stats.processCount;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return const SizedBox.shrink();
    final top = MediaQuery.paddingOf(context).top;
    final memoryMb =
        _totalPssKb == null ? '--' : (_totalPssKb! / 1024).round().toString();
    final count = _processCount?.toString() ?? '--';
    return Positioned(
      top: top + 4,
      right: 8,
      child: IgnorePointer(
        child: Material(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            child: Text(
              '内存 {mb} MB · 进程 {n}'.trf({'mb': memoryMb, 'n': count}),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
