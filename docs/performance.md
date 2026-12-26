# Performance measurement

This document explains how Mangatan's performance is measured and records
the results of each optimization. Keep it current: when you add a
measurement or an optimization, add its numbers here.

The rule for every optimization is that behavior must not change. Results,
ordering, UI and side effects stay identical; only speed changes. Every
optimization below has an equivalence test or an old-versus-new comparison.

## What is measured

`lib/services/perf/` records a sample for each common flow:

| Flow | Where it is traced |
|---|---|
| `browse_source` | `getPopular`, `getLatestUpdates`, `search` |
| `open_entry` | `MangaReaderDetail._init` (detail fetch and store) |
| `open_chapter` | `getChapterPages` |
| `open_episode` | `getVideoList` |
| `load_media` | `CustomExtendedNetworkImageProvider` |
| `transition` | `PerfRouteObserver`, every push and pop |

Each sample has:

- **Total time.**
- **Network time:** the union of the HTTP request intervals made inside the
  flow. Overlapping requests count once. Requests go through `MClient` (wrapped
  in `PerfHttpClient` while a trace is active) and the Mihon bridge
  (`PerfMetrics.network`).
- **Processing time:** total minus network.
- **Frames** for flows that watch them: frames rendered, janky frames,
  dropped frames and the worst build and raster times. The frame budget comes
  from the display's reported refresh rate (falling back to the shortest
  observed vsync gap). It is never hardcoded. A frame that takes longer than
  the budget drops `ceil(max(build, raster) / budget) - 1` frames.

Traces are zone-scoped, so work started inside a flow is attributed to it.
Background work that must not count (reader preloading, downloads, OCR) runs
in `PerfMetrics.untraced`.

Samples go to the Dart developer timeline and `postEvent` (visible in
DevTools) and are printed only in non-release builds. They never reach the
user-visible log.

## The two harnesses

### Flow benchmark (JIT, processing time)

`test/perf/flow_benchmark_test.dart` runs the flows end to end through the
real providers, the real Mihon service and HTTP stack, and a real Isar
database. Only the extension server is fake: a loopback server with 120 ms of
latency per request, 25 other installed sources and 400 KB extension APKs,
so source lookups and request bodies cost what they cost in the app.

```sh
MANGATAN_PERF=1 flutter test test/perf/flow_benchmark_test.dart
```

`MANGATAN_PERF_RUNS` sets the measured runs (default 12, after 3 warm-up
runs). `MANGATAN_PERF_OUT=<file>` writes the results as JSON. The test is
skipped without `MANGATAN_PERF`.

It reports medians and 90th percentiles of total, network and processing
time, plus the longest stall of the main isolate during each flow.

### Frame harness (profile build, real frames)

`tool/perf/frames_main.dart` is an app entry point that opens a throwaway
database and data folder, serves the fake extension server from a separate
isolate, pushes the real screens with the app's route type, prints one
`BENCH` line per scenario and quits. The user's own data is never touched.

```sh
./scripts/build_macos.sh --profile --no-open -- -t tool/perf/frames_main.dart
build/macos/Build/Products/Profile/Mangatan.app/Contents/MacOS/Mangatan
```

Dart defines:

- `MANGATAN_PERF_RUNS`: measured opens per scenario (default 8, after 2
  warm-up opens).
- `MANGATAN_PERF_ONLY`: run one scenario (`browse_source`, `open_entry_new`,
  `open_entry_library`, `open_chapter`, `open_episode`).
- `MANGATAN_PERF_HOLD`: seconds to stay open afterwards, for a profiler.

Each scenario pushes a screen, waits for its flow sample and transition,
leaves it open for 1.5 s so image loads and follow-up builds land in the
measured window, then pops it. `screen_open` covers every frame from the push
until the screen has settled.

Pitfalls:

- A hidden or covered window gets no vsync and renders nothing. The harness
  pins its window on top at 1200×800. Don't cover it while it runs, and don't
  compare runs taken at different window sizes.
- On macOS a push completes without animating, so push transitions report no
  frames. Pops animate.
- The episode player opens against video URLs on a reserved `.example` host
  that never resolves, so the player screen loads but no video plays.

### Measuring one optimization

To measure a single optimization, run the harness on the full set of changes
and again with only that optimization reverted, under the same conditions.
Run the full set twice to see the run-to-run noise; only differences larger
than that noise are reported below.

## Optimizations

