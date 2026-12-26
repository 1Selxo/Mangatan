import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/proto/BackupExtensionRepos.pb.dart';
import 'package:mangayomi/models/proto/BackupExtensionStore.pb.dart';
import 'package:mangayomi/models/proto/BackupFeed.pb.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupSavedSearch.pb.dart';
import 'package:mangayomi/models/proto/BackupSearchHistory.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_drive_catalogue.dart';

const _index = 'https://store.example/index.json';
const _repo = 'https://anime.example/repo';
final _source = Int64.parseInt('9223372036854775806');

DriveDeltaPacket _changes(ChimahonDriveCatalogue catalogue, BackupMihon next) {
  final out = DriveDeltaPacket();
  catalogue.changes(next, out, Int64(123));
  return out;
}

BackupMihon _backup(ChimahonDriveCatalogue catalogue) {
  final backup = BackupMihon();
  catalogue.project(backup);
  return backup;
}

void main() {
  test(
    'opaque records and conflicting named searches leave Drive untouched',
    () {
      final futureStore = DriveExtensionStoreOp(indexUrl: _index)
        ..unknownFields.mergeVarintField(600, Int64(1));
      final catalogue = ChimahonDriveCatalogue()
        ..add(
          DriveDeltaPacket(
            extensionStores: [futureStore],
            savedSearches: [
              DriveSavedSearchOp(
                domain: 'manga',
                source: _source,
                name: 'Pets',
                query: 'cat',
              ),
            ],
          ),
        );
      final backup = _backup(catalogue);
      expect(backup.backupExtensionStores, isEmpty);
      backup.backupExtensionStores.add(BackupExtensionStore(indexUrl: _index));
      backup.backupFeeds.add(
        BackupFeed(
          source: _source,
          savedSearch: BackupSavedSearch(name: 'Pets', query: 'dog'),
        ),
      );
      expect(_changes(catalogue, backup), DriveDeltaPacket());
    },
  );

  test('round trips public store metadata and the anime repository only', () {
    final local = BackupMihon(
      backupExtensionStores: [
        BackupExtensionStore(
          indexUrl: _index,
          name: 'Store',
          badgeLabel: 'S',
          signingKey: 'public-key',
          contactWebsite: 'https://store.example/',
          contactDiscord: 'https://discord.example/invite',
          isLegacy: true,
          extensionListUrl: 'https://store.example/extensions.json',
        ),
      ],
      backupAnimeExtensionRepo: [
        BackupExtensionRepos(
          name: 'Anime',
          shortName: 'A',
          baseUrl: _repo,
          signingKeyFingerprint: 'AA:BB',
          website: 'https://anime.example/',
        ),
      ],
    );
    final out = _changes(ChimahonDriveCatalogue(), local);
    expect(out.extensionStores.single.updatedAt, Int64(123));
    expect(out.extensionRepos.single.domain, 'anime');
    expect(out.extensionRepos.single.updatedAt, Int64(123));
    out.extensionRepos.add(
      DriveExtensionRepoOp(domain: 'novel', baseUrl: _repo),
    );
    final catalogue = ChimahonDriveCatalogue()..add(out);
    final projected = _backup(catalogue);
    expect(
      projected.backupExtensionStores.single,
      local.backupExtensionStores.single,
    );
    expect(
      projected.backupAnimeExtensionRepo.single,
      local.backupAnimeExtensionRepo.single,
    );
    expect(_changes(catalogue, projected), DriveDeltaPacket());
    expect(_changes(catalogue, BackupMihon()), DriveDeltaPacket());

    projected.backupAnimeExtensionRepo.single
      ..baseUrl = 'https://other.example/repo'
      ..signingKeyFingerprint = 'aa:bb';
    projected.backupExtensionStores.single.signingKey = 'different-key';
    expect(_changes(catalogue, projected), DriveDeltaPacket());
  });

  test('rejects local, private and ambiguous endpoints in both directions', () {
    const rejected = [
      'http://store.example/index',
      'file:///index.json',
      'https://user@store.example/index',
      'https://store.example/index?key=value',
      'https://store.example/index#fragment',
      'https://store.example:8443/index',
      'https://localhost/index',
      'https://store.local/index',
      'https://10.0.0.1/index',
      'https://[::1]/index',
    ];
    final catalogue = ChimahonDriveCatalogue()
      ..add(
        DriveDeltaPacket(
          extensionStores: [
            for (final url in rejected) DriveExtensionStoreOp(indexUrl: url),
            DriveExtensionStoreOp(
              indexUrl: _index,
              extensionListUrl: rejected.first,
            ),
          ],
          extensionRepos: [
            for (final url in rejected)
              DriveExtensionRepoOp(domain: 'anime', baseUrl: url),
            DriveExtensionRepoOp(
              domain: 'anime',
              baseUrl: _repo,
              website: rejected.first,
            ),
          ],
        ),
      );
    expect(_backup(catalogue), BackupMihon());
    final local = BackupMihon(
      backupExtensionStores: [
        for (final url in rejected) BackupExtensionStore(indexUrl: url),
        BackupExtensionStore(indexUrl: _index, contactDiscord: rejected.first),
      ],
      backupAnimeExtensionRepo: [
        for (final url in rejected) BackupExtensionRepos(baseUrl: url),
      ],
    );
    expect(_changes(ChimahonDriveCatalogue(), local), DriveDeltaPacket());
  });

  test('resolves named feeds by source across packets, preserving feed order and Kotlin defaults', () {
    final catalogue = ChimahonDriveCatalogue()
      ..add(
        DriveDeltaPacket(
          feeds: [
            DriveFeedOp(
              domain: 'manga',
              source: _source,
              savedSearchName: 'Cats',
              feedOrder: Int64(7),
            ),
            DriveFeedOp(
              domain: 'manga',
              source: _source,
              global: false,
              feedOrder: Int64(2),
            ),
            DriveFeedOp(
              domain: 'manga',
              source: Int64(1),
              savedSearchName: 'Cats',
            ),
            DriveFeedOp(domain: 'anime', source: _source),
          ],
        ),
      )
      ..add(
        DriveDeltaPacket(
          savedSearches: [
            DriveSavedSearchOp(
              domain: 'manga',
              source: _source,
              name: 'Cats',
              query: 'cat',
            ),
            DriveSavedSearchOp(
              domain: 'anime',
              source: _source,
              name: 'Cats',
              query: 'unrelated',
            ),
          ],
        ),
      );
    final backup = _backup(catalogue);
    final search = backup.backupSavedSearches.single;
    expect(search.filterList, '[]');
    expect(search.query, 'cat');
    expect(backup.backupFeeds, hasLength(2));
    expect(backup.backupFeeds.first.hasSavedSearch(), isFalse);
    expect(backup.backupFeeds.first.global, isFalse);
    expect(backup.backupFeeds.last.global, isTrue);
    expect(backup.backupFeeds.last.savedSearch, search);
    expect(backup.backupFeeds.last.source, _source);
    expect(_changes(catalogue, backup), DriveDeltaPacket());

    backup.backupFeeds.add(BackupFeed(source: _source));
    final out = _changes(catalogue, backup);
    expect(out.feeds.single.feedOrder, Int64(8));
    expect(out.feeds.single.global, isTrue);
    expect(out.feeds.single.hasSavedSearchName(), isFalse);
    expect(out.savedSearches, isEmpty);
  });

  test(
    'exports a nested manga search before its feed and omits invalid joins',
    () {
      final local = BackupMihon(
        backupSavedSearches: [
          BackupSavedSearch(
            source: _source,
            name: 'All',
            query: '',
            filterList: '[]',
          ),
        ],
        backupFeeds: [
          BackupFeed(
            source: _source,
            savedSearch: BackupSavedSearch(name: 'All'),
          ),
          BackupFeed(
            source: _source,
            global: false,
            savedSearch: BackupSavedSearch(
              name: 'Cats',
              query: 'cat',
              filterList: '[1]',
            ),
          ),
          BackupFeed(
            source: _source,
            savedSearch: BackupSavedSearch(source: Int64(1), name: 'Wrong'),
          ),
          BackupFeed(
            source: _source,
            savedSearch: BackupSavedSearch(name: ''),
          ),
        ],
      );
      final out = _changes(ChimahonDriveCatalogue(), local);
      expect(out.savedSearches.map((row) => row.name), ['All', 'Cats']);
      expect(out.savedSearches.first.hasQuery(), isFalse);
      expect(out.savedSearches.first.hasFiltersJson(), isFalse);
      expect(out.savedSearches.last.domain, 'manga');
      expect(out.savedSearches.last.source, _source);
      expect(out.savedSearches.last.filtersJson, '[1]');
      expect(out.feeds.map((row) => row.savedSearchName), ['All', 'Cats']);
      expect(out.feeds.map((row) => row.global), [true, false]);
      expect(out.feeds.map((row) => row.feedOrder), [Int64(1), Int64(2)]);
      final catalogue = ChimahonDriveCatalogue()..add(out);
      expect(_changes(catalogue, local), DriveDeltaPacket());
    },
  );

  test('later tombstones survive out-of-order packets and stale backups', () {
    final original = DriveDeltaPacket(
      extensionStores: [DriveExtensionStoreOp(indexUrl: _index)],
      extensionRepos: [DriveExtensionRepoOp(domain: 'anime', baseUrl: _repo)],
      savedSearches: [
        DriveSavedSearchOp(domain: 'manga', source: _source, name: 'Cats'),
      ],
      feeds: [DriveFeedOp(domain: 'manga', source: _source)],
    );
    final catalogue = ChimahonDriveCatalogue()..add(original);
    final stale = _backup(catalogue);
    final deleted = original.deepCopy();
    deleted.extensionStores.single
      ..deleted = true
      ..updatedAt = Int64(7);
    deleted.extensionRepos.single
      ..deleted = true
      ..updatedAt = Int64(7);
    deleted.savedSearches.single
      ..deleted = true
      ..updatedAt = Int64(7);
    deleted.feeds.single
      ..deleted = true
      ..updatedAt = Int64(7);
    catalogue
      ..add(deleted)
      ..add(original);
    expect(_backup(catalogue), BackupMihon());
    stale.backupFeeds.add(
      BackupFeed(
        source: _source,
        savedSearch: stale.backupSavedSearches.single,
      ),
    );
    expect(_changes(catalogue, stale), DriveDeltaPacket());
  });

  test(
    'keeps ambiguous search names and repo fingerprints out of the backup',
    () {
      final catalogue = ChimahonDriveCatalogue()
        ..add(
          DriveDeltaPacket(
            extensionRepos: [
              DriveExtensionRepoOp(
                domain: 'anime',
                baseUrl: _repo,
                signingKeyFingerprint: 'AA',
              ),
              DriveExtensionRepoOp(
                domain: 'anime',
                baseUrl: 'https://other.example/',
                signingKeyFingerprint: 'aa',
              ),
            ],
            savedSearches: [
              DriveSavedSearchOp(
                domain: 'manga',
                source: _source,
                name: 'Cats',
              ),
              DriveSavedSearchOp(
                domain: 'manga',
                source: _source,
                name: ' cats ',
              ),
            ],
            feeds: [
              DriveFeedOp(
                domain: 'manga',
                source: _source,
                savedSearchName: 'Cats',
              ),
            ],
          ),
        );
      expect(_backup(catalogue), BackupMihon());
      final next = BackupMihon(
        backupSavedSearches: [BackupSavedSearch(source: _source, name: 'CATS')],
      );
      expect(_changes(catalogue, next), DriveDeltaPacket());
    },
  );

  test(
    'retains the latest search in each scope and only sends newer entries',
    () {
      final catalogue = ChimahonDriveCatalogue()
        ..add(
          DriveDeltaPacket(
            searchHistory: [
              DriveSearchHistoryOp(
                scope: 'manga',
                query: 'cat',
                lastSearchedAt: Int64(10),
              ),
              DriveSearchHistoryOp(
                scope: 'anime',
                query: 'cat',
                lastSearchedAt: Int64(20),
              ),
              DriveSearchHistoryOp(
                scope: 'manga',
                query: 'cat',
                lastSearchedAt: Int64(1),
              ),
            ],
          ),
        );
      final local = _backup(catalogue);
      expect(local.backupSearchHistory.map((row) => row.lastSearchedAt), [
        Int64(10),
        Int64(20),
      ]);
      expect(_changes(catalogue, local), DriveDeltaPacket());
      local.backupSearchHistory.last.lastSearchedAt = Int64(5);
      local.backupSearchHistory.add(
        BackupSearchHistory(
          scope: 'manga',
          query: 'cat',
          lastSearchedAt: Int64(30),
        ),
      );
      final out = _changes(catalogue, local);
      expect(out.searchHistory.single.scope, 'manga');
      expect(out.searchHistory.single.lastSearchedAt, Int64(30));
      catalogue.add(out);
      expect(_changes(catalogue, local), DriveDeltaPacket());
    },
  );
}
