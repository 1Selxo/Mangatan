import 'package:mangayomi/services/hoshidicts/dictionary_names.dart';
import 'package:mangayomi/services/mining/anki_markers.dart';
import 'package:mangayomi/services/mining/mining_models.dart';

/// The storage values and Anki markers match Chimahon's profile format.
enum DictionaryCategory {
  none('None'),
  monolingual('Monolingual'),
  bilingual('Bilingual'),
  exclude('Exclude');

  const DictionaryCategory(this.label);
  final String label;

  static DictionaryCategory parse(Object? value) =>
      values.firstWhere((item) => item.name == value, orElse: () => none);

  static Map<String, String> fromJson(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String &&
            (entry.key as String).trim().isNotEmpty &&
            parse(entry.value) != none)
          entry.key as String: entry.value as String,
    };
  }
}

/// A Chimahon-compatible language profile. Dictionary order, enabled state,
/// lookup language, and Anki mining configuration move together when profiles
/// are switched.
class DictionaryProfile {
  const DictionaryProfile({
    required this.id,
    required this.name,
    this.languageCode = 'ja',
    this.anki = const AnkiMiningProfile(),
    this.dictionaryOrder = const [],
    this.dictionaryCategories = const {},
    this.enabledDictionaries = const {},
    this.dictionaryCollapseMode = 'expand_all',
    this.dictionaryDisplayModes = const {},
    this.duplicateAction = 'prevent',
    this.cropMode = 'full',
  });

