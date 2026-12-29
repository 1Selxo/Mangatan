import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/services/mihon_source_ids.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupPreference.pb.dart';
import 'package:mangayomi/services/fetch_sources_list.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:mangayomi/services/mihon_launch_refresh_memory.dart';
import 'package:mangayomi/services/mihon_source_preferences.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/sync/chimahon_source_preferences_adapter.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/utils/ascii_json.dart';
import 'package:mangayomi/models/settings.dart';

/// The launch refresh. It skips the extensions nothing has changed for
/// since the last one (see [MihonLaunchRefreshMemory]).
final refreshInstalledMihonFactorySourcesProvider =
    FutureProvider<MihonFactoryRefreshResult>(
      (ref) => refreshInstalledMihonFactorySources(ref, skipUnchanged: true),
    );

final _successfullyRefreshedFactoryGroups = Expando<Set<String>>();

class MihonFactoryReconcileResult {
  const MihonFactoryReconcileResult({
    this.sourcesByNativeId = const {},
    this.created = 0,
    this.updated = 0,
    this.unavailable = 0,
    this.rebound = 0,
    this.detached = 0,
  });

  final Map<String, Source> sourcesByNativeId;
  final int created;
  final int updated;
  final int unavailable;
  final int rebound;
  final int detached;

  MihonFactoryReconcileResult operator +(MihonFactoryReconcileResult other) =>
      MihonFactoryReconcileResult(
        sourcesByNativeId: {...sourcesByNativeId, ...other.sourcesByNativeId},
        created: created + other.created,
        updated: updated + other.updated,
        unavailable: unavailable + other.unavailable,
        rebound: rebound + other.rebound,
        detached: detached + other.detached,
      );
}

class MihonFactoryRefreshResult {
  const MihonFactoryRefreshResult({
    this.groupsReconciled = 0,
    this.reconciliation = const MihonFactoryReconcileResult(),
    this.unresolvedGroups = 0,
  });

  final int groupsReconciled;
  final MihonFactoryReconcileResult reconciliation;
  final int unresolvedGroups;
}

