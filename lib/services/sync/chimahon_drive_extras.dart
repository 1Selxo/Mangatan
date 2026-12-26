import 'dart:convert';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupNovel.pb.dart';
import 'package:mangayomi/models/proto/BackupPreference.pb.dart';
import 'package:mangayomi/models/proto/BackupStatistics.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/statistics/immersion_stats_models.dart';
import 'package:mangayomi/services/sync/chimahon_preferences.dart';
import 'package:mangayomi/utils/chimahon_novel_identity.dart';

const _profilesKey = 'pref_anki_profiles';
const _activeKey = 'pref_active_profile_id';
const _sourcePrefix = 'pref_dict_profile_source_';
const _novelPrefix = 'pref_dict_profile_novel_';
const _codec = ChimahonPreferenceCodec();
final _localSource = Int64(-1501);

/// Portable statistics and atomic Anki profile operations in a Drive log.
/// Device-local manga/anime row IDs have no mapping in BackupMihon. Never
/// reuse them as local IDs or fold their counts into the untitled bucket.
class ChimahonDriveExtras {
  final _stats = _DailyStats();
  final _books = <String, DriveNovelOp>{};
  final _overrides = <(String, Int64, String), DriveProfileOverrideOp>{};
  DriveAnkiProfilesOp? _profiles;

  void add(DriveDeltaPacket packet) {
    for (final book in packet.novels) {
      if (book.source != _localSource || !book.url.startsWith('local://')) {
        continue;
      }
      final old = _books[book.url];
      if (old == null || book.updatedAt >= old.updatedAt) {
        _books[book.url] = book;
      }
    }
    for (final row in packet.mangaStats) {
      if (row.mangaId != 0 || row.hasMangaSource() || row.hasMangaUrl()) {
        continue;
      }
      _stats.read(
        null,
        row.dateKey,
        row.charactersRead,
        row.readingTime.toInt(),
        opaque: row.unknownFields.isNotEmpty,
      );
    }
    for (final row in packet.novelStats) {
      if (row.novelSource != _localSource) continue;
      _stats.read(
        row.novelUrl,
        row.dateKey,
        row.charactersRead.toInt(),
        row.readingTime.toInt(),
        completed: row.completedBook,
        opaque: row.unknownFields.isNotEmpty,
      );
    }
    for (final row in packet.ankiStats) {
      if (row.hasTitleDomain() || row.hasTitleSource() || row.hasTitleUrl()) {
        continue;
      }
      _stats.mine(
        row.dateKey,
        row.profileId,
        row.hasTitleId() ? row.titleId : null,
        row.mangaCards,
        row.novelCards,
        anime: row.animeCards,
        opaque: row.unknownFields.isNotEmpty,
      );
    }
    if (packet.hasAnkiProfiles() &&
        (_profiles == null ||
            packet.ankiProfiles.updatedAt >= _profiles!.updatedAt)) {
      _profiles = packet.ankiProfiles;
    }
    for (final op in packet.profileOverrides) {
      if (op.kind != 'source' && op.kind != 'novel') continue;
      final key = (op.kind, op.source, op.url);
      final old = _overrides[key];
      if (old == null || op.updatedAt >= old.updatedAt) _overrides[key] = op;
    }
  }

  _Profiles? get _current {
    final op = _profiles;
    if (op == null || op.unknownFields.isNotEmpty) return null;
    return _Profiles.parse(op.profilesJson, op.activeProfileId);
  }

  void project(BackupMihon backup) {
    final books = _BookKeys(backup, _books.values);
    for (final MapEntry(key: (url, day), value: counts)
        in _stats.readings.entries) {
      if (counts == null) continue;
      if (url == null) {
        backup.backupMangaStats.add(
          BackupMangaStats(
            dateKey: day,
            mangaId: Int64.ZERO,
            charactersRead: counts.characters,
            readingTime: Int64(counts.time),
          ),
        );
      } else {
        books.byUrl[url]?.stats.add(
          BackupNovelStat(
            dateKey: day,
            charactersRead: counts.characters,
            readingTime: counts.time.toDouble(),
          ),
        );
      }
    }
    for (final MapEntry(key: (day, profile, title), value: cards)
        in _stats.cards.entries) {
      if (cards == null || (cards.manga == 0 && cards.novel == 0)) continue;
      final id = books.localId(title);
      if (title != null && id == null) continue;
      backup.backupAnkiStats.add(
        BackupAnkiStats(
          dateKey: day,
          profileId: profile,
          titleId: id,
          mangaCards: cards.manga,
          novelCards: cards.novel,
        ),
      );
    }

    final profiles = _current;
    if (profiles == null) return;
    backup.backupPreferences.addAll([
      _codec.encode(_profilesKey, _profiles!.profilesJson),
      _codec.encode(_activeKey, profiles.active),
    ]);
    for (final op in _overrides.values) {
      if (op.unknownFields.isNotEmpty ||
          !profiles.byId.containsKey(op.profileId)) {
        continue;
      }
      if (op.kind == 'source' && op.source != 0 && op.url.isEmpty) {
        backup.backupPreferences.add(
          _codec.encode('$_sourcePrefix${op.source}', op.profileId),
        );
      } else if (op.kind == 'novel' && op.source == 0 && op.url.isNotEmpty) {
        final id = books.localId(op.url);
        if (id != null) {
          backup.backupPreferences.add(
            _codec.encode('$_novelPrefix$id', op.profileId),
          );
        }
      }
    }
  }