| Id | Change | File |
|---|---|---|
| O1 | Link new chapters to their manga in one database call (`manga.chapters.update(link:)`) instead of one call per chapter | `update_manga_detail_providers.dart` |
| O2 | Remember `rawSeasonAndNumber` results per title and chapter name (capped at 50,000 entries) | `chapter_recognition.dart` |
| O3 | Mihon bridge: encode the full APK body only when the server needs it, check for HTML without lower-casing the whole body, decode each response body once | `bridge_http_client.dart` |
| O4 | Parse each Mihon response's JSON once for the Cloudflare check, the error check and the result | `service.dart` |
| O5 | `getSource` queries only the rows that can match (by id, otherwise by language) instead of loading every installed source with its extension | `utils.dart` |
| O6 | When opening a chapter, skip the downloaded-page lookups if the chapter folder doesn't exist, otherwise run them together | `get_chapter_pages.dart` |
| O7 | The detail screen's sources stream watches only the rows that can match | `manga_detail_main.dart` |

Equivalence evidence:

- O1: `test/modules/manga/update_manga_detail_links_test.dart`. Also, the old
  and new code were run on the same first open (300 chapters) and refresh
  (20 new chapters): every stored chapter, update and link was identical apart
  from the `updatedAt` write time.
- O2: `test/utils/chapter_recognition_memo_test.dart`.
- O3: `test/eval/mihon/bridge_http_client_body_test.dart`.
- O5 and O7: `test/utils/get_source_test.dart`.

## Results

### Processing time, one optimization at a time

Flow benchmark, median of 30 runs, milliseconds. "All" is every optimization
(two runs, for noise). Each other column reverts one optimization.

| Flow | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 |
|---|---|---|---|---|---|---|---|
| browse source | 5.0 / 3.2 | 5.2 | 5.6 | **9.0** | 5.6 | 5.4 | 4.5 |
| open entry | 22.1 / 24.6 | **64.7** | **33.1** | **37.4** | **31.4** | **38.3** | 23.1 |
| open chapter | 7.0 / 9.1 | 12.2 | 10.5 | **15.1** | 12.3 | **24.7** | **20.3** |
| open episode | 7.5 / 7.6 | 7.7 | 7.8 | **11.4** | 7.5 | **18.7** | 6.6 |
| load image (cache miss) | 2.9 / 2.4 | 2.7 | 3.0 | 3.6 | 3.0 | 2.2 | 2.7 |
| detail build, first | 2.6 / 1.8 | 1.8 | **6.0** | 2.9 | 2.8 | 2.7 | 2.7 |
| detail build, later | 1.8 / 1.3 | 1.3 | **5.0** | 1.9 | 1.8 | 1.8 | 1.8 |

Bold marks a difference larger than the noise between the two "All" runs.

Longest main-isolate stall: without O5 it is 15–17 ms when opening an entry,
chapter or episode, against 5–9 ms with it. Without O3 it is about 9.5 ms in
most flows, against 5–6 ms.

O7 changes a widget stream the benchmark doesn't exercise. Measured directly
on the same 26 installed sources (median of 30): the stream's first result
takes 0.56 ms instead of 6.23 ms, and loading its rows on the UI isolate
0.27 ms instead of 5.78 ms (1 row instead of 26).

### Frames, one optimization at a time

Frame harness, profile build on macOS at 1200×800, 16 opens per scenario.
The display reported a 16.7 ms frame budget.

Dropped frames while the screen loads (`screen_open`, total over 16 opens):

| Screen | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 | −O7 |
|---|---|---|---|---|---|---|---|---|
| new entry | 4 / 3 | 1 | **17** | 0 | 1 | 4 | 4 | 7 |
| library entry | 8 / 8 | 6 | **25** | 5 | 10 | 4 | 6 | 2 |
| browse source | 1 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| chapter | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Dropped frames during the pop transition (total over 16):

| Screen | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 | −O7 |
|---|---|---|---|---|---|---|---|---|
| new entry | 9 / 9 | 10 | **17** | 9 | 10 | 11 | 10 | 10 |
| library entry | 11 / 13 | 12 | **17** | 13 | 10 | 6 | 12 | 9 |
| browse source | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| chapter | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Push transitions dropped no frames in any variant (on macOS they don't
animate).

Worst build time while the screen loads (median, ms):

