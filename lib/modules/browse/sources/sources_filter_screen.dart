import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/browse/extension/extension_lang.dart'
    show sourceLanguageKey;
import 'package:mangayomi/modules/widgets/custom_sliver_grouped_list_view.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/modules/browse/sources/widgets/source_list_tile.dart';
import 'package:mangayomi/utils/language.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class SourcesFilterScreen extends ConsumerWidget {
  final ItemType itemType;
  const SourcesFilterScreen({required this.itemType, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    final showNSFW = ref.watch(showNSFWStateProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sources)),
      body: Padding(
        // Same inset as the other TV list screens; zero off-TV.
        padding: const EdgeInsets.only(top: ShioriSpace.s12).add(tvPageInsets),
        child: StreamBuilder(
          stream: sourceRepository.watchWithCodeByItemType(itemType),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const ShioriLoading();
            final entries = snapshot.data!
                .where((e) => showNSFW || !(e.isNsfw ?? false))
                .toList();
            if (entries.isEmpty) {
              return ShioriEmptyState(
                icon: Symbols.extension_rounded,
                title: l10n.no_sources_installed,
                compact: true,
              );
            }
            final groups = entries.groupListsBy(sourceLanguageKey);
            final active = {
              for (final group in groups.entries)
                if (group.value.any((source) => source.isActive == true))
                  group.key,
            };
            return CustomScrollView(
              slivers: [
                CustomSliverGroupedListView<Source, String>(
                  elements: entries,
                  groupBy: sourceLanguageKey,
                  groupSeparatorBuilder: (language) => ShioriSwitchRow(
                    value: active.contains(language),
                    onChanged: (enabled) => sourceRepository.setSourcesActive(
                      itemType,
                      enabled,
                      ids: groups[language]!.map((s) => s.id).nonNulls.toSet(),
                    ),
                    title: language.isEmpty
                        ? l10n.unknown
                        : languageName(context, language),
                  ),
                  itemBuilder: (context, element) {
                    if (!active.contains(sourceLanguageKey(element))) {
                      return const SizedBox.shrink();
                    }
                    return CheckboxListTile(
                      secondary: SourceIcon(
                        iconUrl: element.iconUrl,
                        source: element,
                      ),
                      onChanged: (bool? value) {
                        sourceRepository.save(element..isAdded = value);
                      },
                      value: element.isAdded ?? false,
                      title: Text(sourceListName(element)),
                    );
                  },
                  groupComparator: (first, second) => first.compareTo(second),
                  itemComparator: (first, second) =>
                      sourceListName(first).compareTo(sourceListName(second)),
                  order: GroupedListOrder.ASC,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
