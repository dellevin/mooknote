import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../services/share_import_service.dart';
import '../../utils/toast_util.dart';

class ShareQrScannerPage extends StatefulWidget {
  final ShareImportService? service;

  const ShareQrScannerPage({super.key, this.service});

  @override
  State<ShareQrScannerPage> createState() => _ShareQrScannerPageState();
}

class _ShareQrScannerPageState extends State<ShareQrScannerPage> {
  late final ShareImportService _service;
  late final bool _ownsService;
  late final MobileScannerController _scannerController;
  bool _handling = false;
  bool _selectingImage = false;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ShareImportService();
    _ownsService = widget.service == null;
    _scannerController = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  }

  @override
  void dispose() {
    unawaited(_scannerController.dispose());
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling ||
        _selectingImage ||
        _importing ||
        capture.barcodes.isEmpty) {
      return;
    }
    final value = capture.barcodes.first.rawValue;
    if (value == null || value.trim().isEmpty) return;
    _handling = true;
    await _scannerController.stop();
    try {
      final snapshot = await _service.fetchFromScannedValue(value);
      if (!mounted) return;
      final confirmed = await _showPreview(snapshot);
      if (!mounted) return;
      if (confirmed) {
        await _importSnapshot(snapshot);
        return;
      }
    } catch (error) {
      if (mounted) ToastUtil.show(context, error.toString());
    }
    if (!mounted) return;
    _handling = false;
    await _scannerController.start();
  }

  Future<void> _pickFromGallery() async {
    if (_handling || _selectingImage || _importing) return;
    setState(() => _selectingImage = true);
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image == null) return;
      final capture = await _scannerController.analyzeImage(
        image.path,
        formats: const [BarcodeFormat.qrCode],
      );
      if (capture == null || capture.barcodes.isEmpty) {
        if (mounted) ToastUtil.show(context, '图片中未识别到二维码'.tr);
        return;
      }
      if (!mounted) return;
      setState(() => _selectingImage = false);
      await _onDetect(capture);
    } catch (_) {
      if (mounted) ToastUtil.show(context, '无法识别所选图片'.tr);
    } finally {
      if (mounted) setState(() => _selectingImage = false);
    }
  }

  Future<bool> _showPreview(SharedSnapshot snapshot) async {
    final provider = context.read<AppProvider>();
    final duplicate = _hasDuplicate(snapshot, provider);
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPreviewImage(snapshot, colors),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '扫描到{name}分享'.trf({'name': snapshot.mediaLabel}),
                          style: TextStyle(
                            color: colors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          snapshot.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 20,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          snapshot.previewText,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (duplicate) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.tertiaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '本地已有同名内容，将作为新条目添加。'.tr,
                    style: TextStyle(
                      color: colors.onTertiaryContainer,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: Text('取消'.tr),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      icon: const Icon(Icons.add, size: 18),
                      label:
                          Text('添加到{name}'.trf({'name': snapshot.mediaLabel})),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return confirmed == true;
  }

  Widget _buildPreviewImage(SharedSnapshot snapshot, ColorScheme colors) {
    final icon = switch (snapshot.mediaType) {
      'movie' => Icons.movie_outlined,
      'book' => Icons.menu_book_outlined,
      'game' => Icons.sports_esports_outlined,
      'note' => Icons.article_outlined,
      _ => Icons.link,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 82,
        height: 106,
        child: snapshot.coverUri == null
            ? ColoredBox(
                color: colors.surfaceContainerHighest,
                child: Icon(icon, color: colors.onSurfaceVariant, size: 30),
              )
            : Image.network(
                snapshot.coverUri.toString(),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => ColoredBox(
                  color: colors.surfaceContainerHighest,
                  child: Icon(icon, color: colors.onSurfaceVariant, size: 30),
                ),
              ),
      ),
    );
  }

  bool _hasDuplicate(SharedSnapshot snapshot, AppProvider provider) {
    final title = snapshot.title.trim().toLowerCase();
    return switch (snapshot.mediaType) {
      'movie' => provider.movies.any((item) =>
          !item.isDeleted && item.title.trim().toLowerCase() == title),
      'book' => provider.books.any((item) =>
          !item.isDeleted && item.title.trim().toLowerCase() == title),
      'game' => provider.games.any((item) =>
          !item.isDeleted && item.title.trim().toLowerCase() == title),
      'note' => provider.notes.any((item) =>
          !item.isDeleted && item.title.trim().toLowerCase() == title),
      _ => false,
    };
  }

  Future<void> _importSnapshot(SharedSnapshot snapshot) async {
    setState(() => _importing = true);
    final provider = context.read<AppProvider>();
    final id = const Uuid().v4();
    final cloudMode = switch (snapshot.mediaType) {
      'movie' => provider.isCloudMovieMode,
      'book' => provider.isCloudBookMode,
      'game' => provider.isCloudGameMode,
      'note' => provider.isCloudNoteMode,
      _ => false,
    };
    String? imagePath;
    try {
      imagePath = await _service.downloadCover(
        snapshot,
        id,
        cloudMode: cloudMode,
      );
      final entry = snapshot.buildEntry(
        id: id,
        now: DateTime.now(),
        imagePath: imagePath,
      );
      switch (entry) {
        case Movie movie:
          await provider.addMovie(movie);
        case Book book:
          await provider.addBook(book);
        case Game game:
          await provider.addGame(game);
        case Note note:
          await provider.addNote(note);
        default:
          throw const ShareImportException('不支持的分享类型');
      }
      if (!mounted) return;
      ToastUtil.show(
        context,
        '已添加到{name}'.trf({'name': snapshot.mediaLabel}),
      );
      Navigator.pop(context);
    } catch (error) {
      if (imagePath != null && !imagePath.startsWith('http')) {
        try {
          await File(imagePath).delete();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _importing = false);
      _handling = false;
      ToastUtil.show(context, '添加失败：{e}'.trf({'e': error}));
      await _scannerController.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('扫描分享二维码'.tr),
        actions: [
          IconButton(
            tooltip: '切换闪光灯'.tr,
            onPressed: _selectingImage || _importing
                ? null
                : _scannerController.toggleTorch,
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: _onDetect,
          ),
          const IgnorePointer(
              child: CustomPaint(painter: _ScannerOverlayPainter())),
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF171717).withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '将 MookNote 分享二维码放入框内'.tr,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _selectingImage || _importing
                          ? null
                          : _pickFromGallery,
                      icon: _selectingImage
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black54,
                              ),
                            )
                          : const Icon(
                              Icons.photo_library_outlined,
                              size: 20,
                            ),
                      label: Text(
                        (_selectingImage ? '正在识别二维码…' : '从相册选择二维码').tr,
                      ),
                      style: ButtonStyle(
                        minimumSize: const WidgetStatePropertyAll(
                          Size.fromHeight(54),
                        ),
                        elevation: const WidgetStatePropertyAll(0),
                        backgroundColor:
                            WidgetStateProperty.resolveWith((states) {
                          return Colors.white.withValues(
                            alpha: states.contains(WidgetState.disabled)
                                ? 0.76
                                : 1,
                          );
                        }),
                        foregroundColor:
                            const WidgetStatePropertyAll(Colors.black),
                        overlayColor: WidgetStatePropertyAll(
                          Colors.black.withValues(alpha: 0.08),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_importing)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.72),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: colors.primaryContainer),
                    const SizedBox(height: 16),
                    Text(
                      '正在添加分享内容…'.tr,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  const _ScannerOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scanSize = size.width.clamp(220.0, 280.0);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.42),
      width: scanSize,
      height: scanSize,
    );
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(18)),
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(18)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    const cornerLength = 28.0;
    const radius = 18.0;
    final corners = Path()
      ..moveTo(rect.left, rect.top + cornerLength)
      ..lineTo(rect.left, rect.top + radius)
      ..quadraticBezierTo(rect.left, rect.top, rect.left + radius, rect.top)
      ..lineTo(rect.left + cornerLength, rect.top)
      ..moveTo(rect.right - cornerLength, rect.top)
      ..lineTo(rect.right - radius, rect.top)
      ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + radius)
      ..lineTo(rect.right, rect.top + cornerLength)
      ..moveTo(rect.right, rect.bottom - cornerLength)
      ..lineTo(rect.right, rect.bottom - radius)
      ..quadraticBezierTo(
        rect.right,
        rect.bottom,
        rect.right - radius,
        rect.bottom,
      )
      ..lineTo(rect.right - cornerLength, rect.bottom)
      ..moveTo(rect.left + cornerLength, rect.bottom)
      ..lineTo(rect.left + radius, rect.bottom)
      ..quadraticBezierTo(
          rect.left, rect.bottom, rect.left, rect.bottom - radius)
      ..lineTo(rect.left, rect.bottom - cornerLength);
    canvas.drawPath(
      corners,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
