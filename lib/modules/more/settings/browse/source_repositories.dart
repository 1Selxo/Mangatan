import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/services/extension_update.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/fetch_item_sources.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/services/external_browser.dart';

// Choosing a repository fills the URL. Only Add subscribes to it.
const _rawGitHub = 'https://raw.githubusercontent.com';
const _repositoryPresets = {
  ItemType.manga: {
    'Keiyoushi': '$_rawGitHub/keiyoushi/extensions/repo/index.pb',
    'Cursed Manga': '$_rawGitHub/mojuru/cursed-manga-repo/repo/index.pb',
    'FelipeGFA': '$_rawGitHub/FelipeGFA/extensoes/refs/heads/repo/index.pb',
    'CopyManga':
        '$_rawGitHub/LittleSurvival/copymanga-copy20/repo/index.min.json',
    'Kavita': '$_rawGitHub/Kareadita/tach-extension/repo/index.min.json',
    'Suwayomi': '$_rawGitHub/Suwayomi/tachiyomi-extension/repo/index.pb',
  },
  ItemType.anime: {
    'Secozzi':
        '$_rawGitHub/Secozzi/aniyomi-extensions/refs/heads/repo/index.pb',
    'Yuzono': '$_rawGitHub/yuzono/anime-repo/repo/index.min.json',
  },
  ItemType.novel: {
    'LNReader v3':
        '$_rawGitHub/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json',
  },
};

/// How many sources each repository offers, by its index URL; follows the
/// sources as a refresh adds or drops some.
final repoSourceCountsProvider =
    StreamProvider.family<Map<String?, int>, ItemType>((ref, itemType) {
      return sourceRepository.watchByItemType(itemType).map((sources) {
        final counts = <String?, int>{};
        for (final source in sources) {
          final url = source.repo?.jsonUrl;
          counts[url] = (counts[url] ?? 0) + 1;
        }
        return counts;
      });
    });

class SourceRepositories extends ConsumerStatefulWidget {
  final ItemType itemType;
  const SourceRepositories({required this.itemType, super.key});

  @override
  ConsumerState<SourceRepositories> createState() => _SourceRepositoriesState();
}

class _SourceRepositoriesState extends ConsumerState<SourceRepositories> {
  List<Repo> _entries = [];
  String urlInput = "";
  bool isRefreshing = false;

  Future<void> _launchInBrowser(Uri url) async {
    if (!await ExternalBrowser.open(url.toString())) {
      throw 'Could not launch $url';
    }
  }

  /// The repository's name, or the last part of its URL when it has none.
  String _name(Repo repo) {
    if (repo.name != null &&
        repo.name!.isNotEmpty &&
        !repo.name!.endsWith('.json')) {
      return repo.name!;
    }
    if (repo.jsonUrl == null) return "Invalid source - remove it";
    return repo.jsonUrl!
            .replaceAll(RegExp(r'/[^/]+\.json$'), '')
            .split('/')
            .where((s) => s.isNotEmpty)
            .lastOrNull ??
        repo.jsonUrl!;
  }

  Future<void> _refresh() async {
    setState(() => isRefreshing = true);
    final sources = fetchItemSourcesListProvider(
      id: null,
      reFresh: true,
      itemType: widget.itemType,
    );
    ref.invalidate(sources);
    await ref.read(sources.future);
    if (mounted) setState(() => isRefreshing = false);
  }

