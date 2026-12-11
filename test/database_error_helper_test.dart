import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/database_error_helper.dart';
import 'package:sqflite/sqflite.dart';

class _TestDatabaseException extends DatabaseException {
  _TestDatabaseException(super.message, this.code);

  final int? code;

  @override
  int? getResultCode() => code;

  @override
  Object? get result => null;
}

void main() {
  test('recognizes SQLITE_FULL by result code and message', () {
    expect(
      isDatabaseFullError(_TestDatabaseException('write failed', 13)),
      isTrue,
    );
    expect(
      isDatabaseFullError(Exception('database or disk is full SQLITE_FULL')),
      isTrue,
    );
  });

  test('uses a generic message for other write errors', () {
    expect(
      databaseWriteErrorMessage(Exception('another failure')),
      databaseWriteFailedMessage,
    );
  });
}
