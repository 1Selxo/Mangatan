import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/repositories/history_repository.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/router/push_router.dart';
import 'package:mangayomi/services/extension_update.dart';
import 'package:mangayomi/services/fetch_sources_list.dart';
import 'package:mangayomi/services/get_popular.dart';
import 'package:mangayomi/services/perf/device_samples.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:mangayomi/services/reading_profiles.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Activity and diagnostics'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: 'Continue'),
            Tab(text: 'Extensions'),
            Tab(text: 'Performance'),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: const TabBarView(
              children: [_Continue(), _Extensions(), _Performance()],
            ),
          ),
        ),
      ),
    ),
  );
}

typedef ResumeEstimate = ({double? fraction, int? minutes});
ResumeEstimate estimateRemaining(
  ItemType type,
  Chapter chapter, {
  required num total,
}) {
  final position = double.tryParse(chapter.lastPageRead ?? '') ?? 0;
  if (total <= 0 || !total.isFinite || !position.isFinite) {
    return (fraction: null, minutes: null);
  }
  final fraction = (type == ItemType.novel ? position : position / total).clamp(
    0.0,
    1.0,
  );
  final minutes = switch (type) {
    ItemType.anime => total / 60000,
    ItemType.manga => total / 2,
    ItemType.novel => total.toDouble(),
  };
  return (fraction: fraction, minutes: (minutes * (1 - fraction)).ceil());
}

class _Continue extends StatefulWidget {
  const _Continue();
  @override
  State<_Continue> createState() => _ContinueState();
}

class _ContinueState extends State<_Continue> {
  late final _recent = historyRepository
      .watchRecentChapters(limit: 100)
      .asyncMap((chapters) async {
        final seen = <int>{};
        final entries = <Chapter>[];
        for (final chapter in chapters.nonNulls) {
          if (chapter.mangaId == null ||
              !seen.add(chapter.mangaId!) ||
              chapter.isRead == true) {
            continue;
          }
          await chapter.manga.load();
          if (chapter.manga.value != null) entries.add(chapter);
        }
        return entries;
      });
  @override
  Widget build(BuildContext context) {
    if (settingsRepository.currentOrNull?.incognitoMode == true) {
      return const Center(child: Text('History hidden in incognito mode'));
    }
    return StreamBuilder(
      stream: _recent,
      builder: (context, data) {
        if (data.hasError) return ErrorState(detail: data.error.toString());
        if (!data.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = data.data!;
        if (items.isEmpty) {
          return const Center(
            child: Text('No partially finished chapters or episodes'),
          );
        }
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (context, index) {
            final chapter = items[index];
            final manga = chapter.manga.value!;
            final total = switch (manga.itemType) {
              ItemType.manga => ReadingProfile.series(
                'manga',
                manga.id,
              ).get('pages.${chapter.id}', 0),
              ItemType.novel => ReadingProfile.series(
                'novel',
                manga.id,
              ).get('minutes.${chapter.id}', 0.0),
              ItemType.anime => int.tryParse(chapter.duration ?? '') ?? 0,
            };
            final eta = estimateRemaining(
              manga.itemType,
              chapter,
              total: total,
            );
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 8,
              ),
              leading: Icon(switch (manga.itemType) {
                ItemType.anime => Icons.play_circle_outline,
                ItemType.manga => Icons.auto_stories_outlined,
                ItemType.novel => Icons.menu_book_outlined,
              }),
              title: Text(
                manga.name ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chapter.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (eta.fraction != null) ...[
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: eta.fraction),
                    const SizedBox(height: 4),
                    Text(
                      '${(eta.fraction! * 100).floor()}%  ·  ~${eta.minutes} min left',
                    ),
                  ],
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  pushMangaReaderView(context: context, chapter: chapter),
            );
          },
        );
      },
    );
  }
}

typedef _Catalog = ({List<int> ids, List<Manga> missing});

class _Extensions extends StatefulWidget {
  const _Extensions();
  @override
  State<_Extensions> createState() => _ExtensionsState();
}

class _ExtensionsState extends State<_Extensions> {
  late Future<_Catalog> _catalog = _load();
  final _results = <int, String>{};
  final _running = <int>{};
  Future<_Catalog> _load() async {
    final ids = await sourceRepository.installedIdsByName();
    final available = ids.toSet()
      ..removeAll(await sourceRepository.obsoleteIds());
    final favorites = await mangaRepository.getFavoritesAsync();
    final missing = favorites
        .where(
          (m) =>
              m.isLocalArchive != true &&
              m.source != 'local' &&
              m.sourceId != null &&
              !available.contains(m.sourceId),
        )
        .toList();
    return (ids: ids, missing: missing);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _catalog,
    builder: (context, data) {
      if (data.hasError) {
        return ErrorState(
          detail: data.error.toString(),
          onRetry: () => setState(() => _catalog = _load()),
        );
      }
      if (!data.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final catalog = data.data!;
      final missing = catalog.missing;
      return RefreshIndicator(
        onRefresh: () async {
          setState(() => _catalog = _load());
          await _catalog;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: catalog.ids.length + missing.length + 1,
          itemBuilder: (context, index) {
            if (index < missing.length) {
              final manga = missing[index];
              return ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: Text(manga.name ?? ''),
                subtitle: Text(
                  '${manga.source} unavailable · Find another source',
                ),
                onTap: () => context.push('/migrate', extra: manga),
              );
            }
            if (index == missing.length) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  catalog.ids.isEmpty
                      ? 'No installed extensions'
                      : '${catalog.ids.length} installed · Tap a check button to request the first page of popular titles.',
                ),
              );
            }
            final id = catalog.ids[index - missing.length - 1];
            return _SourceCheck(
              key: ValueKey((_catalog, id)),
              id: id,
              results: _results,
              running: _running,
              changed: () {
                if (mounted) setState(() {});
              },
            );
          },
        ),
      );
    },
  );
}

