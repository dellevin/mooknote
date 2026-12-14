import '../../data/database_helper.dart';
import '../../l10n/app_strings.dart';
import 'cloud_auth_service.dart';
import 'cloud_explore_service.dart';

/// 将本地图库已有的自定义图片名称补推到云端。
class CloudImageAssetSyncService {
  CloudImageAssetSyncService._();
  static final CloudImageAssetSyncService instance =
      CloudImageAssetSyncService._();

  Future<CloudImageAssetResult> uploadLocalToCloud() async {
    if (!CloudAuthService.instance.isLoggedIn) {
      return CloudImageAssetResult(
        success: false,
        message: '登录失效，已切换成本地数据，请重新登录'.tr,
      );
    }
    try {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(
        'image_assets',
        columns: ['path', 'title'],
        where: "title != ''",
      );
      for (final row in rows) {
        await CloudExploreService.instance.saveImageAsset(
          row['path'] as String,
          row['title'] as String,
        );
      }
      return CloudImageAssetResult(success: true, count: rows.length);
    } catch (e) {
      return CloudImageAssetResult(
        success: false,
        message: '图库名称上传失败，请稍后重试'.tr,
      );
    }
  }
}

class CloudImageAssetResult {
  final bool success;
  final String message;
  final int count;

  const CloudImageAssetResult({
    required this.success,
    this.message = '',
    this.count = 0,
  });
}