  factory DictionaryProfile.fromJson(Map<dynamic, dynamic> json) {
    return DictionaryProfile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Default',
      // Chimahon deliberately permits an empty language (not eligible for
      // automatic matching) and future BCP-47 codes unknown to this build.
      languageCode: json['languageCode']?.toString() ?? '',
      anki: AnkiMiningProfile.fromJson(
        json['anki'] is Map ? json['anki'] as Map : null,
      ),
      dictionaryOrder: _stringList(json['dictionaryOrder']),
      dictionaryCategories: DictionaryCategory.fromJson(
        json['dictionaryCategories'],
      ),
      enabledDictionaries: _stringList(json['enabledDictionaries']).toSet(),
      dictionaryCollapseMode:
          json['dictionaryCollapseMode']?.toString() ?? 'expand_all',
      dictionaryDisplayModes: _stringMap(json['dictionaryDisplayModes']),
      duplicateAction: json['duplicateAction']?.toString() ?? 'prevent',
      cropMode: json['cropMode']?.toString() ?? 'full',
    );
  }

  final String id;
  final String name;
  final String languageCode;
  final AnkiMiningProfile anki;
  final List<String> dictionaryOrder;
  final Map<String, String> dictionaryCategories;

  /// Reconcile dated titles with installed names once, keeping categories
  /// for dictionaries that are only installed on another device.
  Map<String, String> categoriesFor(Iterable<String> installed) {
    final names = installed.toSet();
    final aligned = <String, String>{};
    for (final entry in dictionaryCategories.entries) {
      if (names.contains(entry.key)) {
        aligned[entry.key] = entry.value;
      } else {
        final matches = matchInstalledDictionaryNames([entry.key], names);
        if (matches.isEmpty) aligned[entry.key] = entry.value;
        for (final match in matches) {
          aligned.putIfAbsent(match, () => entry.value);
        }
      }
    }
    return aligned;
  }

  /// Empty means every installed dictionary is enabled, matching Chimahon.
  final Set<String> enabledDictionaries;
  final String dictionaryCollapseMode;
  final Map<String, String> dictionaryDisplayModes;
  final String duplicateAction;
  final String cropMode;

  AnkiScreenshotMode get screenshotMode =>
      AnkiScreenshotMode.fromWireValue(cropMode);

  bool isDictionaryEnabled(String name) =>
      enabledDictionaries.isEmpty || enabledDictionaries.contains(name);

  /// The installed dictionaries this profile actually enables. Stale names
  /// (from another device or an older revision) are matched by identity, and
  /// a set that matches nothing enables everything; see
  /// [resolveEnabledDictionaryNames].
  Set<String> effectiveEnabledDictionaries(Iterable<String> installed) =>
      resolveEnabledDictionaryNames(enabledDictionaries, installed);

  /// Toggling off the last dictionary would store an empty set, which means
  /// all dictionaries. Keep the last selection instead.
  DictionaryProfile withDictionaryEnabled(
    String name,
    bool enabled, {
    required Iterable<String> installed,
  }) {
    final names = installed.toSet();
    if (!names.contains(name)) return this;
    final active = effectiveEnabledDictionaries(names);
    if (active.contains(name) == enabled || (!enabled && active.length == 1)) {
      return this;
    }
    enabled ? active.add(name) : active.remove(name);
    return copyWith(
      enabledDictionaries: active.length == names.length ? {} : active,
    );
  }

  /// Applies Chimahon's profile update when a dictionary is imported.
  ///
  /// [installedBefore] lists the dictionaries installed before this import.
  /// Their effective state is written out by name so that adding the new
  /// title to a stale set (one matching nothing, which enables everything)
  /// cannot narrow lookups down to the new dictionary alone.
  DictionaryProfile withInstalledDictionary(
    String name, {
    Iterable<String> installedBefore = const [],
  }) {
    if (name.isEmpty || dictionaryOrder.contains(name)) return this;
    return copyWith(
      dictionaryOrder: [...dictionaryOrder, name],
      enabledDictionaries: enabledDictionaries.isEmpty
          ? enabledDictionaries
          : {
              ...enabledDictionaries,
              ...resolveEnabledDictionaryNames(
                enabledDictionaries,
                installedBefore,
              ),
              name,
            },
    );
  }

  /// Removes every profile reference to a deleted dictionary. This prevents
  /// stale enable/collapse state from returning if the title is reinstalled.
  DictionaryProfile withoutDictionary(String name) => copyWith(
    dictionaryOrder: dictionaryOrder
        .where((dictionary) => dictionary != name)
        .toList(growable: false),
    enabledDictionaries: {...enabledDictionaries}..remove(name),
    dictionaryDisplayModes: {...dictionaryDisplayModes}..remove(name),
    dictionaryCategories: {...dictionaryCategories}..remove(name),
  );

  DictionaryProfile copyWith({
    String? id,
    String? name,
    String? languageCode,
    AnkiMiningProfile? anki,
    List<String>? dictionaryOrder,
    Map<String, String>? dictionaryCategories,
    Set<String>? enabledDictionaries,
    String? dictionaryCollapseMode,
    Map<String, String>? dictionaryDisplayModes,
    String? duplicateAction,
    String? cropMode,
  }) {
    return DictionaryProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      languageCode: languageCode ?? this.languageCode,
      anki: anki ?? this.anki,
      dictionaryOrder: dictionaryOrder ?? this.dictionaryOrder,
      dictionaryCategories: dictionaryCategories ?? this.dictionaryCategories,
      enabledDictionaries: enabledDictionaries ?? this.enabledDictionaries,
      dictionaryCollapseMode:
          dictionaryCollapseMode ?? this.dictionaryCollapseMode,
      dictionaryDisplayModes:
          dictionaryDisplayModes ?? this.dictionaryDisplayModes,
      duplicateAction: duplicateAction ?? this.duplicateAction,
      cropMode: cropMode ?? this.cropMode,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'languageCode': languageCode,
    'anki': anki.toJson(),
    'dictionaryOrder': dictionaryOrder,
    'dictionaryCategories': dictionaryCategories,
    'enabledDictionaries': enabledDictionaries.toList(),
    'dictionaryCollapseMode': dictionaryCollapseMode,
    'dictionaryDisplayModes': dictionaryDisplayModes,
    'duplicateAction': duplicateAction,
    'cropMode': cropMode,
  };

  static List<String> _stringList(Object? value) => value is Iterable
      ? value.map((item) => item.toString()).toList(growable: false)
      : const [];

  static Map<String, String> _stringMap(Object? value) => value is Map
      ? value.map((key, item) => MapEntry(key.toString(), item.toString()))
      : const {};
}
