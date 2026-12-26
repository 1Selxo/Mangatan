import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart';
import 'package:mangayomi/models/proto/BackupExtensionRepos.pb.dart';
import 'package:mangayomi/models/proto/BackupExtensionStore.pb.dart';
import 'package:mangayomi/models/proto/BackupFeed.pb.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupSavedSearch.pb.dart';
import 'package:mangayomi/models/proto/BackupSearchHistory.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_anime_repo_identity.dart';
import 'package:mangayomi/services/sync/chimahon_feed_identity.dart';

typedef _Search = (Int64, String);
typedef _Feed = (Int64, bool, String);

/// The backup has one manga search/feed collection and one anime repo list.
/// Other domains stay in the original Drive files. No repository is contacted
/// or installed here.
class ChimahonDriveCatalogue {
  final _stores = <String, DriveExtensionStoreOp>{};
  final _repos = <String, DriveExtensionRepoOp>{};
  final _searches = <_Search, DriveSavedSearchOp>{};
  final _feeds = <_Feed, DriveFeedOp>{};
  final _history = <(String, String), DriveSearchHistoryOp>{};

  void add(DriveDeltaPacket packet) {
    for (final row in packet.extensionStores) {
      _latest(_stores, row.indexUrl, row, (v) => v.updatedAt);
    }
    for (final row in packet.extensionRepos) {
      if (row.domain != 'anime') continue;
      _latest(_repos, row.baseUrl, row, (v) => v.updatedAt);
    }
    for (final row in packet.savedSearches) {
      if (row.domain != 'manga') continue;
      _latest(_searches, (row.source, row.name), row, (v) => v.updatedAt);
    }
    for (final row in packet.feeds) {
      if (row.domain != 'manga') continue;
      final key = (row.source, row.global, row.savedSearchName);
      _latest(_feeds, key, row, (v) => v.updatedAt);
    }
    for (final row in packet.searchHistory) {
      _latest(_history, (row.scope, row.query), row, (v) => v.lastSearchedAt);
    }
  }

  static void _latest<K, V>(
    Map<K, V> rows,
    K key,
    V row,
    Int64 Function(V) time,
  ) {
    final previous = rows[key];
    if (previous == null || time(row) >= time(previous)) rows[key] = row;
  }

  static BackupExtensionRepos _repo(DriveExtensionRepoOp row) =>
      BackupExtensionRepos(
        baseUrl: row.baseUrl,
        name: row.name,
        shortName: row.hasShortName() ? row.shortName : null,
        website: row.website,
        signingKeyFingerprint: row.signingKeyFingerprint,
      );

  // The backup merges names case-insensitively, but Drive references the
  // original spelling. Exclude ambiguous joins from both collections.
  static _Search _normalized(_Search key) =>
      (key.$1, key.$2.trim().toLowerCase());

  Map<_Search, BackupSavedSearch> _visibleSearches() {
    final active = _searches.entries.where((e) => !e.value.deleted);
    final counts = active.groupListsBy((e) => _normalized(e.key));
    final result = <_Search, BackupSavedSearch>{};
    for (final group in counts.values) {
      if (group.length != 1) continue;
      final row = group.single.value;
      if (row.name.trim().isEmpty || row.unknownFields.isNotEmpty) continue;
      result[group.single.key] = BackupSavedSearch(
        source: row.source,
        name: row.name,
        query: row.query,
        filterList: row.hasFiltersJson() ? row.filtersJson : '[]',
      );
    }
    return result;
  }

