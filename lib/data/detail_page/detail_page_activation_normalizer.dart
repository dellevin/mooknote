import 'package:sqflite/sqflite.dart';

/// Maintains at most one active non-deleted detail-page design per media type.
abstract final class DetailPageActivationNormalizer {
  static const table = 'detail_page_designs';

  static DateTime _instant(Object? value) {
    return DateTime.tryParse(value?.toString() ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static String _fixedUtc(DateTime value) => value.toUtc().toIso8601String();

  static int compareRows(Map<String, Object?> a, Map<String, Object?> b) {
    final byTime =
        _instant(b['updated_at']).compareTo(_instant(a['updated_at']));
    if (byTime != 0) return byTime;
    return a['id'].toString().compareTo(b['id'].toString());
  }

  static bool incomingWins(
    String incomingUpdatedAt,
    String incomingId,
    String currentUpdatedAt,
    String currentId,
  ) {
    final byTime =
        _instant(incomingUpdatedAt).compareTo(_instant(currentUpdatedAt));
    if (byTime != 0) return byTime > 0;
    return incomingId.compareTo(currentId) < 0;
  }

  /// Returns a timestamp strictly later than every non-deleted design of [mediaType].
  static Future<String> nextTimestamp(
    DatabaseExecutor db,
    String mediaType, {
    DateTime? atLeast,
  }) async {
    var latest = (atLeast ?? DateTime.now()).toUtc();
    final rows = await db.query(
      table,
      columns: ['updated_at'],
      where: 'media_type = ? AND is_deleted = 0',
      whereArgs: [mediaType],
    );
    for (final row in rows) {
      final value =
          DateTime.tryParse(row['updated_at']?.toString() ?? '')?.toUtc();
      if (value != null && value.isAfter(latest)) latest = value;
    }
    return _fixedUtc(latest.add(const Duration(microseconds: 1)));
  }

  /// Prepares one sync row while preserving the partial unique index.
  /// Must be called in the same transaction as the following upsert.
  static Future<Map<String, dynamic>> prepareIncoming(
    DatabaseExecutor db,
    Map<String, dynamic> row,
  ) async {
    final prepared = Map<String, dynamic>.from(row);
    final active = prepared['is_active'] == 1 || prepared['is_active'] == true;
    final deleted =
        prepared['is_deleted'] == 1 || prepared['is_deleted'] == true;
    if (deleted) {
      prepared['is_active'] = 0;
      return prepared;
    }
    if (!active) return prepared;

    final mediaType = prepared['media_type']?.toString() ?? '';
    final id = prepared['id']?.toString() ?? '';
    final current = await db.query(
      table,
      columns: ['id', 'updated_at'],
      where: 'media_type = ? AND is_active = 1 AND is_deleted = 0 AND id <> ?',
      whereArgs: [mediaType, id],
    );
    if (current.isEmpty) return prepared;
    current.sort(compareRows);

    final winner = current.first;
    final incomingUpdatedAt = prepared['updated_at']?.toString() ?? '';
    if (incomingWins(
      incomingUpdatedAt,
      id,
      winner['updated_at'].toString(),
      winner['id'].toString(),
    )) {
      final repairTimestamp = await nextTimestamp(
        db,
        mediaType,
        atLeast: _instant(incomingUpdatedAt),
      );
      await db.update(
        table,
        {'is_active': 0, 'updated_at': repairTimestamp},
        where:
            'media_type = ? AND is_active = 1 AND is_deleted = 0 AND id <> ?',
        whereArgs: [mediaType, id],
      );
    } else {
      prepared['is_active'] = 0;
      prepared['updated_at'] = await nextTimestamp(
        db,
        mediaType,
        atLeast: _instant(incomingUpdatedAt),
      );
    }
    return prepared;
  }

  /// Repairs duplicate active states after a complete merge batch.
  /// Zero active designs is valid when the user switches back to a legacy style.
  static Future<void> normalize(DatabaseExecutor db,
      {String? mediaType}) async {
    final types = mediaType == null
        ? await db.rawQuery(
            'SELECT DISTINCT media_type FROM $table WHERE is_deleted = 0',
          )
        : [
            <String, Object?>{'media_type': mediaType}
          ];
    for (final typeRow in types) {
      final type = typeRow['media_type']?.toString() ?? '';
      final rows = await db.query(
        table,
        columns: ['id', 'updated_at', 'is_active'],
        where: 'media_type = ? AND is_deleted = 0',
        whereArgs: [type],
      );
      if (rows.isEmpty) continue;
      final active = rows.where((row) => row['is_active'] == 1).toList()
        ..sort(compareRows);
      if (active.isEmpty) continue;
      final winner = active.first;
      final winnerId = winner['id'].toString();
      final winnerTime = _instant(winner['updated_at']);
      final strictlyNewest = rows
          .where((row) => row['id'].toString() != winnerId)
          .every((row) => winnerTime.isAfter(_instant(row['updated_at'])));
      if (active.length == 1 && strictlyNewest) continue;

      final loserTimestamp = await nextTimestamp(db, type);
      final winnerTimestamp = _fixedUtc(
        _instant(loserTimestamp).add(const Duration(microseconds: 1)),
      );
      for (final row in rows) {
        final shouldBeActive = row['id'].toString() == winnerId;
        final isActive = row['is_active'] == 1;
        if (!shouldBeActive && !isActive) continue;
        await db.update(
          table,
          {
            'is_active': shouldBeActive ? 1 : 0,
            'updated_at': shouldBeActive ? winnerTimestamp : loserTimestamp,
          },
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
  }
}