/// Refreshes the children exposed by installed Mihon source factories.
///
/// Factory extensions can derive their children from preferences. Jellyfin,
/// for example, exposes one source per configured server/library. A Chimahon
/// restore updates those preferences without visiting the extension screen,
/// so discovery must also run as part of restore before native source IDs can
/// be rebound to local [Source] rows.
Future<MihonFactoryRefreshResult> refreshInstalledMihonFactorySources(
  Ref ref, {
  Iterable<BackupSourcePreferences> remoteSourcePreferences = const [],
  bool replacePresentPreferences = false,
  Set<String>? requiredNativeSourceIds,
  Set<int> changedPreferenceSourceIds = const {},
  bool skipUnchanged = false,
}) async {
  final totalWatch = Stopwatch()..start();
  final candidates =
      (await isar.sources
              .filter()
              .isAddedEqualTo(true)
              .sourceCodeLanguageEqualTo(SourceCodeLanguage.mihon)
              .findAll())
          .where(
            (source) =>
                source.sourceCodeLanguage == SourceCodeLanguage.mihon &&
                source.isAdded == true &&
                source.sourceCode?.isNotEmpty == true &&
                mihonSourceMetadata(source) != null,
          )
          .toList(growable: false);
  final groups = <String, List<Source>>{};
  for (final source in candidates) {
    groups.putIfAbsent(mihonExtensionGroupKey(source), () => []).add(source);
  }
  // At launch, only the extensions something changed for since the last
  // refresh: asking every one again uploaded every APK and loaded every
  // extension on the bridge for the same answers.
  MihonLaunchRefreshMemory? memory;
  var skipped = 0;
  final bridge =
      settingsRepository.fieldOrNull((s) => s.extensionServerPathProperty()) ??
      '';
  if (skipUnchanged &&
      requiredNativeSourceIds == null &&
      remoteSourcePreferences.isEmpty &&
      !replacePresentPreferences) {
    memory = await MihonLaunchRefreshMemory.load(
      await StorageProvider().getDatabaseDirectory(),
    );
    groups.removeWhere((key, sources) {
      final unchanged = memory!.isUnchanged(key, sources, bridge);
      if (unchanged) skipped++;
      return unchanged;
    });
  }
  final refreshedGroups = _successfullyRefreshedFactoryGroups[isar] ??=
      <String>{};
  var requiredIds = const <String>{};
  var knownRequiredIds = const <String>{};
  if (requiredNativeSourceIds != null) {
    requiredIds = {
      ...requiredNativeSourceIds,
      for (final preferences in remoteSourcePreferences)
        if (preferences.sourceKey.startsWith('source_'))
          preferences.sourceKey.substring('source_'.length),
    };
    knownRequiredIds = <String>{};
    final changedPreferenceGroups = <String>{};
    for (final source in candidates) {
      final nativeId = mihonSourceMetadata(source)?.sourceId;
      if (nativeId != null && requiredIds.contains(nativeId)) {
        knownRequiredIds.add(nativeId);
      }
      if (source.id case final localId?
          when changedPreferenceSourceIds.contains(localId)) {
        changedPreferenceGroups.add(mihonExtensionGroupKey(source));
      }
    }
    final hasUnknownRequiredIds = knownRequiredIds.length != requiredIds.length;
    // Changed values need their owning factory refreshed so the JVM receives
    // them and preference-derived children are reconciled. An unknown native
    // ID can belong to any installed factory, but a group already queried for
    // the current installed source code cannot reveal it on every later sync.
    groups.removeWhere(
      (key, sources) =>
          !changedPreferenceGroups.contains(key) &&
          (!hasUnknownRequiredIds ||
              refreshedGroups.contains(_factoryRefreshFingerprint(sources))),
    );
  }

  if (groups.isEmpty) {
    return const MihonFactoryRefreshResult();
  }
  final client = MClient.init(reqcopyWith: {'useDartHttpClient': true});
  var reconciledGroups = 0;
  var unresolvedGroups = 0;
  var aggregate = const MihonFactoryReconcileResult();
  var passes = 0;
  var bridgeMicroseconds = 0;
  var preferenceMicroseconds = 0;
  var descriptorMicroseconds = 0;
  var reconciliationMicroseconds = 0;
  const sourcePreferencesAdapter = ChimahonSourcePreferencesAdapter();

  Future<void> refreshGroup(List<Source> sources) async {
    sources.sort((left, right) {
      final active =
          (right.isActive == true ? 1 : 0) - (left.isActive == true ? 1 : 0);
      if (active != 0) return active;
      return (left.id ?? 0).compareTo(right.id ?? 0);
    });
    var template = sources.first;
    var groupReconciled = false;
    var groupFailed = false;
    var refreshedSources = sources;
    try {
      final bridgeWatch = Stopwatch()..start();
      final proxyServer = await prepareMihonBridge(ref, template);
      bridgeWatch.stop();
      bridgeMicroseconds += bridgeWatch.elapsedMicroseconds;
      for (var pass = 0; pass < 3; pass++) {
        passes++;
        // The first pass works on the rows just read; a later one re-reads
        // the group, which the pass before may have grown. Each row carries
        // its whole APK, so reading them again is not free.
        final currentGroup = pass == 0
            ? sources
            : (await isar.sources
                      .filter()
                      .sourceCodeUrlEqualTo(template.sourceCodeUrl)
                      .findAll())
                  .where(
                    (source) => belongsToSameMihonExtension(template, source),
                  )
                  .toList();
        if (currentGroup.isEmpty) break;
        template = currentGroup.firstWhere(
          (source) => source.id == template.id,
          orElse: () => currentGroup.first,
        );

        // New factory children have no local schema yet. Query it first so a
        // deferred Chimahon store can be decoded and persisted for that child.
        final preferenceWatch = Stopwatch()..start();
        for (final source in currentGroup) {
          final persisted = loadPersistedMihonSourcePreferences(isar, source);
          final fresh = await fetchPreferencesDalvik(
            client,
            source,
            proxyServer,
            preferences: persisted,
            preferenceApplyMode: replacePresentPreferences
                ? MihonPreferenceApplyMode.replacePresent
                : MihonPreferenceApplyMode.bootstrap,
          );
          if (fresh == null) {
            // A descriptor response alone says nothing about a failed schema
            // request. Leave this group eligible for the next launch.
            groupFailed = true;
            continue;
          }
          final merged = mergeMihonPreferenceValues(fresh, persisted);
          final encoded = asciiJson(
            jsonEncode(
              merged.map((preference) => preference.toJson()).toList(),
            ),
          );
          // Unchanged on almost every launch; a write would store the APK
          // again for nothing.
          if (encoded == source.preferenceList) continue;
          await dbWriteQueue.run(
            () => isar.writeTxn(() async {
              // A slow JVM response can arrive after an uninstall, a preference
              // edit or a pin change. Only amend the matching, current row.
              final current = await isar.sources.get(source.id!);
              if (current == null ||
                  current.isAdded != source.isAdded ||
                  current.sourceCode != source.sourceCode ||
                  current.preferenceList != source.preferenceList ||
                  !belongsToSameMihonExtension(source, current)) {
                throw StateError('Source changed during preference refresh');
              }
              await isar.sources.put(current..preferenceList = encoded);
            }),
          );
          source.preferenceList = encoded;
        }
        if (remoteSourcePreferences.isNotEmpty) {
          await sourcePreferencesAdapter.importIntoAsync(
            database: isar,
            sourcePreferences: remoteSourcePreferences,
            candidateSources: currentGroup,
          );
        }
        preferenceWatch.stop();
        preferenceMicroseconds += preferenceWatch.elapsedMicroseconds;

        final descriptorWatch = Stopwatch()..start();
        final descriptors = await fetchMihonFactoryDescriptors(
          currentGroup,
          preferencesFor: (source) =>
              loadPersistedMihonSourcePreferences(isar, source),
          fetch: (source, preferences) => fetchMihonSourceDescriptors(
            client,
            source,
            proxyServer,
            preferences: preferences,
            preferenceApplyMode: replacePresentPreferences
                ? MihonPreferenceApplyMode.replacePresent
                : MihonPreferenceApplyMode.bootstrap,
          ),
        );
        descriptorWatch.stop();
        descriptorMicroseconds += descriptorWatch.elapsedMicroseconds;
        if (descriptors == null || descriptors.isEmpty) {
          groupFailed = true;
          break;
        }
        final descriptorIds = descriptors.map((item) => item.id).toSet();
        final currentDescriptorIds = {
          for (final source in currentGroup)
            if (mihonSourceMetadata(source) case final metadata?
                when metadata.factoryAvailable)
              metadata.sourceId,
        };
        final reconciliationWatch = Stopwatch()..start();
        // Read the accumulator after the await. Other factory workers can
        // finish while this one is inside the database transaction.
        final result = await reconcileMihonFactorySources(
          template,
          descriptors,
        );
        aggregate += result;
        refreshedSources = currentGroup;
        reconciliationWatch.stop();
        reconciliationMicroseconds += reconciliationWatch.elapsedMicroseconds;
        groupReconciled = true;
        if (currentDescriptorIds.length == descriptorIds.length &&
            currentDescriptorIds.containsAll(descriptorIds)) {
          break;
        }
      }
    } on Object catch (error) {
      groupFailed = true;
      AppLogger.log(
        'Mihon factory refresh failed for '
        '${mihonExtensionGroupKey(template)}: $error',
        logLevel: LogLevel.warning,
      );
    }
    if (groupReconciled) {
      reconciledGroups++;
    } else {
      unresolvedGroups++;
    }
    if (groupFailed && groupReconciled) unresolvedGroups++;
    if (!groupFailed && groupReconciled) {
      refreshedGroups.add(_factoryRefreshFingerprint(refreshedSources));
      memory?.remember(
        mihonExtensionGroupKey(template),
        refreshedSources,
        bridge,
      );
    } else {
      memory?.forget(mihonExtensionGroupKey(template));
    }
  }

  await _forEachConcurrent(
    groups.values.toList(growable: false),
    concurrency: 8,
    action: refreshGroup,
  );
  await memory?.save();
  totalWatch.stop();
  AppLogger.log(
    'Mihon factory refresh performance: '
    'total=${_milliseconds(totalWatch.elapsedMicroseconds)}ms '
    'groups=${groups.length} unchangedSkipped=$skipped '
    'passes=$passes concurrency=8 '
    'requiredIds=${requiredIds.length} '
    'knownRequiredIds=${knownRequiredIds.length} '
    'changedPreferenceSources=${changedPreferenceSourceIds.length} '
    'bridgeWork=${_milliseconds(bridgeMicroseconds)}ms '
    'preferenceWork=${_milliseconds(preferenceMicroseconds)}ms '
    'descriptorWork=${_milliseconds(descriptorMicroseconds)}ms '
    'reconciliationWork=${_milliseconds(reconciliationMicroseconds)}ms',
    logLevel: LogLevel.debug,
  );
  return MihonFactoryRefreshResult(
    groupsReconciled: reconciledGroups,
    reconciliation: aggregate,
    unresolvedGroups: unresolvedGroups,
  );
}

