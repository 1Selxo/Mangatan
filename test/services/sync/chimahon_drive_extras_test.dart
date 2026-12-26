import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupNovel.pb.dart';
import 'package:mangayomi/models/proto/BackupStatistics.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_drive_extras.dart';
import 'package:mangayomi/services/sync/chimahon_preferences.dart';
import 'package:mangayomi/utils/chimahon_novel_identity.dart';

const _day = '2026-11-20';
const _profiles = 'pref_anki_profiles';
const _active = 'pref_active_profile_id';
const _codec = ChimahonPreferenceCodec();
const _pair = '[{"id":"a","name":"A"},{"id":"b","name":"B"}]';

DriveDeltaPacket _changes(ChimahonDriveExtras log, BackupMihon next) {
  final out = DriveDeltaPacket();
  log.changes(next, out, Int64(5));
  return out;
}

DriveDeltaPacket _settings({
  String json = _pair,
  String active = 'a',
  int time = 8,
}) => DriveDeltaPacket(
  ankiProfiles: DriveAnkiProfilesOp(
    profilesJson: json,
    activeProfileId: active,
    updatedAt: Int64(time),
  ),
);

void main() {
  test('replayed days use maxima, keep absent and empty titles separate and never echo', () {
    final packet = DriveDeltaPacket(
      mangaStats: [
        DriveMangaStatOp(
          dateKey: _day,
          charactersRead: 240,
          readingTime: Int64(123),
        ),
        DriveMangaStatOp(
          dateKey: _day,
          charactersRead: 140,
          readingTime: Int64(900),
        ),
      ],
      ankiStats: [
        DriveAnkiStatOp(
          dateKey: _day,
          profileId: 'p',
          mangaCards: 3,
          animeCards: 7,
        ),
        DriveAnkiStatOp(dateKey: _day, profileId: 'p', novelCards: 4),
        DriveAnkiStatOp(
          dateKey: _day,
          profileId: 'p',
          titleId: '',
          mangaCards: 2,
        ),
      ],
    );
    final log = ChimahonDriveExtras()
      ..add(packet)
      ..add(packet);
    final backup = BackupMihon();
    log.project(backup);
    final manga = backup.backupMangaStats.single;
    expect(manga.charactersRead, 240);
    expect(manga.readingTime, Int64(900));
    final cards = backup.backupAnkiStats;
    expect(cards, hasLength(2));
    expect(cards.first.hasTitleId(), isFalse);
    expect(cards.last.hasTitleId(), isTrue);
    expect(cards.last.titleId, '');
    expect(cards.first.mangaCards, 3);
    expect(cards.first.novelCards, 4);
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());

    manga
      ..charactersRead = 300
      ..readingTime = Int64(50);
    cards.first
      ..mangaCards = 1
      ..novelCards = 10;
    final out = _changes(log, backup);
    expect(out.mangaStats.single.charactersRead, 300);
    expect(out.mangaStats.single.readingTime, Int64(900));
    expect(out.ankiStats.single.mangaCards, 3);
    expect(out.ankiStats.single.novelCards, 10);
    expect(out.ankiStats.single.animeCards, 7);
    log.add(out);
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
  });

  test(
    'private IDs, incomplete source keys and opaque rows stay untouched',
    () {
      final log = ChimahonDriveExtras()
        ..add(
          DriveDeltaPacket(
            mangaStats: [
              DriveMangaStatOp(
                dateKey: _day,
                mangaId: Int64(18),
                charactersRead: 10,
              ),
              DriveMangaStatOp(
                dateKey: _day,
                mangaSource: Int64(8),
                mangaUrl: '/x',
                charactersRead: 80,
              ),
              DriveMangaStatOp(dateKey: _day, charactersRead: 15)
                ..unknownFields.mergeLengthDelimitedField(900, [1]),
            ],
            ankiStats: [
              DriveAnkiStatOp(dateKey: _day, titleId: '18', mangaCards: 4),
              DriveAnkiStatOp(
                dateKey: _day,
                titleDomain: 'manga',
                titleSource: Int64(8),
                titleUrl: '/x',
                mangaCards: 5,
              ),
              DriveAnkiStatOp(dateKey: _day, animeCards: 7),
            ],
          ),
        );
      final backup = BackupMihon();
      log.project(backup);
      expect(backup.backupMangaStats, isEmpty);
      expect(backup.backupAnkiStats, isEmpty);
      backup.backupMangaStats.addAll([
        BackupMangaStats(dateKey: _day, mangaId: Int64(18), charactersRead: 20),
        BackupMangaStats(dateKey: _day, charactersRead: 30),
      ]);
      backup.backupAnkiStats.add(
        BackupAnkiStats(dateKey: _day, titleId: '18', novelCards: 9),
      );
      expect(_changes(log, backup), DriveDeltaPacket.getDefault());
    },
  );

  test('EPUB days, cards and overrides retain the original folder, URL and completed flag', () {
    const title = 'A book';
    final id = ChimahonNovelIdentity.newBookId(title: title);
    final source = Int64(-1501);
    const url = 'local://original folder';
    final packet = _settings()
      ..novelStats.add(
        DriveNovelStatOp(
          novelSource: source,
          novelUrl: url,
          dateKey: _day,
          charactersRead: Int64(60),
          readingTime: Int64(11),
          completedBook: true,
        ),
      )
      ..ankiStats.add(
        DriveAnkiStatOp(
          dateKey: _day,
          titleId: 'original folder',
          novelCards: 4,
          profileId: 'a',
        ),
      )
      ..profileOverrides.add(
        DriveProfileOverrideOp(
          kind: 'novel',
          url: 'original folder',
          profileId: 'a',
          updatedAt: Int64(7),
        ),
      );
    final book = DriveNovelOp(
      source: source,
      url: url,
      title: title,
      localFolder: 'original folder',
    );
    final log = ChimahonDriveExtras()
      ..add(packet)
      ..add(DriveDeltaPacket(novels: [book]));
    final backup = BackupMihon(
      backupNovels: [BackupNovel(id: id, title: title)],
    );
    log.project(backup);
    final day = backup.backupNovels.single.stats.single;
    expect(day.charactersRead, 60);
    expect(day.readingTime, 11);
    expect(backup.backupAnkiStats.single.titleId, id);
    final override = backup.backupPreferences.last;
    expect(override.key, 'pref_dict_profile_novel_$id');
    day.readingTime = 11.9;
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
    day
      ..charactersRead = 4
      ..readingTime = 17.9;
    backup.backupAnkiStats.single.novelCards = 5;
    override.value = _codec.encode(override.key, 'b').value;
    final out = _changes(log, backup);
    final stat = out.novelStats.single;
    expect(stat.novelSource, source);
    expect(stat.novelUrl, url);
    expect(stat.readingTime, Int64(17));
    expect(stat.charactersRead, Int64(60));
    expect(stat.completedBook, isTrue);
    expect(out.ankiStats.single.titleId, 'original folder');
    expect(out.profileOverrides.single.url, 'original folder');
    expect(out.profileOverrides.single.profileId, 'b');

    log.add(
      DriveDeltaPacket(
        novels: [
          DriveNovelOp(
            source: source,
            url: 'local://a different folder',
            title: title,
          ),
        ],
      ),
    );
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
  });

  test(
    'profiles change atomically, preserve Android fields and ignore formatting',
    () {
      const raw =
          '[{"name":"A","id":"a","scanResolution":"word",'
          '"ankiFieldOverwriteModes":{"Front":"skip"}},{"id":"b","name":"B"}]';
      final packet = _settings(json: raw)
        ..profileOverrides.add(
          DriveProfileOverrideOp(
            kind: 'source',
            source: Int64(-23),
            profileId: 'b',
            updatedAt: Int64(12),
          ),
        );
      final log = ChimahonDriveExtras()
        ..add(packet)
        ..add(_settings(active: 'b', time: 2));
      final backup = BackupMihon();
      log.project(backup);
      final prefs = backup.backupPreferences;
      expect(_codec.decode(prefs[1]).value, 'a');
      expect(prefs.last.key, 'pref_dict_profile_source_-23');
      prefs[0] = _codec.encode(_profiles, _pair);
      expect(_changes(log, backup), DriveDeltaPacket.getDefault());

      prefs[1] = _codec.encode(_active, 'b');
      final switched = _changes(log, backup);
      expect(switched.ankiProfiles.profilesJson, raw);
      expect(switched.ankiProfiles.activeProfileId, 'b');
      expect(switched.ankiProfiles.updatedAt, Int64(9));
      prefs[0] = _codec.encode(
        _profiles,
        _pair.replaceFirst('"A"', '"Edited","scanResolution":"character"'),
      );
      prefs[2] = _codec.encode(prefs.last.key, 'a');
      final out = _changes(log, backup);
      final edited = (jsonDecode(out.ankiProfiles.profilesJson) as List).first;
      expect(edited['name'], 'Edited');
      expect(edited['scanResolution'], 'word');
      expect(edited['ankiFieldOverwriteModes']['Front'], 'skip');
      expect(out.profileOverrides.single.updatedAt, Int64(13));
      expect(out.profileOverrides.single.source, Int64(-23));
      expect(out.profileOverrides.single.profileId, 'a');
      expect(out.appPreferences, isEmpty);
    },
  );

  test('tombstones, private title IDs, incomplete sets and unsupported fields stay protected', () {
    final packet = _settings()
      ..profileOverrides.addAll([
        DriveProfileOverrideOp(
          kind: 'source',
          source: Int64(23),
          profileId: '',
          updatedAt: Int64(7),
        ),
        DriveProfileOverrideOp(
          kind: 'source',
          source: Int64(23),
          profileId: 'a',
          updatedAt: Int64(2),
        ),
        DriveProfileOverrideOp(
          kind: 'manga',
          source: Int64(23),
          url: '/x',
          profileId: 'a',
        ),
      ]);
    final log = ChimahonDriveExtras()..add(packet);
    final backup = BackupMihon();
    log.project(backup);
    expect(backup.backupPreferences, hasLength(2));
    backup.backupPreferences.addAll([
      _codec.encode('pref_dict_profile_source_23', 'a'),
      _codec.encode('pref_dict_profile_manga_23', 'a'),
      _codec.encode('pref_dict_profile_novel_23', 'a'),
      _codec.encode('pref_jimaku_api_key', 'unsupported'),
    ]);
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
    for (final raw in [
      '[{"id":"a","name":"A"}]',
      _pair.replaceFirst('"b"', '"a"'),
      _pair.replaceFirst('"A"', '"A","apiKey":"unsupported"'),
      _pair.replaceFirst('"A"', '"A","ankiEnabled":"wrong type"'),
      'not JSON',
    ]) {
      backup.backupPreferences[0] = _codec.encode(_profiles, raw);
      expect(_changes(log, backup), DriveDeltaPacket.getDefault());
    }
    backup.backupPreferences[0] = _codec.encode(_profiles, _pair);
    backup.backupPreferences[1] = _codec.encode(_active, 'missing');
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
    log.add(
      _settings(time: 20)
        ..ankiProfiles.unknownFields.mergeLengthDelimitedField(900, [2]),
    );
    final empty = BackupMihon();
    log.project(empty);
    expect(empty.backupPreferences, isEmpty);
    backup.backupPreferences[1] = _codec.encode(_active, 'b');
    expect(_changes(log, backup), DriveDeltaPacket.getDefault());
  });
}
