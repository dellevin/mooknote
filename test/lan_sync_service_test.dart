import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/sync/backup_service.dart';

void main() {
  group('LAN sync LWW row merge', () {
    test('newer remote timestamp wins', () {
      expect(
        BackupService.remoteRowWins(
            '2026-01-01T00:00:00.000Z', '2026-01-02T00:00:00.000Z'),
        isTrue,
      );
    });

    test('older remote timestamp loses', () {
      expect(
        BackupService.remoteRowWins(
            '2026-01-02T00:00:00.000Z', '2026-01-01T00:00:00.000Z'),
        isFalse,
      );
    });

    test('equal timestamps are the same version and skip duplicate writes', () {
      expect(
        BackupService.remoteRowWins(
            '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z'),
        isFalse,
      );
    });

    test('missing local row always accepts the remote row', () {
      expect(
        BackupService.remoteRowWins(null, '2026-01-01T00:00:00.000Z'),
        isTrue,
      );
    });

    test('missing remote timestamp never overwrites the local row', () {
      expect(
        BackupService.remoteRowWins('2026-01-01T00:00:00.000Z', null),
        isFalse,
      );
    });

    test('unparseable local timestamp accepts the remote row to converge', () {
      expect(
        BackupService.remoteRowWins('not-a-date', '2026-01-01T00:00:00.000Z'),
        isTrue,
      );
    });

    test('unparseable remote timestamp keeps the local row', () {
      expect(
        BackupService.remoteRowWins('2026-01-01T00:00:00.000Z', 'not-a-date'),
        isFalse,
      );
    });
  });
}