  void changes(BackupMihon next, DriveDeltaPacket out, Int64 now) {
    final books = _BookKeys(next, [..._books.values, ...out.novels]);
    _stats.changes(next, books, out);

    final prior = _current;
    if (_profiles != null && prior == null) return;
    final prefs = <String, String?>{};
    for (final pref in next.backupPreferences) {
      final key = pref.key;
      if (key == _profilesKey ||
          key == _activeKey ||
          key.startsWith(_sourcePrefix) ||
          key.startsWith(_novelPrefix)) {
        prefs[key] = prefs.containsKey(key) ? null : _stringValue(pref);
      }
    }
    final profiles = _Profiles.parse(prefs[_profilesKey], prefs[_activeKey]);
    if (profiles == null) return;
    // The local exporter synthesizes a default profile on a fresh install.
    if (prior == null &&
        profiles.byId.length == 1 &&
        profiles.active == 'mangatan-default') {
      return;
    }
    if (prior != null &&
        !profiles.byId.keys.toSet().containsAll(prior.byId.keys)) {
      return; // A partial projection cannot delete an Android profile.
    }
    final changed = prior == null || !profiles.sameContent(prior);
    if (changed || profiles.active != prior.active) {
      final time = _timestamp(_profiles?.updatedAt, now);
      if (time == null) return;
      out.ankiProfiles = DriveAnkiProfilesOp(
        profilesJson: changed
            ? profiles.encode(prior)
            : _profiles!.profilesJson,
        activeProfileId: profiles.active,
        updatedAt: time,
      );
    }

    for (final MapEntry(key: key, value: profile) in prefs.entries) {
      if (profile == null || !profiles.byId.containsKey(profile)) continue;
      final DriveProfileOverrideOp op;
      if (key.startsWith(_sourcePrefix)) {
        final source = int.tryParse(
          key.substring(_sourcePrefix.length),
          radix: 10,
        );
        if (source == null || source == 0 || key != '$_sourcePrefix$source') {
          continue;
        }
        op = DriveProfileOverrideOp(
          kind: 'source',
          source: Int64(source),
          url: '',
        );
      } else if (key.startsWith(_novelPrefix)) {
        final folder = books.folder(key.substring(_novelPrefix.length));
        if (folder == null || folder.isEmpty) continue;
        op = DriveProfileOverrideOp(
          kind: 'novel',
          source: Int64.ZERO,
          url: folder,
        );
      } else {
        continue;
      }
      final old = _overrides[(op.kind, op.source, op.url)];
      if (old != null &&
          (old.unknownFields.isNotEmpty ||
              old.profileId.trim().isEmpty ||
              old.profileId == profile)) {
        continue;
      }
      final time = _timestamp(old?.updatedAt, now);
      if (time == null) continue;
      out.profileOverrides.add(
        op
          ..profileId = profile
          ..updatedAt = time,
      );
    }
  }

  static String? _stringValue(BackupPreference pref) {
    if (pref.unknownFields.isNotEmpty) return null;
    final value = _codec.decode(pref).value;
    return value is String && _codec.encode(pref.key, value) == pref
        ? value
        : null;
  }

  static Int64? _timestamp(Int64? before, Int64 now) {
    if (before == Int64.MAX_VALUE) return null;
    return before != null && before >= now ? before + 1 : now;
  }
}

