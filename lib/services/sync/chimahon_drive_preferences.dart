import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupPreference.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_app_settings_adapter.dart';
import 'package:mangayomi/services/sync/chimahon_media_sync_selection.dart';
import 'package:mangayomi/services/sync/chimahon_preferences.dart';

/// Projects the portable subset of Chimahon's typed Drive preference operations.
/// The normal three-way merge selects edits. Missing projected rows never grant
/// permission to delete an Android preference or recreate a tombstoned key.
class ChimahonDrivePreferences {
  static const _codec = ChimahonPreferenceCodec();
  static const _manga = ChimahonMediaSyncSelection.mangaPreferenceKey;
  static const _driveManga = 'sync_library_entries';

  // Only the portable settings backed by ChimahonMiningSettingsAdapter.
  // Profiles and their overrides have separate atomic operations in Drive.
  static const _mining = {
    'pref_dictionary_order',
    'pref_dictionary_popup_width',
    'pref_dictionary_popup_height',
    'pref_dictionary_font_size',
    'pref_dictionary_theme_mode',
    'pref_dictionary_eink_mode',
    'pref_dictionary_paginated_scrolling',
    'pref_dictionary_custom_css',
    'pref_dict_show_frequency_harmonic',
    'pref_dict_show_frequency_average',
    'pref_dict_show_pitch_number',
    'pref_dict_show_pitch_text',
    'pref_ocr_engine',
    'reader_ocr_overlay_enabled',
    'reader_ocr_outline_visible',
    'pref_ocr_box_opacity',
    'pref_ocr_box_scale_x',
    'pref_ocr_box_scale_y',
    'pref_ocr_box_scale',
  };

  // An extension can also expose login fields and free-form text. The backup
  // carries no UI definition that would identify a password input. Only
  // exchange known portable selectors from native source_<id> stores.
  static const _sourceSelectors = {
    'enabled',
    'lang',
    'langs',
    'language',
    'languages',
    'preferredlang',
    'preferredlanguage',
    'preferredlanguages',
    'audiolanguage',
    'subtitlelanguage',
    'translatedlanguages',
    'quality',
    'preferredquality',
    'imagequality',
    'videoquality',
    'resolution',
    'preferredresolution',
    'splitpages',
    'splitlongpages',
    'showadult',
    'shownsfw',
    'hidemature',
    'contentrating',
    'contentratings',
    'sort',
    'sortorder',
    'defaultsort',
    'sortby',
  };

  final _app = <String, DrivePreferenceOp>{};
  final _sources = <String, Map<String, DrivePreferenceOp>>{};
  final _opaqueSources = <String>{};

  static bool _validSource(String key) {
    if (!key.startsWith('source_')) return false;
    final id = int.tryParse(key.substring('source_'.length), radix: 10);
    return id != null && key == 'source_$id';
  }

  static bool _supported(String key, {required bool source}) {
    if (source) {
      final normalized = key.toLowerCase().replaceAll(RegExp(r'[_ -]'), '');
      return _sourceSelectors.contains(normalized);
    }
    return ChimahonMediaSyncSelection.preferenceKeys.contains(key) ||
        ChimahonAppSettingsAdapter.supportedKeys.contains(key) ||
        _mining.contains(key);
  }

  void add(DriveDeltaPacket packet) {
    for (final op in packet.appPreferences) {
      // SyncPrefKeyMigration replaced the old library_entries key on Android.
      if (op.key == _manga) continue;
      final key = op.key == _driveManga ? _manga : op.key;
      if (_supported(key, source: false)) _record(_app, key, op);
    }
    for (final group in packet.sourcePreferences) {
      if (!_validSource(group.sourceKey)) continue;
      if (group.unknownFields.isNotEmpty) {
        _opaqueSources.add(group.sourceKey);
        continue;
      }
      final store = _sources.putIfAbsent(group.sourceKey, () => {});
      for (final op in group.prefs) {
        if (_supported(op.key, source: true)) _record(store, op.key, op);
      }
    }
  }

  static void _record(
    Map<String, DrivePreferenceOp> store,
    String key,
    DrivePreferenceOp op,
  ) {
    final old = store[key];
    if (old == null || op.updatedAt >= old.updatedAt) store[key] = op;
  }

  void project(BackupMihon backup) {
    backup.backupPreferences.addAll(_project(_app));
    for (final entry in _sources.entries) {
      if (_opaqueSources.contains(entry.key)) continue;
      final prefs = _project(entry.value);
      if (prefs.isNotEmpty) {
        backup.backupSourcePreferences.add(
          BackupSourcePreferences(sourceKey: entry.key, prefs: prefs),
        );
      }
    }
  }

