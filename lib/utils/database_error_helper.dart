import 'package:sqflite/sqflite.dart';

const databaseFullMessage = '设备存储空间不足，请清理空间后重试';
const databaseWriteFailedMessage = '操作失败，请重试';

bool isDatabaseFullError(Object error) {
  if (error is DatabaseException) {
    final resultCode = error.getResultCode();
    if (resultCode != null && (resultCode & 0xff) == 13) return true;
  }
  final message = error.toString().toLowerCase();
  return message.contains('sqlite_full') ||
      message.contains('database or disk is full');
}

String databaseWriteErrorMessage(Object error) => isDatabaseFullError(error)
    ? databaseFullMessage
    : databaseWriteFailedMessage;