/// Match the local EPUB projection only when a single Drive folder and a
/// single projected book share the same stable identity. Keep the original
/// URL for reading days and the original folder for Anki/override keys.
class _BookKeys {
  _BookKeys(BackupMihon backup, Iterable<DriveNovelOp> entries) {
    final books = <String, DriveNovelOp?>{};
    for (final row in entries) {
      if (row.source != _localSource || !row.url.startsWith('local://')) {
        continue;
      }
      final folder = row.url.substring('local://'.length);
      if (folder.trim().isEmpty || folder.contains('/')) continue;
      final id = ChimahonNovelIdentity.stableIdOrNull(
        title: row.title,
        author: row.author,
        fallbackId: folder,
      )!;
      books[id] =
          books.containsKey(id) ||
              row.unknownFields.isNotEmpty ||
              row.totalChapters > 1 ||
              (row.hasLocalFolder() && row.localFolder != folder)
          ? null
          : row;
    }
    final local = backup.backupNovels.groupListsBy((book) => book.id);
    for (final MapEntry(key: id, value: matches) in local.entries) {
      final row = books[id];
      if (row == null || matches.length != 1) continue;
      byUrl[row.url] = matches.single;
      _folders[id] = row.url.substring('local://'.length);
    }
  }

  final byUrl = <String, BackupNovel>{};
  final _folders = <String, String>{};

  // Empty title IDs and absent title IDs are separate buckets. A numeric ID
  // could be a private SQLite primary key, even on a row with novel cards.
  String? localId(String? folder) {
    if (folder == null || folder.isEmpty) return folder;
    if (int.tryParse(folder) != null) return null;
    return byUrl['local://$folder']?.id;
  }

  String? folder(String? id) {
    if (id == null || id.isEmpty) return id;
    final folder = _folders[id];
    return folder != null && int.tryParse(folder) == null ? folder : null;
  }
}

typedef _Reading = ({int characters, int time, bool completed});
typedef _Cards = ({int manga, int novel, int anime});

/// A repeated day is a cumulative count. Android merges each counter by
/// maximum and keeps a completed book completed. A null value blocks edits
/// to a row with unsupported fields or an unrepresentable counter.
class _DailyStats {
  final readings = <(String?, String), _Reading?>{};
  final cards = <(String, String, String?), _Cards?>{};

  static bool _validDay(String day) {
    final date = parseStatsDateKey(day);
    return date != null && statsDateKey(date) == day;
  }

  void read(
    String? url,
    String day,
    int characters,
    int time, {
    bool completed = false,
    required bool opaque,
  }) {
    if (!_validDay(day)) return;
    final key = (url, day);
    final old = readings[key];
    if (old == null && readings.containsKey(key)) return;
    if (opaque ||
        characters < 0 ||
        characters > 0x7fffffff ||
        time < 0 ||
        (url != null && time > 0x1fffffffffffff)) {
      readings[key] = null;
      return;
    }
    readings[key] = (
      characters: max(characters, old?.characters ?? 0),
      time: max(time, old?.time ?? 0),
      completed: completed || (old?.completed ?? false),
    );
  }

  void mine(
    String day,
    String profile,
    String? title,
    int manga,
    int novel, {
    int anime = 0,
    required bool opaque,
  }) {
    if (!_validDay(day)) return;
    final key = (day, profile, title);
    final old = cards[key];
    if (old == null && cards.containsKey(key)) return;
    if (opaque ||
        manga < 0 ||
        novel < 0 ||
        anime < 0 ||
        (title != null && title.isNotEmpty && (manga != 0 || anime != 0))) {
      cards[key] = null;
      return;
    }
    cards[key] = (
      manga: max(manga, old?.manga ?? 0),
      novel: max(novel, old?.novel ?? 0),
      anime: max(anime, old?.anime ?? 0),
    );
  }