  static List<BackupPreference> _project(
    Map<String, DrivePreferenceOp> store,
  ) => [
    for (final entry in store.entries)
      if (_read(entry.key, entry.value) case final value?)
        _codec.encode(entry.key, value),
  ];

  static Object? _read(String key, DrivePreferenceOp op) {
    if (op.deleted || op.unknownFields.isNotEmpty) return null;
    if (ChimahonMediaSyncSelection.preferenceKeys.contains(key) &&
        op.type != 'bool') {
      return null;
    }
    switch (op.type) {
      case 'bool':
        return bool.tryParse(op.value);
      case 'int':
        final i = int.tryParse(op.value, radix: 10);
        return i != null && i.toSigned(32) == i ? i : null;
      case 'long':
        final i = int.tryParse(op.value, radix: 10);
        return i == null ? null : Int64(i);
      case 'float':
        final number = double.tryParse(op.value);
        if (number == null || !number.isFinite) return null;
        final rounded = Float32List.fromList([number]).first;
        return rounded.isFinite ? rounded : null;
      case 'string':
        return op.value;
      case 'string_set':
        return op.stringSet.toSet();
      default:
        return null;
    }
  }

  void changes(BackupMihon next, DriveDeltaPacket packet, Int64 now) {
    packet.appPreferences.addAll(
      _changes(next.backupPreferences, _app, now, source: false),
    );
    for (final group in next.backupSourcePreferences) {
      if (!_validSource(group.sourceKey) ||
          _opaqueSources.contains(group.sourceKey) ||
          group.unknownFields.isNotEmpty) {
        continue;
      }
      final edits = _changes(
        group.prefs,
        _sources[group.sourceKey] ?? const {},
        now,
        source: true,
      );
      if (edits.isNotEmpty) {
        packet.sourcePreferences.add(
          DriveSourcePreferencesOp(
            sourceKey: group.sourceKey,
            prefs: edits,
            updatedAt: now,
          ),
        );
      }
    }
  }

  static List<DrivePreferenceOp> _changes(
    Iterable<BackupPreference> preferences,
    Map<String, DrivePreferenceOp> store,
    Int64 now, {
    required bool source,
  }) {
    final edits = <DrivePreferenceOp>[];
    for (final pref in preferences) {
      final key = pref.key;
      if (!_supported(key, source: source) ||
          pref.unknownFields.isNotEmpty ||
          pref.value.unknownFields.isNotEmpty) {
        continue;
      }
      final decoded = _codec.decode(pref);
      final type = switch (decoded.kind) {
        ChimahonPreferenceKind.boolean => 'bool',
        ChimahonPreferenceKind.integer => 'int',
        ChimahonPreferenceKind.longInteger => 'long',
        ChimahonPreferenceKind.floatingPoint => 'float',
        ChimahonPreferenceKind.string => 'string',
        ChimahonPreferenceKind.stringSet => 'string_set',
        ChimahonPreferenceKind.unknown => null,
      };
      if (type == null) continue;
      final value = type == 'long'
          ? Int64(decoded.value as int)
          : decoded.value;
      if (value == null || (value is double && !value.isFinite)) continue;
      // The polymorphic payload is itself a serialized message. A new
      // subtype or an extra nested field cannot be expressed by a scalar op.
      if (_codec.encode(key, value).value != pref.value) continue;
      final prior = store[key];
      if (prior != null) {
        final previous = _read(key, prior);
        if (previous == null ||
            prior.type != type ||
            const DeepCollectionEquality().equals(previous, value) ||
            prior.updatedAt == Int64.MAX_VALUE) {
          continue;
        }
      }
      // These selectors default to true on Chimahon. Mangatan synthesizes
      // them on every projection, even if no device ever changed them.
      if (!source &&
          ChimahonMediaSyncSelection.preferenceKeys.contains(key) &&
          (type != 'bool' || (prior == null && value == true))) {
        continue;
      }
      edits.add(
        DrivePreferenceOp(
          key: !source && key == _manga ? _driveManga : key,
          type: type,
          value: value is Set<String> ? null : value.toString(),
          stringSet: value is Set<String> ? (value.toList()..sort()) : null,
          updatedAt: prior != null && prior.updatedAt >= now
              ? prior.updatedAt + 1
              : now,
        ),
      );
    }
    return edits;
  }
}
