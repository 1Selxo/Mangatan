# Chimahon sync compatibility

The cross-client identity, season-default, restore-authority, and round-trip
rules are documented in [the sync contract](chimahon_sync_contract.md).

## Transport and account setup

On macOS, Windows and Linux, use the same Google account as Chimahon. The
desktop OAuth client must have access to the same application's private
[`appDataFolder`](https://developers.google.com/workspace/drive/api/guides/appdata).
Signing in alone does not establish shared visibility. Check the connection
message and preview before enabling automatic sync. If the library should
already exist and the preview is empty, verify the account and OAuth project.

## Current Chimahon Google Drive sync

The reference is Chimahon's [DriveSyncEngine and DriveSyncSchema at
32eb501](https://github.com/Chimahon/chimahon/tree/32eb5010dcacac42e5f084a62a74de229c57e41a/app/src/main/java/chimahon/sync/drive).
Choose **two-way sync** to merge the library. Download-only would treat
omitted chapters and disabled domains as removals, so it stops before making
changes when Drive contains a packet log.

* Mangatan reads every page of the Drive listing. It replays gzip protobuf
  snapshots before deltas, then orders operations by creation time and
  sequence. A current log takes precedence over all legacy backups. A corrupt
  or conflicting packet stops sync.
* During a signed-in session, repeat syncs can reuse up to 256 compressed
  packets (16 MiB total). The cache is scoped to the account and OAuth client.
  Mangatan still lists Drive on every sync, checks file IDs and versions, and
  replays all visible packets. It downloads missing or changed packets with
  up to four requests in flight. Disconnecting clears the cache.
* Empty accounts start with a `v2_snap_<device>_<seq>.pb.gz` snapshot on
  the first portable change. Later writes append `v2_delta_<device>_<seq>.pb.gz`
  files. Existing packets and unknown operations stay on Drive. Mangatan
  checks the listing again before writing. A no-op adds no file.
* An account containing only a legacy `*_sync.proto.gz` backup keeps the
  conditional legacy update path until a v2 log appears. WebDAV and SyncYomi
  still use the backup envelope.
* The packet adapter covers library and favorite state, chapter and episode
  progress, bookmarks, category IDs and links, history, tracking updates,
  supported preferences, and single-volume local EPUB progress. It maps
  `sync_library_entries` to the older internal `library_entries` selector.
  It preserves the other custom info fields when editing a manga title.
* Only supported profile, statistics, store, repository, search and feed
  records map to the backup model. Device-local IDs, ambiguous or multi-volume
  books, unsupported profile fields, credentials, arbitrary source text,
  highlights and custom buttons stay out of the projection. Omitting a local
  row does not issue a remote deletion. The app replays the visible log each
  time and leaves compaction to Chimahon.

The synthetic [Kotlin fixtures](../test/fixtures/chimahon_drive/Fixtures.kt)
use the upstream serializer. The packet, mocked Drive and importer tests run
without Google sign-in. They exercise the wire format and local database
conversion. A live cross-device test additionally requires a configured
desktop build and an authorized Google account.

Hoshi Reader's TTSU interoperability is a different design based on files in a
user-visible Drive folder. It cannot read Chimahon's private app-data folder,
and configuring a shared Hoshi/TTSU-style folder would not expose the existing
Chimahon payload.

The merge, safety, and transport core is shared by macOS, Windows, and Linux.
OAuth callback registration, credential storage, and packaging are the only
platform-specific layers. Linux is currently x86-64 only because the tracked
`libmtorrentserver.so` is x86-64.

## Backup envelope and earlier Drive verification

- Manga and anime parents, chapters/episodes, history, categories, tracking,
  favorite/library state, and conflict clocks.
- Chimahon/J2K custom manga title field 800. Mangatan maps it into its
  source-title/display-title model instead of replacing it with the source's
  default title.
- Novel identity, categories, dated progress/statistics, and modification
  clocks. The reference manual backup contains three novel records and 26
  statistics rows; the live Drive payload contained 27 statistics rows and
  retained all of them after Mangatan added two local novel records.
- Chimahon application preferences and source preferences that Mangatan can
  represent, including the backed media selectors `library_entries`,
  `anime_entries`, and `sync_novels`.
- Source maps, extension stores (including signing-key metadata), legacy
  extension repositories, manga/chapter memo bytes, search history, saved
  searches, and feeds already in the remote payload are retained through
  Mangatan merges. Extension stores are portable data only: Mangatan does not
  install them automatically because it cannot enforce Chimahon's trust model.
- Manga, anime, and novel category wire records are represented. Download-only
  treats their enabled media scope and memberships as authoritative, including
  an explicitly empty membership.

Unknown protobuf fields and unsupported preference values are retained as
opaque data. A no-edit remote -> Mangatan -> Chimahon round trip therefore does
not erase future fields merely because this Mangatan build cannot display
them. Explicit local edits replace only the fields Mangatan owns.

## Download-only behavior

Download-only previews the exact remote counts and projected removals before
writing. Enabled media scopes are remote-authoritative; disabled scopes are
untouched. A second identical download is idempotent and reuses existing title
and chapter IDs.

Remote-absent source entries are removed unless they carry device-only data.
Archives, EPUB files, downloaded/manual chapters, and their dependent local
history remain on the device. A retained source-backed overlay becomes
uncategorized so a stale or synthetic `Default` membership cannot survive the
authoritative restore. Local archive categories remain local.

The complete protobuf is staged separately before the restore. It becomes the
active remote baseline only after media, settings, preference baselines, and
media-selection state succeed. If the operation is interrupted, upload and
two-way sync remain blocked until Download-only is retried; the staged payload
is never interpreted as upload intent.

Mihon factory sources such as Jellyfin are reconciled by native source ID.
Synced preference values replace stale bridge values for keys present in the
remote store, factory children are rediscovered, and newly revealed children
receive their own deferred preference stores. Display names are advisory and
are never used as identity.

## Novel file limitation

Chimahon sync transfers novel metadata, categories and reading progress.
The EPUB file travels separately. When a book is missing on this device,
Mangatan shows it in the novel library with a **Missing EPUB** badge.
Importing the matching EPUB connects it to the saved bookmark and categories.

Chimahon 2.4 includes imported books among the favorites in
`backupSourceNovels` (field 702). Mangatan recognizes the reserved local
source ID `-1501` and keeps the corresponding `backupNovels` entries visible,
even when an extension lists the same title and author. Titles available
only through Chimahon extensions remain in the sync data. The download
preview distinguishes these from books that can appear in the library.

Full EPUB transfer uses Mangatan's separate provider-neutral
manifest/blob protocol, documented in
[`docs/mangatan_epub_blob_protocol.md`](mangatan_epub_blob_protocol.md).
Google Drive and WebDAV implement the first backends. They store immutable
SHA-256-addressed EPUB blobs and `Mangatan_epub_manifest_v1.json` alongside,
but separate from, `Chimahon_sync.proto.gz`. Adding book bytes to Chimahon's
protobuf would break wire compatibility and remains forbidden.

## Mangatan-only state

The following remains local and is deliberately absent from the Chimahon wire
payload:

- Google refresh tokens, SyncYomi credentials, provider choice, automatic-sync
  schedule, last-sync timestamps, and Mangatan's device-local sidecars.
- EPUB files, archive paths, reader caches, covers, downloaded media, local
  filesystem locations, and HoshiDicts dictionary files.
- Chapters added from a file picker, drag-and-drop, or a local archive when
  they have no portable source URL. They are a device-local overlay and are
  retained locally when remote source chapters are imported.
- Tracker account credentials. Portable progress rows for shared tracker IDs
  sync; unsupported service IDs remain opaque remotely and are not applied to
  a mismatched Mangatan tracker.
- Mangatan-only application settings, local source installation/cache state,
  window/UI state, and other preferences with no Chimahon key. They are not
  emitted into a Chimahon backup and importing Chimahon data does not delete
  them.
- Chimahon's `fullscreen` and `player_fullscreen` values remain opaque on the
  wire. They control Android system bars and are not equivalent to Mangatan's
  desktop window-fullscreen settings, which stay device-local.
- Category UI state which Chimahon cannot encode, such as Mangatan's
  `shouldUpdate` value. The wire adapters retain it locally.

## Chimahon-only or opaque state

- SY fields 600-603 and J2K custom artist, author, description, and genre fields
  801, 802, 804, and 805 have no lossless Mangatan model. They remain exact
  protobuf unknown fields but cannot be viewed or edited in Mangatan. The
  reference backup exercises fields 601 and 602.
- Root manga and Anki statistics fields 710 and 711 are retained as opaque
  rows when present in a cloud or selected manual backup. They are not merged
  by `BackupMangaStats.mangaId`, because that ID is local to Chimahon's
  database, and Chimahon's normal `SyncService` does not emit these fields.
- Remote-only saved-search/feed/source/repository records can be retained even
  when Mangatan has no corresponding UI or installed extension. Retention does
  not imply that Mangatan can execute or edit them.
- Chimahon's normal `mergeSyncData` does not include `backupFeeds`, so a later
  Chimahon-authored sync may drop feed rows even though Mangatan preserves
  them. Mangatan cannot make another client retain a field that client omits.
- Exact-name category collisions and opaque category IDs/flag bits can be
  retained on the wire without being safely editable until the category UI
  handoff is implemented.

Novel statistics differ from the root manga/Anki statistics: they are nested
under a stable novel identity and Chimahon merges them by date and modification
clock, so they remain part of routine cross-device sync.

## Known upstream issues

These are bugs in Chimahon itself. Mangatan does not work around them, so
both clients keep producing the same data and the fix can land upstream alone.

- **Season details are not restored on Chimahon (or Anikku).** Chimahon applies
  a sync through its backup restorer. `AnimeRestorer.restore` restores each
  season row (an anime with `parentId`) with base data only. It never applies
  the season's episodes, history, categories or tracking. Anikku's
  `MangaRestorer.restore` has the same code, which came from Animiru. As a
  result, watch progress, seen state, categories and tracking set on a season
  in Mangatan reach the synced backup but never show up in Chimahon.
  Chimahon-side changes still sync to Mangatan, and standalone entries sync
  both ways. The fix is to call the details restore for each restored season,
  as is done for the parent.

## Current verification boundary

The macOS ARM64 debug app completed an authenticated Drive sync and subsequent
read-only preview with a stable local projection and zero hard safety failures.
The latest observed remote contained 220 manga, 21,543 chapters, five novels,
27 novel-stat rows, 57 source rows, 182 app preferences, and two feeds.

Windows and Linux use the tested shared core and have platform wiring tests,
but native-host login/build/runtime smoke tests remain to be performed on
those operating systems. Linux host verification must use x86-64.