  void changes(BackupMihon next, _BookKeys books, DriveDeltaPacket out) {
    final merged = _DailyStats()
      ..readings.addAll(readings)
      ..cards.addAll(cards);
    for (final row in next.backupMangaStats) {
      if (row.mangaId != 0) continue;
      merged.read(
        null,
        row.dateKey,
        row.charactersRead,
        row.readingTime.toInt(),
        opaque: row.unknownFields.isNotEmpty,
      );
    }
    for (final entry in books.byUrl.entries) {
      for (final row in entry.value.stats) {
        if (!row.readingTime.isFinite || row.readingTime < 0) continue;
        // The Drive schema uses whole seconds, truncated by Chimahon.
        merged.read(
          entry.key,
          row.dateKey,
          row.charactersRead,
          row.readingTime.toInt(),
          opaque: row.unknownFields.isNotEmpty,
        );
      }
    }
    for (final MapEntry(key: key, value: counts) in merged.readings.entries) {
      if (counts == null ||
          counts == readings[key] ||
          (counts.characters == 0 && counts.time == 0)) {
        continue;
      }
      final (url, day) = key;
      if (url == null) {
        out.mangaStats.add(
          DriveMangaStatOp(
            dateKey: day,
            mangaId: Int64.ZERO,
            charactersRead: counts.characters,
            readingTime: Int64(counts.time),
          ),
        );
      } else {
        out.novelStats.add(
          DriveNovelStatOp(
            novelSource: _localSource,
            novelUrl: url,
            dateKey: day,
            charactersRead: Int64(counts.characters),
            readingTime: Int64(counts.time),
            completedBook: counts.completed,
          ),
        );
      }
    }
    for (final row in next.backupAnkiStats) {
      final title = books.folder(row.hasTitleId() ? row.titleId : null);
      if (row.hasTitleId() && title == null) continue;
      merged.mine(
        row.dateKey,
        row.profileId,
        title,
        row.mangaCards,
        row.novelCards,
        opaque: row.unknownFields.isNotEmpty,
      );
    }
    for (final MapEntry(key: key, value: counts) in merged.cards.entries) {
      if (counts == null ||
          counts == cards[key] ||
          (counts.manga == 0 && counts.novel == 0)) {
        continue;
      }
      final (day, profile, title) = key;
      out.ankiStats.add(
        DriveAnkiStatOp(
          dateKey: day,
          profileId: profile,
          titleId: title,
          mangaCards: counts.manga,
          novelCards: counts.novel,
          animeCards: counts.anime,
        ),
      );
    }
  }
}

/// Profiles are one last-writer-wins value. Reject incomplete or opaque sets
/// as a unit so the active ID can never refer to a dropped profile.
class _Profiles {
  _Profiles(this.byId, this.active);

  final Map<String, Map<String, dynamic>> byId;
  final String active;

  static _Profiles? parse(String? raw, String? active) {
    if (raw == null || active == null || active.trim().isEmpty) return null;
    try {
      final rows = jsonDecode(raw);
      if (rows is! List) return null;
      final byId = <String, Map<String, dynamic>>{};
      for (final row in rows) {
        if (row is! Map<String, dynamic>) return null;
        final id = row['id'];
        if (id is! String ||
            id.trim().isEmpty ||
            byId.containsKey(id) ||
            row['name'] is! String) {
          return null;
        }
        for (final entry in row.entries) {
          final value = entry.value;
          final valid = switch (entry.key) {
            'id' ||
            'name' ||
            'ankiDeck' ||
            'ankiModel' ||
            'ankiTags' ||
            'ankiDupScope' ||
            'ankiDupAction' ||
            'ankiCropMode' ||
            'dictionaryCollapseMode' ||
            'languageCode' ||
            'ankiCropPreset' ||
            'scanResolution' ||
            'searchResolution' => value is String,
            'ankiEnabled' ||
            'ankiDupCheck' ||
            'ankiSyncOnCreate' => value is bool,
            'dictionaryOrder' || 'enabledDictionaries' =>
              value is List && value.every((v) => v is String),
            'ankiFieldMap' => value is String && _stringMap(jsonDecode(value)),
            'dictionaryCategories' ||
            'dictionaryDisplayModes' ||
            'ankiFieldOverwriteModes' => _stringMap(value),
            _ => false,
          };
          if (!valid) return null;
        }
        byId[id] = row;
      }
      return byId.containsKey(active) ? _Profiles(byId, active) : null;
    } on FormatException {
      return null;
    }
  }

  static bool _stringMap(Object? value) =>
      value is Map && value.values.every((v) => v is String);

  // Compare the supported values after the same defaulting as the importer.
  // Dictionary membership and field mappings are independent of JSON order.
  Iterable<Object> get _content => byId.values.map((row) {
    final profile = ChimahonLanguageProfile.fromJson(row);
    return {
      ...profile.toJson(),
      'ankiFieldMap': profile.ankiFieldMap,
      'ankiTags': profile.ankiTags
          .split(RegExp(r'[\s,]+'))
          .where((tag) => tag.isNotEmpty),
      'enabledDictionaries': profile.enabledDictionaries,
      'dictionaryCategories':
          profile.dictionaryCategories ?? const <String, String>{},
    };
  });

  bool sameContent(_Profiles other) =>
      const DeepCollectionEquality().equals(_content, other._content);

  // These Android-only fields can be present in an older local backup.
  // Only the current Drive value is authoritative for them.
  static const _androidOnly = {
    'ankiCropPreset',
    'ankiFieldOverwriteModes',
    'scanResolution',
    'searchResolution',
  };

  String encode(_Profiles? prior) => jsonEncode([
    for (final entry in byId.entries)
      {
        ...?prior?.byId[entry.key],
        for (final field in entry.value.entries)
          if (!_androidOnly.contains(field.key)) field.key: field.value,
      },
  ]);
}