| Screen | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 | −O7 |
|---|---|---|---|---|---|---|---|---|
| new entry | 14.2 / 12.6 | 11.2 | **28.1** | 12.5 | 15.3 | 12.8 | 14.9 | 16.4 |
| library entry | 16.0 / 16.3 | 15.2 | **22.2** | 14.9 | 16.4 | 15.1 | 14.5 | 12.7 |
| browse source | 7.0 / 7.5 | 7.4 | 6.9 | 6.4 | 7.2 | 7.0 | 7.2 | 7.3 |
| chapter | 6.3 / 5.9 | 5.8 | 5.7 | 4.3 | 6.4 | 6.0 | 4.9 | 6.2 |

Flow processing time in the real engine (median, ms):

| Flow | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 | −O7 |
|---|---|---|---|---|---|---|---|---|
| browse source | 1.1 / 1.0 | 1.0 | 1.0 | **6.1** | 1.4 | 1.1 | 1.0 | 1.0 |
| open entry, new | 29.9 / 30.2 | **52.6** | 33.4 | 35.0 | 34.5 | **45.0** | 31.9 | 30.9 |
| open chapter | 132.6 / 133.1 | 134.8 | 132.3 | 139.2 | 134.8 | **155.2** | **146.4** | 136.4 |

What this shows:

- O2 is the only optimization with a clear frame effect: it halves the worst
  frame on the entry screen and removes most of its dropped frames.
- O1, O3, O4, O5 and O6 cut processing time; their frame differences are
  within the noise.
- O7 shows no frame benefit in this run. The library entry dropped fewer
  frames without it (2 against 8), which is inside the noise between variants
  (2 to 10).
- Source and reader screens: the worst build time is 4.3–7.5 ms in every
  variant, well under the budget, and no variant dropped a frame there.
  Reverting O3 (and, on the reader, O6) gives the lowest worst build. Faster
  completion appears to bunch the work into one frame instead of spreading it
  across several. The cost is 1–2 ms and was left as is.

Episode screen (`AnimePlayerView`, 16 opens; the player opens but plays no
video, see Pitfalls):

| Measure | All | −O1 | −O2 | −O3 | −O4 | −O5 | −O6 | −O7 |
|---|---|---|---|---|---|---|---|---|
| flow processing, median ms | 6.4 / 6.8 | 6.3 | 6.4 | **11.1** | 6.3 | **22.8** | 6.8 | 6.9 |
| dropped frames while loading, total | 4 / 2 | 5 | 6 | 0 | 10 | 8 | 0 | 5 |
| dropped frames on pop, total | 1 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| worst build while loading, median ms | 14.9 / 15.8 | 16.2 | 16.1 | **10.3** | 14.9 | 16.0 | 15.9 | 16.2 |
| worst build while loading, p90 ms | 17.8 / 17.1 | 16.9 | 16.7 | **12.1** | 17.1 | 16.8 | 16.4 | 17.1 |

O3 and O5 cut the episode's processing time. Dropped frames vary from 0 to
10 across variants with no pattern, which is noise. Reverting O3 lowers the
worst build, as on the source and reader screens.

To find which part of O3 does this, each of its three parts was reverted on
its own (16 opens each; "All" is three runs, −O3 two):

| Variant | Processing, median ms | Dropped while loading, total | Worst build, median ms | Worst build, p90 ms |
|---|---|---|---|---|
| All | 6.4 / 6.8 / 7.0 | 4 / 2 / 2 | 14.9 / 15.8 / 16.2 | 17.8 / 17.1 / 16.9 |
| −O3 (all three parts) | 11.1 / 10.1 | 0 / 1 | 10.3 / 9.0 | 12.1 / 12.4 |
| −O3a (encode the APK body only when needed) | 11.1 | 0 | 9.6 | 12.4 |
| −O3b (HTML check without lower-casing) | 6.8 | 2 | 16.1 | 16.8 |
| −O3c (decode each body once) | 7.2 | 0 | 15.8 | 16.4 |

The whole effect comes from O3a, which is also where O3's processing saving
comes from. With O3a the flow finishes about 4 ms sooner, and the worst build
is about 6 ms longer. The work O3a removes is not build work, so the most
likely explanation is timing: the screen's follow-up builds (and possibly a
garbage collection) now land in the same frame instead of being spread over
several. This hasn't been confirmed with a profiler. O3a is kept: dropped
frames stay within the noise, and the worst build stays under the budget at
the median.

## Library

The library screen re-runs its filter and sort on every library change and
every settings change, per category tab. `test/perf/library_benchmark_test.dart`
measures this on a real Isar database with 500 entries of 150 chapters each,
downloads, history, updates and per-entry chapter and scanlator filters:

```sh
MANGATAN_PERF=1 flutter test test/perf/library_benchmark_test.dart
```