  void project(BackupMihon backup) {
    for (final row in _stores.values) {
      if (row.deleted || row.unknownFields.isNotEmpty) continue;
      final store = BackupExtensionStore(
        indexUrl: row.indexUrl,
        name: row.name,
        badgeLabel: row.badgeLabel,
        signingKey: row.signingKey,
        contactWebsite: row.contactWebsite,
        contactDiscord: row.hasContactDiscord() ? row.contactDiscord : null,
        isLegacy: row.isLegacy,
        extensionListUrl: row.hasExtensionListUrl()
            ? row.extensionListUrl
            : null,
      );
      if (_safeStore(store)) backup.backupExtensionStores.add(store);
    }
    final byIdentity = _repos.values
        .where((row) => !row.deleted)
        .groupListsBy((row) => chimahonAnimeRepositoryIdentity(_repo(row)));
    for (final group in byIdentity.values) {
      if (group.length != 1 || group.single.unknownFields.isNotEmpty) continue;
      final repo = _repo(group.single);
      if (_safeRepo(repo)) backup.backupAnimeExtensionRepo.add(repo);
    }

    final searches = _visibleSearches();
    backup.backupSavedSearches.addAll(searches.values);
    final feeds = _feeds.values.toList();
    mergeSort(feeds, compare: (a, b) => a.feedOrder.compareTo(b.feedOrder));
    for (final row in feeds) {
      if (row.deleted || row.unknownFields.isNotEmpty) continue;
      final search = searches[(row.source, row.savedSearchName)];
      if (row.hasSavedSearchName() && search == null) continue;
      backup.backupFeeds.add(
        BackupFeed(
          source: row.source,
          global: row.global,
          savedSearch: search?.deepCopy(),
        ),
      );
    }
    for (final row in _history.values) {
      if (!_validHistory(row.scope, row.query) ||
          row.unknownFields.isNotEmpty) {
        continue;
      }
      backup.backupSearchHistory.add(
        BackupSearchHistory(
          scope: row.scope,
          query: row.query,
          lastSearchedAt: row.lastSearchedAt,
        ),
      );
    }
  }

  /// Only search history has a local clock. Other backup rows may be stale
  /// copies, so only add new identities, reserving deleted or opaque keys too.
  void changes(BackupMihon next, DriveDeltaPacket out, Int64 now) {
    final stores = _stores.keys.toSet();
    for (final row in next.backupExtensionStores) {
      if (!_safeStore(row) || !stores.add(row.indexUrl)) continue;
      out.extensionStores.add(
        DriveExtensionStoreOp(
          indexUrl: row.indexUrl,
          name: row.name,
          badgeLabel: row.badgeLabel,
          signingKey: row.signingKey,
          contactWebsite: row.contactWebsite,
          contactDiscord: row.hasContactDiscord() ? row.contactDiscord : null,
          isLegacy: row.isLegacy,
          extensionListUrl: row.hasExtensionListUrl()
              ? row.extensionListUrl
              : null,
          updatedAt: now,
        ),
      );
    }
    final urls = _repos.keys.toSet();
    final repos = _repos.values
        .map(_repo)
        .map(chimahonAnimeRepositoryIdentity)
        .toSet();
    for (final row in next.backupAnimeExtensionRepo) {
      if (!_safeRepo(row) ||
          !urls.add(row.baseUrl) ||
          !repos.add(chimahonAnimeRepositoryIdentity(row))) {
        continue;
      }
      out.extensionRepos.add(
        DriveExtensionRepoOp(
          domain: 'anime',
          baseUrl: row.baseUrl,
          name: row.name,
          shortName: row.hasShortName() ? row.shortName : null,
          website: row.website,
          signingKeyFingerprint: row.signingKeyFingerprint,
          updatedAt: now,
        ),
      );
    }
    _searchChanges(next, out, now);

    final history = <(String, String), BackupSearchHistory>{};
    for (final row in next.backupSearchHistory) {
      if (!_validHistory(row.scope, row.query) ||
          row.unknownFields.isNotEmpty) {
        continue;
      }
      _latest(history, (row.scope, row.query), row, (v) => v.lastSearchedAt);
    }
    for (final entry in history.entries) {
      final old = _history[entry.key];
      final row = entry.value;
      if (old != null &&
          (old.unknownFields.isNotEmpty ||
              old.lastSearchedAt >= row.lastSearchedAt)) {
        continue;
      }
      out.searchHistory.add(
        DriveSearchHistoryOp(
          scope: row.scope,
          query: row.query,
          lastSearchedAt: row.lastSearchedAt,
        ),
      );
    }
  }