/// A sources request applies the selected child's preferences, then rebuilds
/// and returns the *entire* factory. A multilingual APK without preferences
/// needs only one successful request, even if it exposes dozens of children.
/// Retain the original order for settings-bearing children and fall through
/// to another child when an earlier request couldn't resolve the factory.
Future<List<MihonSourceDescriptor>?> fetchMihonFactoryDescriptors(
  List<Source> sources, {
  required List<SourcePreference> Function(Source) preferencesFor,
  required Future<List<MihonSourceDescriptor>?> Function(
    Source,
    List<SourcePreference>,
  )
  fetch,
}) async {
  List<MihonSourceDescriptor>? result;
  for (final source in sources) {
    final preferences = preferencesFor(source);
    if (preferences.isEmpty && result != null) continue;
    final refreshed = await fetch(source, preferences);
    if (refreshed != null && refreshed.isNotEmpty) {
      result = refreshed;
    } else if (preferences.isNotEmpty) {
      // Earlier descriptors predate this child's settings. Using those could
      // detach a library that becomes visible only after applying its login.
      return null;
    }
  }
  return result;
}

Future<void> _forEachConcurrent<T>(
  List<T> values, {
  required int concurrency,
  required Future<void> Function(T value) action,
}) async {
  var next = 0;
  Future<void> worker() async {
    while (next < values.length) {
      final index = next++;
      await action(values[index]);
    }
  }

  await Future.wait([
    for (
      var workerIndex = 0;
      workerIndex < concurrency && workerIndex < values.length;
      workerIndex++
    )
      worker(),
  ]);
}