`MANGATAN_PERF_RUNS` and `MANGATAN_PERF_OUT` work as in the flow benchmark.
Each run uses library entries freshly read from the database, as the library
stream delivers them, so chapter links start unloaded.

| Id | Change | File |
|---|---|---|
| L1 | Load an entry's chapters only when an active filter or the sort reads them | `library_filter_provider.dart` |
| L2 | Count unread chapters for many entries with one settings read (`unreadChaptersCounter`) instead of one per entry | `manga_extensions.dart`, `library_filter_provider.dart`, `library_body.dart`, `tv_anime_home_view.dart` |
| L3 | Build each category tab's entry list once per library snapshot and settings object, and reuse it for the tab and its badge | `library_filter_provider.dart`, `library_body.dart` |
| L4 | Read only the scanlator filter list from the settings row (an Isar property query) where the unread count needs it, instead of decoding the whole row, which holds every entry's chapter settings | `manga_extensions.dart` |
| L5 | Parse the search once, check metadata before loading chapters, and read download and tracking IDs only for active filters. Compute each latest chapter date once per sort. | `library_filter_provider.dart` |
| L6 | Group each snapshot by category once. Count named tabs from the filtered list the app bar already uses. | `library_filter_provider.dart`, `library_screen.dart`, `library_app_bar.dart`, `library_body.dart` |

Equivalence evidence: `test/modules/library/library_filter_equivalence_test.dart`
compares the filter with a verbatim copy of the previous implementation over
every sort type, every filter value and 400 random combinations (search,
ignore-filters-on-search, downloaded-only, source filter). It also checks the
unread counter against the per-entry count, including an entry with two
scanlator filters (the first wins) and one with an empty filter, and checks
the tab lists against the previous inline filter. Replacing "first filter
wins" with "last filter wins" makes it fail.

Median of 20 runs, milliseconds:

| Measure | Before | After |
|---|---|---|
| filter + sort, alphabetical | 35.6 | 0.2 |
| filter + sort, last read | 33.9 | 0.1 |
| filter + sort, last update | 37.0 | 0.1 |
| filter + sort, date added | 34.5 | 0.1 |
| filter + sort, unread count | 82.2 | 37.1 |
| filter + sort, total chapters | 34.0 | 34.6 |
| filter + sort, latest chapter | 37.0 | 34.8 |
| unread + downloaded filters | 35.8 | 34.1 |
| category tab rebuild (unread sort, list reused) | 11.3 | 0.01 |
| tile badges (unread and download counts, all entries) | 79.5 | 82.0 |
| library stream emission | 1.0 | 1.0 |
| history stream emission | 0.8 | 0.8 |
| updates stream emission | 2.5 | 2.6 |

Sorts and filters that read chapters still have to load them; what remains
is the database read of each entry's chapter links. L1–L3 left the tile
badges unchanged because each tile still reads the settings when it builds;
sharing one read across tiles would change when a settings change reaches a
tile.

L4 keeps that read per tile and just makes it cheaper: each tile still
queries the database when it builds, so it sees exactly the data it saw
before, but only the scanlator filter list is decoded. A missing row or list
still gives no filter. Median of 20 runs, two runs each:

| Measure | Before L4 | After L4 |
|---|---|---|
| tile badges (unread and download counts, all entries) | 81.3, 83.2 | 52.8, 52.8 |
| filter + sort, unread count (one read per sort) | 37.2, 37.5 | 37.4, 39.6 |

Equivalence evidence for L4: the library equivalence test compares
`unreadChaptersCount` and `hiddenScanlatorsByManga` for every entry against
the previous full-row expressions on the saved filters, no list, an empty
list, null entry ids and scanlator lists, repeated entries, non-ASCII names
and a missing settings row. Making the new read return an empty list makes it
fail.

L3 caches by the identity of the library list and the settings object, both
of which are replaced whenever either changes. In the moment between a
settings write and the settings stream delivering it, a tab shows the list
built from the previous settings, exactly as the previous code would have,
since it read the same settings object.

The L5 and L6 regression tests in
`test/modules/library/library_filter_equivalence_test.dart` count work on a
60-entry Isar fixture. The earlier timings above predate these changes.

| Work per operation | Before L5 and L6 | After |
|---|---|---|
| Chapter links loaded for an unread search matching one of four sources | 60 | 15 |
| Visible chapter lists built for a latest-chapter sort | 2 per comparison | 60 total |
| Download and tracking providers watched by an unfiltered list | 2 | 0 |
| Category membership reads for 12 named badges with 24 search matches | 720 (12 × 60) | 24 |