  void _searchChanges(BackupMihon next, DriveDeltaPacket out, Int64 now) {
    final reserved = _searches.keys.map(_normalized).toSet();
    final searches = _visibleSearches();
    String? query(String value) => value.trim().isEmpty ? null : value;
    String? filters(String value) =>
        value.trim().isEmpty || value.trim() == '[]' ? null : value;

    bool ensureSearch(BackupSavedSearch row, Int64 source) {
      if (row.name.trim().isEmpty ||
          row.unknownFields.isNotEmpty ||
          (row.hasSource() && source != row.source)) {
        return false;
      }
      final key = (source, row.name);
      final prior = searches[key];
      if (prior != null) {
        // A feed can embed an older query under a reused search name.
        return (!row.hasQuery() || query(row.query) == query(prior.query)) &&
            (!row.hasFilterList() ||
                filters(row.filterList) == filters(prior.filterList));
      }
      if (!reserved.add(_normalized(key))) return false;
      searches[key] = row;
      out.savedSearches.add(
        DriveSavedSearchOp(
          domain: 'manga',
          source: source,
          name: row.name,
          query: query(row.query),
          filtersJson: filters(row.filterList),
          updatedAt: now,
        ),
      );
      return true;
    }

    for (final row in next.backupSavedSearches) {
      ensureSearch(row, row.source);
    }
    final feeds = _feeds.keys.toSet();
    var order = Int64.ZERO;
    for (final row in _feeds.values) {
      if (row.feedOrder > order) order = row.feedOrder;
    }
    for (final row in next.backupFeeds) {
      if (row.unknownFields.isNotEmpty || order == Int64.MAX_VALUE) continue;
      final global = ChimahonFeedIdentity.semanticGlobal(row);
      final search = row.hasSavedSearch() ? row.savedSearch : null;
      final key = (row.source, global, search?.name ?? '');
      if (feeds.contains(key)) continue;
      // Android resolves the name in the same packet. An unresolved reference
      // would silently turn this into an unfiltered feed.
      if (search != null && !ensureSearch(search, row.source)) continue;
      feeds.add(key);
      order += 1;
      out.feeds.add(
        DriveFeedOp(
          domain: 'manga',
          source: row.source,
          savedSearchName: search?.name,
          global: global,
          feedOrder: order,
          updatedAt: now,
        ),
      );
    }
  }

  static bool _validHistory(String scope, String query) =>
      scope.trim().isNotEmpty &&
      query.trim().isNotEmpty &&
      !scope.contains('\u0000') &&
      !query.contains('\u0000');

  static bool _safeStore(BackupExtensionStore row) =>
      row.unknownFields.isEmpty &&
      _publicUrl(row.indexUrl) &&
      _optionalUrl(row.extensionListUrl) &&
      _optionalUrl(row.contactWebsite) &&
      _optionalUrl(row.contactDiscord);

  static bool _safeRepo(BackupExtensionRepos row) =>
      row.unknownFields.isEmpty &&
      _publicUrl(row.baseUrl) &&
      _optionalUrl(row.website);

  static bool _optionalUrl(String value) => value.isEmpty || _publicUrl(value);

  // Transfer only ordinary HTTPS links. Reject user info, signed query links,
  // local names, literal addresses and nonstandard ports without resolving DNS.
  static final _dnsLabel = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  static final _invalid = RegExp(r'[\x00-\x20\x7f\\]');
  static const _local = {
    'local',
    'localhost',
    'internal',
    'lan',
    'home',
    'arpa',
  };

  static bool _publicUrl(String value) {
    if (_invalid.hasMatch(value) || !value.startsWith('https://')) return false;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return false;
    }
    final authority = value.substring('https://'.length).split('/').first;
    if (authority.toLowerCase() != uri.host) return false;
    final labels = uri.host.split('.');
    return labels.length > 1 &&
        !_local.contains(labels.last) &&
        RegExp(r'^[a-z]').hasMatch(labels.last) &&
        labels.every(_dnsLabel.hasMatch);
  }
}