String _milliseconds(int microseconds) =>
    (microseconds / Duration.microsecondsPerMillisecond).toStringAsFixed(2);

String _factoryRefreshFingerprint(List<Source> sources) {
  final template = sources.first;
  final sourceCode = template.sourceCode ?? '';
  return '${mihonExtensionGroupKey(template)}\u0000'
      '${sourceCode.length}\u0000${sourceCode.hashCode}';
}

Future<MihonFactoryReconcileResult> reconcileMihonFactorySources(
  Source template,
  List<MihonSourceDescriptor> descriptors, {
  Future<void> Function()? beforeReconciliationWrite,
}) async {
  if (template.sourceCodeLanguage != SourceCodeLanguage.mihon ||
      descriptors.isEmpty) {
    return const MihonFactoryReconcileResult();
  }

  final packageName = mihonSourceMetadata(template)?.packageName ?? '';
  final extensionName = mihonSourceMetadata(template)?.extensionName;
  final packageLang = mihonSourceMetadata(template)?.packageLang;
  final group = await isar.sources
      .filter()
      .sourceCodeUrlEqualTo(template.sourceCodeUrl)
      .findAll();
  final groupSources = group
      .where((source) => belongsToSameMihonExtension(template, source))
      .toList();
  final groupSourcesById = <int, Source>{
    for (final source in groupSources)
      if (source.id != null) source.id!: source,
  };
  final storedTemplate = groupSourcesById[template.id];
  if (template.isAdded == true &&
      (storedTemplate?.isAdded != true ||
          storedTemplate?.sourceCode != template.sourceCode)) {
    throw StateError('Extension changed during factory discovery');
  }
  final groupSourceIds = groupSourcesById.keys.toSet();
  final byNativeId = <String, Source>{};
  for (final source in groupSources) {
    final metadata = mihonSourceMetadata(source);
    if (metadata != null) byNativeId[metadata.sourceId] = source;
  }
  // A child stored under another address than the template (an older
  // catalog write moved it) is still this extension's: update it rather
  // than replace it with a new row of the same id, which lost its
  // preferences and pinned state.
  final ids = descriptors.every((d) => byNativeId.containsKey(d.id))
      ? null
      : await MihonSourceIds.load(isar, template.itemType);
  final strayIds = [
    for (final descriptor in descriptors)
      if (!byNativeId.containsKey(descriptor.id)) ids!.resolve(descriptor.id),
  ];
  if (strayIds.isNotEmpty) {
    final strays = await isar.sources.getAll(strayIds);
    for (final stray in strays) {
      final metadata = stray == null ? null : mihonSourceMetadata(stray);
      if (stray == null ||
          metadata == null ||
          metadata.packageName != packageName) {
        continue;
      }
      byNativeId[metadata.sourceId] = stray;
    }
  }
  final descriptorIds = descriptors.map((descriptor) => descriptor.id).toSet();
  final now = DateTime.now().millisecondsSinceEpoch;
  final updates = <Source>[];
  // Only sources that changed are written. Each write stores the whole APK
  // again and wakes every screen watching the sources table, and this runs
  // for every installed extension on every launch.
  final writes = <Source>[];
  String fingerprint(Source source) => [
    source.name,
    source.lang,
    source.baseUrl,
    source.isActive,
    source.additionalParams,
    source.isObsolete,
    source.sourceCodeUrl,
  ].join('\u0000');
  final previous = {
    for (final source in {...groupSources, ...byNativeId.values})
      source.id: fingerprint(source),
  };
  var created = 0;
  var updated = 0;
  var unavailable = 0;

  for (final descriptor in descriptors) {
    final existing = byNativeId[descriptor.id];
    if (existing != null) {
      final metadata = mihonSourceMetadata(existing);
      final before = fingerprint(existing);
      existing
        ..name = descriptor.name
        ..lang = descriptor.lang
        ..baseUrl = descriptor.baseUrl
        ..isActive = metadata?.factoryAvailable == false
            ? true
            : existing.isActive
        ..additionalParams = encodeMihonSourceMetadata(
          sourceId: descriptor.id,
          packageName: packageName,
          extensionName: extensionName,
          packageLang: packageLang,
        )
        ..isObsolete = false;
      // A row moved to another address by an older catalog write, still
      // holding this APK, takes the extension's address back.
      if (existing.sourceCode == template.sourceCode) {
        existing.sourceCodeUrl = template.sourceCodeUrl;
      }
      updates.add(existing);
      if (fingerprint(existing) != before) {
        writes.add(existing..updatedAt = now);
        updated++;
      }
      continue;
    }

    final child = Source()
      ..id = ids!.resolve(descriptor.id)
      ..name = descriptor.name
      ..baseUrl = descriptor.baseUrl
      ..lang = descriptor.lang
      ..isActive = true
      ..isAdded = true
      ..isPinned = false
      ..isNsfw = template.isNsfw
      ..sourceCode = template.sourceCode
      ..sourceCodeUrl = template.sourceCodeUrl
      ..typeSource = template.typeSource
      ..iconUrl = template.iconUrl
      ..isFullData = template.isFullData
      ..hasCloudflare = template.hasCloudflare
      ..lastUsed = false
      ..dateFormat = template.dateFormat
      ..dateFormatLocale = template.dateFormatLocale
      ..apiUrl = template.apiUrl
      ..version = template.version
      ..versionLast = template.versionLast
      ..headers = template.headers
      ..supportLatest = template.supportLatest
      ..filterList = template.filterList
      ..preferenceList = null
      ..itemType = template.itemType
      ..appMinVerReq = template.appMinVerReq
      ..additionalParams = encodeMihonSourceMetadata(
        sourceId: descriptor.id,
        packageName: packageName,
        extensionName: extensionName,
        packageLang: packageLang,
      )
      ..isLocal = false
      ..isObsolete = false
      ..sourceCodeLanguage = SourceCodeLanguage.mihon
      ..notes = template.notes
      ..repo = template.repo
      ..updatedAt = now;
    updates.add(child);
    writes.add(child);
    created++;
  }

  for (final source in groupSources) {
    final nativeId = mihonSourceMetadata(source)?.sourceId;
    if (nativeId != null && !descriptorIds.contains(nativeId)) {
      final metadata = mihonSourceMetadata(source);
      final before = fingerprint(source);
      source
        ..isActive = false
        ..additionalParams = encodeMihonSourceMetadata(
          sourceId: nativeId,
          packageName: metadata?.packageName ?? packageName,
          factoryAvailable: false,
          extensionName: metadata?.extensionName ?? extensionName,
          packageLang: metadata?.packageLang ?? packageLang,
        );
      updates.add(source);
      if (fingerprint(source) != before) writes.add(source..updatedAt = now);
      unavailable++;
    }
  }

  final reconciledByNativeId = <String, Source>{
    for (final source in updates)
      if (mihonSourceMetadata(source) case final metadata?
          when metadata.factoryAvailable)
        metadata.sourceId: source,
  };
  final mangaUpdates =
      <
        ({
          int id,
          int? sourceId,
          String? source,
          String? lang,
          String? mihonSourceId,
        })
      >[];
  // Titles restored or synced before their extension was installed carry
  // neither id, only the source's name and a placeholder language. Bind them
  // by name when exactly one installed source anywhere has that name.
  final reconciledIds = {
    ...groupSourceIds,
    for (final source in updates)
      if (source.id != null) source.id!,
  };
  final installedNameCounts = <String, int>{};
  void countName(String? name) {
    if (name == null) return;
    final key = name.toLowerCase();
    installedNameCounts[key] = (installedNameCounts[key] ?? 0) + 1;
  }

  // Other extensions' installed sources, as stored; this extension's, as
  // reconciled above (new factory children are not stored yet).
  (await isar.sources
          .filter()
          .isAddedEqualTo(true)
          .not()
          .anyOf(reconciledIds, (q, int id) => q.idEqualTo(id))
          .nameProperty()
          .findAll())
      .forEach(countName);
  reconciledByNativeId.values.map((source) => source.name).forEach(countName);
  final reconciledByName = <String, Source>{
    for (final source in reconciledByNativeId.values)
      if (source.name case final name?
          when installedNameCounts[name.toLowerCase()] == 1)
        name.toLowerCase(): source,
  };
  // A full library read here decoded every title, including custom cover
  // bytes, once per installed extension. Keep the three paths below: local
  // membership, native-id rebinding, and name-only backup restoration.
  final candidates = await isar.mangas
      .filter()
      .anyOf(descriptorIds, (q, String id) => q.mihonSourceIdEqualTo(id))
      .or()
      .anyOf(groupSourceIds, (q, int id) => q.sourceIdEqualTo(id))
      .or()
      .group(
        (q) => q
            .sourceIdIsNull()
            .mihonSourceIdIsNull()
            .sourceIsNotNull()
            .not()
            .isLocalArchiveEqualTo(true),
      )
      .findAll();
  for (final manga in candidates) {
    final mangaId = manga.id;
    if (mangaId == null) continue;
    var nativeId = manga.mihonSourceId;
    var sourceId = manga.sourceId;
    var source = manga.source;
    var lang = manga.lang;
    var changed = false;
    if (nativeId == null && sourceId != null) {
      final priorSource = groupSourcesById[sourceId];
      nativeId = priorSource == null
          ? null
          : mihonSourceMetadata(priorSource)?.sourceId;
      changed = nativeId != null;
    }
    if (nativeId == null &&
        sourceId == null &&
        manga.isLocalArchive != true &&
        source != null) {
      final byName = reconciledByName[source.toLowerCase()];
      if (byName != null && byName.itemType == manga.itemType) {
        nativeId = mihonSourceMetadata(byName)?.sourceId;
        changed = nativeId != null;
      }
    }
    final target = nativeId == null ? null : reconciledByNativeId[nativeId];
    final priorSourceBelongsToGroup = groupSourceIds.contains(sourceId);
    if (target == null || manga.itemType != target.itemType) {
      if (nativeId != null && priorSourceBelongsToGroup && sourceId != null) {
        sourceId = null;
        changed = true;
      }
    } else {
      changed =
          changed ||
          sourceId != target.id ||
          source != target.name ||
          lang != target.lang;
      sourceId = target.id;
      source = target.name;
      lang = target.lang;
    }
    if (changed) {
      mangaUpdates.add((
        id: mangaId,
        sourceId: sourceId,
        source: source,
        lang: lang,
        mihonSourceId: nativeId,
      ));
    }
  }

  await beforeReconciliationWrite?.call();
  if (writes.isNotEmpty || mangaUpdates.isNotEmpty) {
    await dbWriteQueue.run(
      () => isar.writeTxn(() async {
        if (writes.isNotEmpty) {
          final current = await isar.sources.getAll([
            for (final write in writes) write.id!,
          ]);
          for (var i = 0; i < writes.length; i++) {
            final write = writes[i];
            final row = current[i];
            final before = previous[write.id];
            if (before == null && row == null) continue; // New child.
            if (before == null ||
                row == null ||
                row.isAdded != write.isAdded ||
                row.sourceCode != write.sourceCode ||
                fingerprint(row) != before) {
              throw StateError('Source changed during factory discovery');
            }
            // Preserve edits to fields the factory doesn't own (pins, user
            // preferences, update notices) while applying its descriptor.
            writes[i] = row
              ..name = write.name
              ..lang = write.lang
              ..baseUrl = write.baseUrl
              ..additionalParams = write.additionalParams
              ..isActive = write.isActive
              ..isObsolete = write.isObsolete
              ..sourceCodeUrl = write.sourceCodeUrl
              ..updatedAt = write.updatedAt;
          }
          await isar.sources.putAll(writes);
        }
        if (mangaUpdates.isEmpty) return;
        final currentMangas = await isar.mangas.getAll(
          mangaUpdates.map((update) => update.id).toList(growable: false),
        );
        final rebinding = <Manga>[];
        for (var index = 0; index < mangaUpdates.length; index++) {
          final manga = currentMangas[index];
          if (manga == null) continue;
          final update = mangaUpdates[index];
          manga
            ..sourceId = update.sourceId
            ..source = update.source
            ..lang = update.lang
            ..mihonSourceId = update.mihonSourceId;
          rebinding.add(manga);
        }
        if (rebinding.isNotEmpty) await isar.mangas.putAll(rebinding);
      }),
    );
  }
  final detached = mangaUpdates
      .where(
        (update) => update.sourceId == null && update.mihonSourceId != null,
      )
      .length;
  final rebound = mangaUpdates.length - detached;
  return MihonFactoryReconcileResult(
    sourcesByNativeId: Map.unmodifiable(reconciledByNativeId),
    created: created,
    updated: updated,
    unavailable: unavailable,
    rebound: rebound,
    detached: detached,
  );
}