The category row counts just the work to produce the named badges. The
unfiltered snapshot also takes one pass for the tab contents and the
Default count. Default keeps its unfiltered count. Each tab still sorts its
own results so ties keep the same order. The tests cover repeated category
IDs, entries in several categories, and null and empty category lists.

## Library update

`library_update_entry` in the flow benchmark refreshes a stored entry the
way a library update does (`updateMangaDetail` with `isInit: false`), with
120 ms of network latency per request. Median of 20 runs: 288 ms total, of
which 259 ms network and 29 ms processing; the longest main-isolate stall is
9.4 ms. Processing is in line with opening an entry and no single step stands
out. The refresh rewrites every stored chapter because their `updatedAt`
changes, which is part of the current behavior and was kept.

## Extension repository refresh

Opening the extensions screen, adding a repository and the extension update
check all run `fetchSourcesList`, which stores every source the repository
lists. It used to read each source with its own database call and write
each new or changed source in its own transaction, which for a repository
the size of Keiyoushi's means thousands of transactions.

`test/perf/extension_repo_benchmark_test.dart` serves a Keiyoushi-sized
`index.min.json` (1,300 extensions, 2,154 manga sources) from a local
server and measures three refreshes on a real Isar database:

```sh
MANGATAN_PERF=1 flutter test test/perf/extension_repo_benchmark_test.dart
```

| Id | Change | File |
|---|---|---|
| E1 | Read every stored source in one query, collect the refresh's writes and save them in one transaction; also read the installed-sibling check in one query, re-reading one group at a time after any install as before | `fetch_sources_list.dart` |

Equivalence evidence: `test/services/fetch_sources_list_refresh_test.dart`
runs four refreshes (first fetch, updates offered with auto-update off and
moved base URLs, the same again, and one that throws part way because an
installed source has no version) and compares every stored source after each
step with a golden file produced by the previous implementation. The steps
cover a source id listed twice, language activation, metadata changes,
pending updates, the install-siblings path, and the writes made before a
throw, which are still saved. Discarding those writes makes the test fail.

Median of 10 runs, milliseconds. These runs overlapped other benchmarks, so
the absolute numbers are noisier than elsewhere in this document; a quieter
6-run pass is in brackets.

| Refresh | Before | After | Longest stall, before → after |
|---|---|---|---|
| first fetch, every source new | 10,516 (8,889) | 61 (43) | 88 → 19 ms (45 → 16) |
| nothing changed | 576 (423) | 86 (47) | 15 → 24 ms (13 → 14) |
| 100 installed extensions with updates | 2,048 (670) | 79 (53) | 39 → 22 ms (12 → 13) |

The obsolete-source check that runs after each refresh takes 7–14 ms and was
already a single query and transaction.

What changes besides speed: the sources now appear in the database in one
write instead of one by one, so a screen watching them updates once at the
end instead of thousands of times during the refresh. Each source's
`updatedAt` is still stamped at the moment it would have been written.

## Desktop extension startup and Browse

An installed desktop server starts while the automatic update check runs.
For a healthy server started in this session, a successful `/capabilities`
request also proves liveness. The previous path made two HTTP requests. The
test in `test/services/extension_server_startup_test.dart` checks the
request list and stalls an automatic download during startup.

Browse groups packages when the extension list changes. A synthetic run
with 2,000 sources in 1,500 packages compared the initial display and six
search edits. Grouping ran once instead of seven times. Metadata decodes
fell from 36,380 to 15,380. All 2,120 matching rows had the same source IDs
in the same order. The package test covers reuse and invalidation.

## Reader

`ChapterPreloadManager.pages` returns the same read-only list until the
page structure changes. In a synthetic loop of 3,000 reads on a 500-page
chapter, list copies fell from 3,000 to one. The manager tests check
invalidation when pages change and when the manager is disposed.

The continuous reader measures item offsets without asking for a new
layout. Repeated layout notifications at the same reading position leave
the pending save timer alone. The desktop journey checks that the position
survives a close and reopen even with repeated layouts. Under contention,
the image decoder prioritizes foreground work over background color samples.
The queue tests cover ordering and cancellation with all workers busy.

These measurements count operations. Use the frame harness above to measure
frame times on a device.

## Open findings

- Every chapter open loads its page list twice. Caching the read-only view
  above leaves the timing of those requests unchanged.

- With O3a, the episode screen's worst build is about 6 ms longer while its
  processing is 4 ms shorter (see the O3 split above). The cause is believed
  to be timing, but this is unconfirmed.