  /// Why [input] cannot be added, or null when it can. Index files and base
  /// URLs are both accepted: [getRepoInfos] probes the usual index names.
  String? _repoUrlError(String input, AppLocalizations l10n) {
    final text = input.trim();
    if (text.isEmpty) return l10n.url_cannot_be_empty;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !uri.isAbsolute ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return l10n.invalid_url_format;
    }
    final alreadyExists = _entries.any(
      (repo) => _sameRepoUrl(repo.jsonUrl, text),
    );
    return alreadyExists ? l10n.repo_already_exists : null;
  }

  /// Repository URLs match ignoring case, surrounding spaces and one trailing
  /// slash.
  static bool _sameRepoUrl(String? a, String? b) {
    String? normalize(String? url) {
      final clean = url?.trim().toLowerCase();
      if (clean == null || clean.isEmpty) return null;
      return clean.endsWith('/') ? clean.substring(0, clean.length - 1) : clean;
    }

    final first = normalize(a);
    return first != null && first == normalize(b);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final repositories = ref.watch(
      extensionsRepoStateProvider(widget.itemType),
    );
    _entries = repositories;
    final sourceCounts =
        ref.watch(repoSourceCountsProvider(widget.itemType)).asData?.value ??
        const {};
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (widget.itemType) {
          ItemType.manga => l10n.manage_manga_repo_urls,
          ItemType.anime => l10n.manage_anime_repo_urls,
          _ => l10n.manage_novel_repo_urls,
        }),
        actions: [
          if (isRefreshing)
            const Padding(
              padding: EdgeInsets.all(ShioriSpace.s16),
              child: ShioriLoading.inline(),
            )
          else
            IconButton(
              tooltip: l10n.refresh,
              onPressed: _refresh,
              icon: const Icon(Symbols.refresh_rounded),
            ),
        ],
      ),
      body: repositories.isEmpty
          ? ShioriEmptyState(
              icon: Symbols.source_rounded,
              title: l10n.empty_extensions_repo,
              actionLabel: l10n.add_extensions_repo,
              onAction: () => _showAddRepoDialog(context),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: ShioriSpace.s48 * 2),
              itemCount: repositories.length,
              itemBuilder: (context, index) {
                final repo = repositories[index];
                final isHidden = repo.hidden ?? false;
                final count = sourceCounts[repo.jsonUrl] ?? 0;
                return ShioriListRow(
                  leading: const Icon(
                    Symbols.source_rounded,
                    key: Key('repository-icon'),
                  ),
                  title: _name(repo),
                  // What it brings, then where it is.
                  subtitle: [l10n.n_sources(count), ?repo.jsonUrl].join(' · '),
                  // A hidden repository's sources are left out of Browse.
                  dimmed: isHidden,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: isHidden
                            ? l10n.show_repository
                            : l10n.hide_repository,
                        isSelected: !isHidden,
                        onPressed: () => ref
                            .read(
                              extensionsRepoStateProvider(widget.itemType)
                                  .notifier,
                            )
                            .setVisibility(repo, !isHidden),
                        icon: Icon(
                          isHidden
                              ? Symbols.visibility_off_rounded
                              : Symbols.visibility_rounded,
                        ),
                      ),
                      ShioriMenuButton(
                        tooltip: MaterialLocalizations.of(context)
                            .moreButtonTooltip,
                        items: [
                          if (repo.website != null)
                            ShioriMenuItem(
                              label: l10n.open_in_browser,
                              icon: Symbols.open_in_new_rounded,
                              onSelected: () =>
                                  _launchInBrowser(Uri.parse(repo.website!)),
                            ),
                          if (repo.jsonUrl != null)
                            ShioriMenuItem(
                              label: MaterialLocalizations.of(context)
                                  .copyButtonLabel,
                              icon: Symbols.content_copy_rounded,
                              onSelected: () => Clipboard.setData(
                                ClipboardData(text: repo.jsonUrl!),
                              ),
                            ),
                          null,
                          ShioriMenuItem(
                            label: MaterialLocalizations.of(context)
                                .deleteButtonTooltip,
                            icon: Symbols.delete_rounded,
                            destructive: true,
                            onSelected: () => _removeRepo(repo),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddRepoDialog(context),
        icon: const Icon(Symbols.add_rounded),
        label: Text(l10n.add),
      ),
    );
  }

  /// #774: when a repo is removed, drop its *not-installed* sources so they
  /// don't linger as placeholders with a dead install button. Installed
  /// sources (non-empty [Source.sourceCode]) are kept so users don't lose them.
  ///
  /// The address is compared as [isSameRepo] does: a trailing slash or a
  /// capital letter left the listings behind.
  Future<void> _removeOrphanSources(Repo removedRepo) async {
    if (removedRepo.jsonUrl == null) return;
    final orphanIds = sourceRepository
        .getByItemType(widget.itemType)
        .where(
          (s) =>
              isSameRepo(s.repo, removedRepo) &&
              (s.sourceCode?.isEmpty ?? true),
        )
        .map((s) => s.id!)
        .toList();
    if (orphanIds.isNotEmpty) {
      await sourceRepository.deleteAll(orphanIds);
    }
  }

  Future<void> _removeRepo(Repo removedRepo) async {
    final l10n = context.l10n;
    final confirmed = await showShioriConfirm(
      context,
      title: l10n.remove_extensions_repo,
      message: _name(removedRepo),
      confirmLabel: l10n.remove,
      destructive: true,
    );
    if (!confirmed) return;
    final repos = ref
        .read(extensionsRepoStateProvider(widget.itemType))
        .where((r) => r != removedRepo)
        .toList();
    await ref
        .read(extensionsRepoStateProvider(widget.itemType).notifier)
        .set(repos);
    await _removeOrphanSources(removedRepo);
  }

  Future<void> _showAddRepoDialog(BuildContext context) async {
    bool isLoading = false;
    final controller = TextEditingController();
    final presets = _repositoryPresets[widget.itemType]!;
    await showDialog(
      context: context,
      builder: (context) {
        return SizedBox(
          child: StatefulBuilder(
            builder: (context, setState) {
              final l10n = context.l10n;
              return ShioriDialog(
                title: l10n.add_extensions_repo,
                content: TextFormField(
                  controller: controller,
                  // On Android TV, don't autofocus: it instantly pops the
                  // full-screen leanback keyboard over the dialog before the
                  // user can even see the Cancel/Add buttons. Let them navigate
                  // to the field and open the keyboard with select instead.
                  // Phones keep autofocus for the usual ready-to-type flow.
                  autofocus: !isTv,
                  keyboardType: TextInputType.url,
                  onChanged: (value) => setState(() {}),
                  validator: (value) => _repoUrlError(value ?? '', l10n),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  decoration: InputDecoration(
                    suffixIcon: PopupMenuButton<String>(
                      tooltip: l10n.add_extensions_repo,
                      icon: const Icon(Symbols.arrow_drop_down_rounded),
                      itemBuilder: (_) => [
                        for (final entry in presets.entries)
                          PopupMenuItem(
                            value: entry.value,
                            enabled: !_entries.any(
                              (r) => _sameRepoUrl(r.jsonUrl, entry.value),
                            ),
                            child: Text(entry.key),
                          ),
                      ],
                      onSelected: (url) =>
                          setState(() => controller.text = url),
                    ),
                    labelText: l10n.url,
                    hintText: l10n.url_must_end_with_dot_json_or_dot_pb,
                  ),
                ),
                actions: [
                  ShioriButton.quiet(
                    label: l10n.cancel,
                    onPressed: () => Navigator.pop(context),
                  ),
                  StatefulBuilder(
                    builder: (context, setState) {
                      final text = controller.text.trim();
                      final clean = text.toLowerCase();
                      final isValid = _repoUrlError(text, l10n) == null;
                      if (isLoading) {
                        return const Padding(
                          padding: EdgeInsets.all(ShioriSpace.s8),
                          child: ShioriLoading.inline(),
                        );
                      }
                      return ShioriButton(
                        label: l10n.add,
                        onPressed: !isValid
                            ? null
                            : () async {
                                setState(() => isLoading = true);
                                try {
                                  final repoNotifier = ref.read(
                                    extensionsRepoStateProvider(widget.itemType)
                                        .notifier,
                                  );
                                  final currentRepos = ref.read(
                                    extensionsRepoStateProvider(
                                      widget.itemType,
                                    ),
                                  );
                                  final repo = await ref.read(
                                    getRepoInfosProvider(jsonUrl: text).future,
                                  );
                                  if (repo == null) {
                                    if (context.mounted) {
                                      setState(() => isLoading = false);
                                    }
                                    botToast(l10n.unsupported_repo);
                                    return;
                                  }
                                  final repoUrl = repo.jsonUrl
                                      ?.trim()
                                      .toLowerCase();
                                  final isDuplicate = currentRepos.any((r) {
                                    final rUrl = r.jsonUrl
                                        ?.trim()
                                        .toLowerCase();
                                    return (rUrl != null &&
                                            (rUrl == repoUrl ||
                                                rUrl == clean ||
                                                rUrl == '$clean/' ||
                                                '$rUrl/' == clean ||
                                                (repoUrl != null &&
                                                    (rUrl == '$repoUrl/' ||
                                                        '$rUrl/' ==
                                                            repoUrl)))) ||
                                        r == repo;
                                  });
                                  if (isDuplicate) {
                                    setState(() => isLoading = false);
                                    botToast(l10n.repo_already_exists);
                                    return;
                                  }
                                  final preset = presets.entries
                                      .where((e) => _sameRepoUrl(e.value, text))
                                      .firstOrNull;
                                  if (preset != null) repo.name = preset.key;
                                  await repoNotifier.set([
                                    ...currentRepos,
                                    repo,
                                  ]);
                                  botToast(l10n.repo_added);
                                } catch (e, s) {
                                  if (context.mounted) {
                                    setState(() => isLoading = false);
                                  }
                                  toastError(
                                    e,
                                    stack: s,
                                    source: 'sourceRepositories',
                                  );
                                  return;
                                }

                                if (context.mounted) {
                                  Navigator.pop(context);
                                }
                              },
                      );
                    },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    controller.dispose();
  }
}
