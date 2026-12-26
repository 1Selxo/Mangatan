import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupPreference.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_drive_preferences.dart';
import 'package:mangayomi/services/sync/chimahon_media_sync_selection.dart';
import 'package:mangayomi/services/sync/chimahon_preferences.dart';

const _codec = ChimahonPreferenceCodec();

DrivePreferenceOp _op(String key, String type, String value, {int time = 1}) =>
    DrivePreferenceOp(
      key: key,
      type: type,
      value: value,
      updatedAt: Int64(time),
    );

void main() {
  test(
    'maps the new Chimahon library switch and respects per-key timestamps',
    () {
      final prefs = ChimahonDrivePreferences()
        ..add(
          DriveDeltaPacket(
            appPreferences: [
              _op('sync_library_entries', 'bool', 'false', time: 5),
              _op('anime_entries', 'bool', 'false'),
              _op('sync_novels', 'bool', 'false'),
            ],
          ),
        )
        ..add(
          DriveDeltaPacket(
            appPreferences: [
              _op('library_entries', 'bool', 'true', time: 6),
              _op('sync_library_entries', 'bool', 'true', time: 3),
              _op('anime_entries', 'bool', 'true'),
            ],
          ),
        );
      final merged = BackupMihon();
      prefs.project(merged);
      final selection = ChimahonMediaSyncSelection.fromPreferences(
        merged.backupPreferences,
      );
      expect(selection.manga, isFalse);
      expect(selection.anime, isTrue);
      expect(selection.novels, isFalse);
      final packet = DriveDeltaPacket();
      prefs.changes(
        selection.copyWith(manga: true).withBackedPreferences(merged),
        packet,
        Int64(4),
      );
      final edit = packet.appPreferences.single;
      expect(edit.key, 'sync_library_entries');
      expect(edit.type, 'bool');
      expect(edit.value, 'true');
      expect(edit.updatedAt, Int64(6));
      expect(edit.deleted, isFalse);
    },
  );

  test('omitted true media defaults leave the log empty', () {
    final packet = DriveDeltaPacket();
    ChimahonDrivePreferences().changes(
      const ChimahonMediaSyncSelection().withBackedPreferences(BackupMihon()),
      packet,
      Int64(2),
    );
    expect(packet.appPreferences, isEmpty);
  });

  test(
    'preserves Android types and ignores spelling and set ordering changes',
    () {
      final prefs = ChimahonDrivePreferences()
        ..add(
          DriveDeltaPacket(
            appPreferences: [
              _op('pref_theme_mode_key', 'string', 'DARK'),
              _op('download_slots', 'int', '3'),
              _op('pref_player_speed', 'float', '1.10'),
              _op('pref_ocr_engine', 'string', 'local'),
            ],
            sourcePreferences: [
              DriveSourcePreferencesOp(
                sourceKey: 'source_42',
                prefs: [
                  DrivePreferenceOp(
                    key: 'languages',
                    type: 'string_set',
                    stringSet: ['ja', 'fr'],
                  ),
                  _op('quality', 'long', '4096'),
                ],
              ),
            ],
          ),
        );
      final merged = BackupMihon();
      prefs.project(merged);
      final values = ChimahonSettingsPayload.fromBackup(
        merged.backupPreferences,
      );
      expect(values['pref_theme_mode_key'], 'DARK');
      expect(values['download_slots'], 3);
      expect(values['pref_player_speed'], closeTo(1.1, 0.00001));
      expect(values['pref_ocr_engine'], 'local');

      final source = merged.backupSourcePreferences.single;
      expect(source.sourceKey, 'source_42');
      expect(
        _codec.decode(source.prefs.last).kind,
        ChimahonPreferenceKind.longInteger,
      );
      source.prefs[0] = _codec.encode('languages', {'fr', 'ja'});
      final packet = DriveDeltaPacket();
      prefs.changes(merged, packet, Int64(10));
      expect(packet.appPreferences, isEmpty);
      expect(packet.sourcePreferences, isEmpty);

      source.prefs[0] = _codec.encode('languages', {'ja', 'en'});
      prefs.changes(merged, packet, Int64(10));
      final group = packet.sourcePreferences.single;
      expect(group.sourceKey, 'source_42');
      expect(group.updatedAt, Int64(10));
      expect(group.prefs.single.key, 'languages');
      expect(group.prefs.single.type, 'string_set');
      expect(group.prefs.single.stringSet, ['en', 'ja']);
      expect(group.prefs.single.updatedAt, Int64(10));
    },
  );

  test(
    'preserves unknown, malformed and deleted preferences in the original log',
    () {
      final prefs = ChimahonDrivePreferences()
        ..add(
          DriveDeltaPacket(
            appPreferences: [
              _op('download_slots', 'int', '3'),
              _op('download_slots', 'int', '', time: 7)..deleted = true,
              _op('download_slots', 'int', '2', time: 6),
              _op('pref_ocr_engine', 'future_type', 'value'),
              _op('pref_player_speed', 'float', 'NaN'),
              _op('pref_show_page_number_key', 'bool', 'bad'),
              _op('pref_default_intro_length', 'int', '2147483648'),
            ],
          ),
        );
      final merged = BackupMihon();
      prefs.project(merged);
      expect(merged.backupPreferences, isEmpty);
      merged.backupPreferences.addAll([
        _codec.encode('download_slots', 1),
        _codec.encode('pref_ocr_engine', 'local'),
        _codec.encode('pref_player_speed', 1.0),
        _codec.encode('pref_show_page_number_key', false),
        _codec.encode('pref_default_intro_length', 2),
      ]);
      final result = DriveDeltaPacket();
      prefs.changes(merged, result, Int64(100));
      expect(result.appPreferences, isEmpty);
    },
  );

  test(
    'credentials, unrecognized source stores and unmodeled keys stay private',
    () {
      const keys = [
        '__PRIVATE_option',
        '__APP_STATE_cursor',
        'auth_token',
        'password',
        'pref_jimaku_api_key',
        'connection_sync_client_api_key',
        'unrecognized_key',
      ];
      final remote = [for (final key in keys) _op(key, 'string', 'mock')];
      final prefs = ChimahonDrivePreferences()
        ..add(
          DriveDeltaPacket(
            appPreferences: remote,
            sourcePreferences: [
              DriveSourcePreferencesOp(sourceKey: 'source_42', prefs: remote),
              DriveSourcePreferencesOp(
                sourceKey: 'invalid',
                prefs: [_op('enabled', 'bool', 'true')],
              ),
            ],
          ),
        );
      final merged = BackupMihon();
      prefs.project(merged);
      expect(merged.backupPreferences, isEmpty);
      expect(merged.backupSourcePreferences, isEmpty);
      final local = [for (final key in keys) _codec.encode(key, 'local')];
      merged.backupPreferences.addAll(local);
      merged.backupSourcePreferences.addAll([
        BackupSourcePreferences(sourceKey: 'source_42', prefs: local),
        BackupSourcePreferences(
          sourceKey: 'invalid',
          prefs: [_codec.encode('enabled', false)],
        ),
      ]);
      final result = DriveDeltaPacket();
      prefs.changes(merged, result, Int64(100));
      expect(result.appPreferences, isEmpty);
      expect(result.sourcePreferences, isEmpty);
    },
  );
}