class _SourceCheck extends ConsumerStatefulWidget {
  const _SourceCheck({
    super.key,
    required this.id,
    required this.results,
    required this.running,
    required this.changed,
  });
  final int id;
  final Map<int, String> results;
  final Set<int> running;
  final VoidCallback changed;
  @override
  ConsumerState<_SourceCheck> createState() => _SourceCheckState();
}

class _SourceCheckState extends ConsumerState<_SourceCheck> {
  late final _source = sourceRepository.findByIdAsync(widget.id);
  Future<void> _check(Source source) async {
    final state = widget;
    if (!state.running.add(state.id)) return;
    setState(() {});
    final timer = Stopwatch()..start();
    try {
      final result = await ref
          .refresh(getPopularProvider(source: source, page: 1).future)
          .timeout(const Duration(seconds: 20));
      final seconds = (timer.elapsedMilliseconds / 1000).toStringAsFixed(1);
      state.results[state.id] = (result?.list.isEmpty ?? true)
          ? 'No titles returned · Check settings'
          : '${timer.elapsed.inSeconds >= 3 ? "Slow" : "Working"} · ${seconds}s';
    } catch (e) {
      state.results[state.id] =
          recoveryHint(e.toString()) ??
          'Check failed · Open the source for details';
    } finally {
      state.running.remove(state.id);
      state.changed();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _source,
    builder: (context, data) {
      final s = data.data;
      if (s == null) {
        return data.hasError
            ? const ListTile(title: Text('Could not read extension'))
            : const SizedBox(height: 72);
      }
      final status = [
        s.itemType.name,
        if (s.lang?.isNotEmpty == true) s.lang!,
        if (s.version != null) 'v${s.version}',
        if (s.isObsolete == true)
          'Removed from repository'
        else if (s.isActive == false)
          'Hidden in Browse'
        else if (isForeignUpdate(s))
          'Other repository · Review before updating'
        else if (compareVersions(s.version ?? '', s.versionLast ?? '') < 0)
          'Update available',
      ];
      return ListTile(
        title: Text(s.name ?? ''),
        subtitle: Text(
          [status.join(' · '), ?widget.results[widget.id]].join('\n'),
        ),
        trailing: widget.running.contains(widget.id)
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(),
              )
            : IconButton(
                tooltip: 'Check source',
                onPressed: () => _check(s),
                icon: const Icon(Icons.network_check),
              ),
      );
    },
  );
}

class _Performance extends StatefulWidget {
  const _Performance();
  @override
  State<_Performance> createState() => _PerformanceState();
}

class _PerformanceState extends State<_Performance> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await DeviceSamples.sample();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final points = DeviceSamples.samples;
    final slow = PerfMetrics.samples.reversed
        .where(
          (s) =>
              !s.succeeded ||
              s.total.inMilliseconds > 500 ||
              (s.frames?.jankyFrames ?? 0) > 0,
        )
        .take(30);
    String signed(int n) => n > 0 ? '+$n' : '$n';
    return ListView(
      children: [
        ListTile(
          title: const Text('Session overview'),
          trailing: IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ),
        if (points.isNotEmpty) ...[
          ListTile(
            leading: const Icon(Icons.memory),
            title: Text(
              '${(points.last.memory / 1048576).round()} MiB resident',
            ),
            subtitle: Text(
              '${signed(((points.last.memory - points.first.memory) / 1048576).round())} MiB over ${points.last.time.difference(points.first.time).inMinutes} min · Includes caches',
            ),
          ),
          if (points.last.charge != null && points.first.charge != null)
            ListTile(
              leading: const Icon(Icons.battery_std),
              title: Text('Device battery · ${points.last.charge}%'),
              subtitle: Text(
                '${signed(points.last.charge! - points.first.charge!)} percentage points across all apps',
              ),
            ),
        ],
        const Divider(),
        const ListTile(
          title: Text('Slow or failed actions'),
          subtitle: Text('Over 500 ms, missed frame budgets or errors'),
        ),
        if (slow.isEmpty)
          const ListTile(title: Text('No issues recorded this session')),
        for (final sample in slow)
          ListTile(
            title: Text(sample.flow.replaceAll('_', ' ')),
            trailing: Text('${sample.total.inMilliseconds} ms'),
            subtitle: Text(
              [
                '${sample.network.inMilliseconds} ms network',
                '${sample.processing.inMilliseconds} ms processing',
                if (sample.frames != null)
                  '${sample.frames!.droppedFrames} dropped frames',
                if (!sample.succeeded) 'Failed',
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}
