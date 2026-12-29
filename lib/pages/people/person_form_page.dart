import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../l10n/app_strings.dart';
import '../../services/cloud/cloud_image_upload.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/image_normalizer.dart';
import '../../utils/person_name_matcher.dart';
import '../../utils/user_prefs.dart';
import '../../utils/toast_util.dart';
import '../../utils/slide_up_page_route.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/genre_selector_page.dart';
import '../../widgets/alternate_titles_dialog.dart';
import '../../widgets/app_overlay.dart';
import '../online_complete/online_complete_sheet.dart';
import '../online_complete/online_complete_page.dart';
import '../profile/avatar_crop_page.dart';

/// 人物编辑/添加页面
class PersonFormPage extends StatefulWidget {
  final Person? person;

  const PersonFormPage({super.key, this.person});

  @override
  State<PersonFormPage> createState() => _PersonFormPageState();
}

class _PersonFormPageState extends State<PersonFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _summaryCtrl = TextEditingController();
  final _birthPlaceCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  late final String _personId;

  String? _gender;
  DateTime? _birthDate;
  String? _birthPlace;
  List<String> _alternateNames = [];
  List<String> _occupation = [];
  String? _photoPath;
  List<String> _photoPaths = [];
  bool _isDownloading = false;

  static const _genderOptions = [
    ('男', 'male'),
    ('女', 'female'),
    ('其他', 'other'),
  ];

  static const _occupationOptions = [
    '导演',
    '编剧',
    '演员',
    '制片人',
    '摄影师',
    '作者',
    '译者',
    '开发者',
    '配音',
    '其他',
  ];

  @override
  void initState() {
    super.initState();
    _personId = widget.person?.id ?? const Uuid().v4();
    if (widget.person != null) {
      final p = widget.person!;
      _nameCtrl.text = p.name;
      _summaryCtrl.text = p.summary ?? '';
      _birthPlaceCtrl.text = p.birthPlace ?? '';
      _gender = p.gender;
      _birthDate = p.birthDate;
      _birthPlace = p.birthPlace;
      _alternateNames = List.from(p.alternateNames);
      _occupation = List.from(p.occupation);
      _photoPath = p.photoPath;
      _photoPaths = List.from(p.photoPaths);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _summaryCtrl.dispose();
    _birthPlaceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEdit = widget.person != null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmLeave();
        if (shouldPop && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(isEdit ? '编辑人物'.tr : '添加人物'.tr),
          actions: [
            IconButton(
              tooltip: '人物补全'.tr,
              icon: const Icon(Icons.auto_fix_high_rounded),
              onPressed: _isDownloading ? null : _completeFromTmdb,
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(
              onPressed: _isDownloading ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('保存'.tr),
            ),
          ),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            children: [
              // 头像 + 名称（名片式一行）
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPhotoPicker(colors),
                  const SizedBox(width: 16),
                  Expanded(
                      child: _buildField('名称', _nameCtrl,
                          hint: '人物名称', required: true)),
                ],
              ),
              const SizedBox(height: 12),
              _buildPhotoGallery(colors),
              const SizedBox(height: 16),

              // 性别 + 出生日期（一行两列）
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildGenderField(colors)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildDateField('出生日期', _birthDate,
                          (d) => setState(() => _birthDate = d), colors,
                          clearable: true)),
                ],
              ),
              const SizedBox(height: 16),

              // 出生地 + 职业（一行两列）
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      child: _buildField('出生地', _birthPlaceCtrl,
                          hint: '如：北京',
                          onChanged: (v) =>
                              _birthPlace = v.isEmpty ? null : v)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildChipField('职业', _occupation, colors,
                          onTap: () async {
                    final result = await GenreSelectorPage.show(
                      context: context,
                      title: '选择职业'.tr,
                      existingTags: _occupationOptions,
                      initialSelected: _occupation,
                      hint: '如：导演、演员'.tr,
                      asBottomSheet: true,
                    );
                    if (result != null) setState(() => _occupation = result);
                  })),
                ],
              ),
              const SizedBox(height: 16),

              // 其他名称（全宽）
              _buildChipField('其他名称', _alternateNames, colors, onTap: () async {
                final result = await AlternateTitlesDialog.showSheet(
                  context: context,
                  initial: _alternateNames,
                  title: '添加其他名称',
                );
                if (result != null) setState(() => _alternateNames = result);
              }),
              const SizedBox(height: 16),

              // 简介
              _buildSectionLabel('人物简介', colors),
              const SizedBox(height: 6),
              TextFormField(
                controller: _summaryCtrl,
                minLines: 5,
                maxLines: null,
                style: TextStyle(
                    fontSize: 14, color: colors.onSurface, height: 1.6),
                decoration: InputDecoration(
                  hintText: '写下人物简介...'.tr,
                  hintStyle: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.25)),
                  filled: true,
                  fillColor:
                      colors.surfaceContainerHighest.withValues(alpha: 0.5),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _completeFromTmdb() async {
    final request = await showOnlineCompleteSheet(
      context,
      mediaType: 'person',
      initialText: _nameCtrl.text.trim(),
    );
    if (request == null || !mounted) return;
    final now = DateTime.now();
    final fields = await Navigator.of(context).push(
      SlideUpPageRoute(
        page: OnlineCompletePage(
          mediaType: 'person',
          request: request,
          entity: Person(
            id: _personId,
            name: _nameCtrl.text.trim(),
            gender: _gender,
            birthDate: _birthDate,
            birthPlace: _birthPlaceCtrl.text.trim(),
            alternateNames: List.from(_alternateNames),
            occupation: List.from(_occupation),
            summary: _summaryCtrl.text.trim(),
            photoPath: _photoPath,
            createdAt: widget.person?.createdAt ?? now,
            updatedAt: now,
          ),
        ),
      ),
    );
    if (fields is! Map<String, Object?> || !mounted) return;
    setState(() {
      if (fields.containsKey('name')) _nameCtrl.text = fields['name'] as String;
      if (fields.containsKey('alternateNames')) {
        _alternateNames = List<String>.from(fields['alternateNames'] as List);
      }
      if (fields.containsKey('gender')) _gender = fields['gender'] as String;
      if (fields.containsKey('birthDate')) {
        _birthDate = fields['birthDate'] as DateTime;
      }
      if (fields.containsKey('birthPlace')) {
        _birthPlace = fields['birthPlace'] as String;
        _birthPlaceCtrl.text = _birthPlace!;
      }
      if (fields.containsKey('occupation')) {
        _occupation = List<String>.from(fields['occupation'] as List);
      }
      if (fields.containsKey('summary')) {
        _summaryCtrl.text = fields['summary'] as String;
      }
    });
    if (fields['cover'] case final String url) {
      if (!await _downloadPhotoFromUrl(url)) return;
    }
    if (mounted) ToastUtil.show(context, '资料已填入，请确认后保存'.tr);
  }

  Widget _buildPhotoPicker(ColorScheme colors) {
    final hasPhoto = _photoPath != null && _photoPath!.isNotEmpty;
    return GestureDetector(
      onTap: _showPhotoOptions,
      child: Container(
        width: 72,
        height: 72,
        // 与右侧"名称"输入框对齐（label 高度 + 间距）
        margin: const EdgeInsets.only(top: 18),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (hasPhoto)
              FadeInLocalImage(path: _photoPath, fit: BoxFit.cover)
            else
              Icon(Icons.person_add_outlined,
                  size: 26, color: colors.onSurface.withValues(alpha: 0.25)),
            if (_isDownloading)
              Container(
                color: Colors.black.withValues(alpha: 0.4),
                child: const CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoGallery(ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildSectionLabel('人物海报', colors),
            const Spacer(),
            TextButton.icon(
              onPressed: _showPosterOptions,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
              label: Text('添加海报'.tr),
            ),
          ],
        ),
        if (_photoPaths.isEmpty)
          Text('海报保留原图，不进行头像裁剪'.tr,
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.35)))
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _photoPaths.map((path) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 64,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: colors.outline.withValues(alpha: 0.35)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: FadeInLocalImage(path: path, fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: -6,
                    top: -6,
                    child: GestureDetector(
                      onTap: () => _removePoster(path),
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                            color: colors.error, shape: BoxShape.circle),
                        child:
                            Icon(Icons.close, size: 13, color: colors.onError),
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
      ],
    );
  }

  void _addPoster(String path) {
    setState(() {
      _photoPaths.remove(path);
      _photoPaths.add(path);
    });
  }

  void _removePoster(String path) {
    setState(() => _photoPaths.remove(path));
  }

  /// 性别选择（紧凑 chips，供一行两列布局使用）
  Widget _buildGenderField(ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel('性别', colors),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: _genderOptions.map((opt) {
            final selected = _gender == opt.$2;
            return GestureDetector(
              onTap: () => setState(() => _gender = selected ? null : opt.$2),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  opt.$1.tr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.normal,
                    color: selected
                        ? colors.onPrimary
                        : colors.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  void _showPhotoOptions() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: colors.outline,
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('添加图片'.tr,
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface))),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(Icons.photo_library_outlined,
                    color: colors.onSurface.withValues(alpha: 0.6)),
                title:
                    Text('从相册选择'.tr, style: TextStyle(color: colors.onSurface)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto();
                },
              ),
              ListTile(
                leading: Icon(Icons.link_outlined,
                    color: colors.onSurface.withValues(alpha: 0.6)),
                title:
                    Text('网络链接'.tr, style: TextStyle(color: colors.onSurface)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhotoFromUrl();
                },
              ),
              if (_photoPath != null && _photoPath!.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: colors.error),
                  title: Text('移除图片'.tr, style: TextStyle(color: colors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _photoPath = null);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPosterOptions() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              title: Text('添加人物海报'.tr),
              subtitle: Text('保留原图，不进行头像裁剪'.tr),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('从相册选择'.tr),
              onTap: () {
                Navigator.pop(ctx);
                _pickPoster();
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_outlined),
              title: Text('网络链接'.tr),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhotoFromUrl(asPoster: true);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPoster() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final source = File(picked.path);
      final ext = p.extension(picked.path).toLowerCase();
      final fileName =
          'poster_${DateTime.now().millisecondsSinceEpoch}${ext.isEmpty ? '.jpg' : ext}';
      if (UserPrefs().cloudMovieMode) {
        final url = await CloudImageUpload.persist(
            logicalPath: 'people/$_personId/$fileName',
            localAbsPath: source.path);
        if (mounted) _addPoster(url);
        return;
      }
      final targetPath = await ImagePathHelper.instance
          .getPersonPhotoPath(_personId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await source.copy(targetPath);
      if (mounted) _addPoster(targetPath);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择图片失败: {e}'.trf({'e': e}));
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final XFile? picked =
          await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      // 先读取原图字节，归一化为 PNG（兼容 HEIC 等格式）后进入裁剪页
      final raw = await File(picked.path).readAsBytes();
      final bytes = await normalizeToPng(raw);
      if (bytes == null) {
        if (mounted) ToastUtil.show(context, '无法识别该图片，请换一张 JPG/PNG 图片'.tr);
        return;
      }
      if (!mounted) return;
      final cropped = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(builder: (_) => AvatarCropPage(imageBytes: bytes)),
      );
      if (cropped == null) return;
      final fileName = 'photo_${DateTime.now().millisecondsSinceEpoch}.png';
      if (UserPrefs().cloudMovieMode) {
        // 云模式：裁剪结果先落临时文件，再传 OSS，行里只存网络 URL
        final tempFile = File('${Directory.systemTemp.path}/$fileName');
        await tempFile.writeAsBytes(cropped);
        final url = await CloudImageUpload.persist(
            logicalPath: 'people/$_personId/$fileName',
            localAbsPath: tempFile.path);
        if (mounted) setState(() => _photoPath = url);
        return;
      }
      final targetPath = await ImagePathHelper.instance
          .getPersonPhotoPath(_personId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(cropped);
      if (mounted) setState(() => _photoPath = targetPath);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择图片失败: {e}'.trf({'e': e}));
    }
  }

  Future<void> _pickPhotoFromUrl({bool asPoster = false}) async {
    String? url;
    final confirmed = await appDialog<bool>(
        context: context,
        builder: (ctx) {
          final urlCtrl = TextEditingController();
          final colors = Theme.of(ctx).colorScheme;
          return AlertDialog(
            backgroundColor: colors.surface,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Text('添加网络图片'.tr,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('请输入图片链接地址'.tr,
                    style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurface.withValues(alpha: 0.6))),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  keyboardType: TextInputType.url,
                  style: TextStyle(fontSize: 14, color: colors.onSurface),
                  decoration: InputDecoration(
                    hintText: 'https://example.com/image.jpg',
                    hintStyle: TextStyle(
                        color: colors.onSurface.withValues(alpha: 0.25)),
                    filled: true,
                    fillColor: colors.surfaceContainerHigh,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('取消'.tr,
                      style: TextStyle(
                          color: colors.onSurface.withValues(alpha: 0.6)))),
              ElevatedButton(
                onPressed: () {
                  url = urlCtrl.text.trim();
                  Navigator.pop(ctx, true);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8)),
                child: Text('确定'.tr),
              ),
            ],
          );
        });
    if (confirmed != true || url == null || url!.isEmpty) return;
    await _downloadPhotoFromUrl(url!, asPoster: asPoster);
  }

  Future<bool> _downloadPhotoFromUrl(String url,
      {bool asPoster = false}) async {
    setState(() => _isDownloading = true);
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1',
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
          'Referer': Uri.parse(url).replace(path: '/').toString(),
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('下载失败: HTTP {code}'.trf({'code': response.statusCode}));
      }

      final contentType = response.headers['content-type'];
      if (contentType != null && !contentType.startsWith('image/')) {
        throw Exception('链接返回的不是图片');
      }
      if (response.bodyBytes.length > 10 * 1024 * 1024) throw Exception('图片太大');

      final fileName =
          '${asPoster ? 'poster' : 'photo'}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      if (UserPrefs().cloudMovieMode) {
        final tempFile = File('${Directory.systemTemp.path}/$fileName');
        await tempFile.writeAsBytes(response.bodyBytes);
        final url = await CloudImageUpload.persist(
            logicalPath: 'people/$_personId/$fileName',
            localAbsPath: tempFile.path);
        if (!mounted) return false;
        if (asPoster) {
          _addPoster(url);
        } else {
          setState(() => _photoPath = url);
        }
        return true;
      }
      final targetPath = await ImagePathHelper.instance
          .getPersonPhotoPath(_personId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(response.bodyBytes);

      if (!mounted) return false;
      if (asPoster) {
        _addPoster(targetPath);
      } else {
        setState(() => _photoPath = targetPath);
      }
      return true;
    } catch (e) {
      debugPrint('头像下载失败: $e');
      if (mounted) ToastUtil.show(context, '下载失败: {e}'.trf({'e': e}));
      return false;
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Widget _buildSectionLabel(String label, ColorScheme colors) {
    return Text(label.tr,
        style: TextStyle(
            fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4)));
  }

  Widget _buildField(String label, TextEditingController ctrl,
      {String hint = '',
      bool required = false,
      ValueChanged<String>? onChanged}) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(required ? '${label.tr} *' : label.tr,
            style: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
        const SizedBox(height: 6),
        TextFormField(
          controller: ctrl,
          style: TextStyle(fontSize: 14, color: colors.onSurface),
          validator: required
              ? (v) => (v == null || v.trim().isEmpty)
                  ? '请输入{label}'.trf({'label': label.tr})
                  : null
              : null,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint.tr,
            hintStyle:
                TextStyle(color: colors.onSurface.withValues(alpha: 0.25)),
            filled: true,
            fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
        ),
      ],
    );
  }

  Widget _buildDateField(String label, DateTime? date,
      ValueChanged<DateTime?> onChanged, ColorScheme colors,
      {bool clearable = false}) {
    final hasDate = date != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.tr,
            style: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? DateTime.now(),
              firstDate: DateTime(1800),
              lastDate: DateTime.now(),
            );
            if (picked != null) onChanged(picked);
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.calendar_today_outlined,
                    size: 14, color: colors.onSurface.withValues(alpha: 0.4)),
                const SizedBox(width: 8),
                Text(
                  hasDate
                      ? '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}'
                      : '选择日期'.tr,
                  style: TextStyle(
                      fontSize: 14,
                      color: hasDate
                          ? colors.onSurface
                          : colors.onSurface.withValues(alpha: 0.25)),
                ),
                const Spacer(),
                if (clearable && hasDate)
                  GestureDetector(
                    onTap: () => onChanged(null),
                    child: Icon(Icons.close,
                        size: 14,
                        color: colors.onSurface.withValues(alpha: 0.3)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChipField(String label, List<String> chips, ColorScheme colors,
      {required VoidCallback onTap}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.tr,
            style: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: chips.isEmpty
                ? Text('点击选择{label}'.trf({'label': label.tr}),
                    style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurface.withValues(alpha: 0.25)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)
                : Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: chips
                        .map((c) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(4)),
                              child: Text(c.tr,
                                  style: TextStyle(
                                      fontSize: 12, color: colors.onSurface)),
                            ))
                        .toList(),
                  ),
          ),
        ),
      ],
    );
  }

  bool _hasContent() {
    if (widget.person != null) return true;
    if (_nameCtrl.text.trim().isNotEmpty) return true;
    if (_summaryCtrl.text.trim().isNotEmpty) return true;
    if (_photoPath != null) return true;
    if (_gender != null || _birthDate != null || _birthPlace != null) {
      return true;
    }
    if (_alternateNames.isNotEmpty || _occupation.isNotEmpty) return true;
    return false;
  }

  Future<bool> _confirmLeave() async {
    if (!_hasContent()) return true;
    final colors = Theme.of(context).colorScheme;
    final result = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('未保存'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('当前内容未保存，确定要离开吗？'.tr,
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr,
                  style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.6)))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('离开'.tr),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<bool> _confirmNameConflict(AppProvider provider) async {
    final matches = findPeopleByAnyName(
      provider.people.where((person) => person.id != widget.person?.id),
      [_nameCtrl.text, ..._alternateNames],
    );
    if (matches.isEmpty) return true;

    final names = matches.map((person) => person.name).join('、');
    return await appDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('名称已被其他人物使用'.tr),
            content: Text('与已有的人物“{names}”共享主名或别名，继续保存可能产生重复人物。'
                .trf({'names': names})),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('返回检查'.tr),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('仍然保存'.tr),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    try {
      final now = DateTime.now();
      final provider = context.read<AppProvider>();
      if (!await _confirmNameConflict(provider) || !mounted) return;

      if (widget.person == null) {
        // 新建
        final person = Person(
          id: _personId,
          name: _nameCtrl.text.trim(),
          gender: _gender,
          birthDate: _birthDate,
          birthPlace: _birthPlace,
          alternateNames: _alternateNames,
          occupation: _occupation,
          summary: _summaryCtrl.text.trim().isEmpty
              ? null
              : _summaryCtrl.text.trim(),
          photoPath: _photoPath,
          photoPaths: _photoPaths,
          createdAt: now,
          updatedAt: now,
        );
        await provider.addPerson(person);
      } else {
        // 编辑
        final updated = widget.person!.copyWith(
          name: _nameCtrl.text.trim(),
          gender: _gender,
          birthDate: _birthDate,
          birthPlace: _birthPlace,
          alternateNames: _alternateNames,
          occupation: _occupation,
          summary: _summaryCtrl.text.trim().isEmpty
              ? null
              : _summaryCtrl.text.trim(),
          photoPath: _photoPath,
          photoPaths: _photoPaths,
          updatedAt: now,
        );
        await provider.updatePerson(updated);
      }

      if (!mounted) return;
      ToastUtil.show(context, widget.person == null ? '添加成功'.tr : '更新成功'.tr);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ToastUtil.show(context, '保存失败: {e}'.trf({'e': e}));
    }
  }
}
