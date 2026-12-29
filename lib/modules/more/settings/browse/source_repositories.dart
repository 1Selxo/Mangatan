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
      return sourceRepository.watchRepositoriesByItemType(itemType).map((
        repos,
      ) {
        final counts = <String?, int>{};
        for (final repo in repos) {
          final url = repo?.jsonUrl;
          counts[url] = (counts[url] ?? 0) + 1;
        }
        return counts;
      });
    });

bool _isWebAddress(String? value) {
  final uri = Uri.tryParse(value?.trim() ?? '');
  return uri != null &&
      uri.hasAuthority &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

class SourceRepositories extends ConsumerStatefulWidget {
  final ItemType itemType;
  const SourceRepositories({required this.itemType, super.key});

  @override
  ConsumerState<SourceRepositories> createState() => _SourceRepositoriesState();
}

class _SourceRepositoriesState extends ConsumerState<SourceRepositories> {
  bool isRefreshing = false;

  Future<void> _launchInBrowser(String url) async {
    if (!await ExternalBrowser.open(url.trim()) && mounted) {
      botToast(context.l10n.update_browser_failed);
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
    if (isRefreshing) return;
    setState(() => isRefreshing = true);
    try {
      final refresh = ref.refresh(
        fetchItemSourcesListProvider(
          reFresh: true,
          itemType: widget.itemType,
        ).future,
      );
      await refresh;
    } catch (error, stack) {
      if (mounted) {
        toastError(error, stack: stack, source: 'repository refresh');
      } else {
        recordError(error, stack: stack, source: 'repository refresh');
      }
    } finally {
      if (mounted) setState(() => isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final repositories = ref.watch(
      extensionsRepoStateProvider(widget.itemType),
    );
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
                          if (_isWebAddress(repo.website))
                            ShioriMenuItem(
                              label: l10n.open_in_browser,
                              icon: Symbols.open_in_new_rounded,
                              onSelected: () => _launchInBrowser(repo.website!),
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
    if (!confirmed || !mounted) return;
    final repos = ref
        .read(extensionsRepoStateProvider(widget.itemType))
        .where((r) => r != removedRepo)
        .toList();
    await ref
        .read(extensionsRepoStateProvider(widget.itemType).notifier)
        .set(repos);
    await _removeOrphanSources(removedRepo);
  }

  Future<void> _showAddRepoDialog(BuildContext context) {
    final itemType = widget.itemType;
    return showDialog<void>(
      context: context,
      builder: (_) => _AddRepositoryDialog(itemType: itemType),
    );
  }
}

class _AddRepositoryDialog extends ConsumerStatefulWidget {
  const _AddRepositoryDialog({required this.itemType});

  final ItemType itemType;

  @override
  ConsumerState<_AddRepositoryDialog> createState() =>
      _AddRepositoryDialogState();
}

class _AddRepositoryDialogState extends ConsumerState<_AddRepositoryDialog> {
  final _controller = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Why [input] cannot be added, or null when it can. Index files and base
  /// URLs are both accepted: [getRepoInfos] probes the usual index names.
  String? _repoUrlError(
    String input,
    AppLocalizations l10n,
    List<Repo> entries,
  ) {
    final text = input.trim();
    if (text.isEmpty) return l10n.url_cannot_be_empty;
    if (!_isWebAddress(text)) {
      return l10n.invalid_url_format;
    }
    final alreadyExists = entries.any(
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

  // A dismissed dialog can remain mounted throughout its exit animation.
  bool get _active => mounted && ModalRoute.of(context)?.isCurrent == true;

  Future<void> _add(String text) async {
    if (_loading) return;
    setState(() => _loading = true);
    final l10n = context.l10n;
    try {
      final repo = await ref.read(getRepoInfosProvider(jsonUrl: text).future);
      if (!_active) return;
      if (repo == null) {
        botToast(l10n.unsupported_repo);
        return;
      }
      // Another subscription or visibility change can complete while the
      // index is being fetched. Merge into the latest list.
      final provider = extensionsRepoStateProvider(widget.itemType);
      final current = ref.read(provider);
      if (current.any(
        (r) =>
            r == repo ||
            _sameRepoUrl(r.jsonUrl, text) ||
            _sameRepoUrl(r.jsonUrl, repo.jsonUrl),
      )) {
        botToast(l10n.repo_already_exists);
        return;
      }
      final preset = _repositoryPresets[widget.itemType]!.entries
          .where((e) => _sameRepoUrl(e.value, text))
          .firstOrNull;
      if (preset != null) repo.name = preset.key;
      await ref.read(provider.notifier).set([...current, repo]);
      if (!mounted || !_active) return;
      botToast(l10n.repo_added);
      Navigator.of(context).pop();
    } catch (error, stack) {
      if (_active) {
        toastError(error, stack: stack, source: 'sourceRepositories');
      }
    } finally {
      if (_active) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = ref.watch(extensionsRepoStateProvider(widget.itemType));
    final text = _controller.text.trim();
    final valid = _repoUrlError(text, l10n, entries) == null;
    final presets = _repositoryPresets[widget.itemType]!;
    return ShioriDialog(
      title: l10n.add_extensions_repo,
      content: TextFormField(
        controller: _controller,
        enabled: !_loading,
        // Leave the buttons reachable on TV without opening the keyboard.
        autofocus: !isTv,
        keyboardType: TextInputType.url,
        onChanged: (_) => setState(() {}),
        validator: (value) => _repoUrlError(value ?? '', l10n, entries),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          suffixIcon: PopupMenuButton<String>(
            tooltip: l10n.add_extensions_repo,
            icon: const Icon(Symbols.arrow_drop_down_rounded),
            itemBuilder: (_) => [
              for (final entry in presets.entries)
                PopupMenuItem(
                  value: entry.value,
                  enabled: !entries.any(
                    (r) => _sameRepoUrl(r.jsonUrl, entry.value),
                  ),
                  child: Text(entry.key),
                ),
            ],
            onSelected: (url) => setState(() => _controller.text = url),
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
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(ShioriSpace.s8),
            child: ShioriLoading.inline(),
          )
        else
          ShioriButton(
            label: l10n.add,
            onPressed: valid ? () => _add(text) : null,
          ),
      ],
    );
  }
}
