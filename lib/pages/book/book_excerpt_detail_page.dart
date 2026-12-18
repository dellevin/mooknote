import 'package:flutter/material.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/markdown_link.dart';

/// 单条书摘详情，与摘抄编辑页分开，点击卡片时只阅读内容。
class BookExcerptDetailPage extends StatelessWidget {
  final BookExcerpt excerpt;
  final String bookTitle;
  final String? coverPath;

  const BookExcerptDetailPage({
    super.key,
    required this.excerpt,
    required this.bookTitle,
    this.coverPath,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = excerpt.excerptAt;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('书摘详情'.tr),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (coverPath != null && coverPath!.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: FadeInLocalImage(
                      path: coverPath,
                      width: 52,
                      height: 72,
                      fit: BoxFit.cover,
                      errorWidget: Icon(Icons.menu_book_outlined,
                          color: colors.onSurface.withValues(alpha: 0.4)),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    bookTitle.isEmpty ? '关联作品已删除'.tr : bookTitle,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (excerpt.chapter.isNotEmpty) ...[
              Text(excerpt.chapter,
                  style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurface.withValues(alpha: 0.6))),
              const SizedBox(height: 8),
            ],
            Text(
              '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}',
              style: TextStyle(
                  fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4)),
            ),
            const SizedBox(height: 24),
            MarkdownLinkText(
              data: excerpt.content,
              style:
                  TextStyle(fontSize: 16, height: 1.8, color: colors.onSurface),
            ),
            if (excerpt.comment.isNotEmpty) ...[
              const SizedBox(height: 24),
              Divider(color: colors.outlineVariant.withValues(alpha: 0.4)),
              const SizedBox(height: 16),
              Text(excerpt.comment,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.8,
                      color: colors.onSurface.withValues(alpha: 0.65))),
            ],
          ],
        ),
      ),
    );
  }
}
