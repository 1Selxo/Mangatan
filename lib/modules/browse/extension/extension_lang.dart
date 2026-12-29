import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/modules/browse/extension/widgets/extension_lang_list_tile_widget.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:mangayomi/utils/platform_utils.dart';

/// Extension repositories use mixed casing for the same locale, e.g. en-US.
String sourceLanguageKey(Source source) =>
    source.lang?.trim().toLowerCase() ?? '';

class ExtensionsLang extends ConsumerWidget {
  final ItemType itemType;
  const ExtensionsLang({required this.itemType, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.extensions),
        actions: [
          ShioriMenuButton(
            tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
            items: [
              ShioriMenuItem(
                label: l10n.enable_all,
                icon: Symbols.check_box_rounded,
                onSelected: () =>
                    sourceRepository.setSourcesActive(itemType, true),
              ),
              ShioriMenuItem(
                label: l10n.disable_all,
                icon: Symbols.check_box_outline_blank_rounded,
                onSelected: () =>
                    sourceRepository.setSourcesActive(itemType, false),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder(
        stream: sourceRepository.watchByItemType(itemType),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const ShioriLoading();
          final List<Source> entries = snapshot.data!;
          final groups = entries.groupListsBy(sourceLanguageKey);
          final languages = groups.keys
              .where((language) => language.isNotEmpty)
              .toList();
          if (languages.isEmpty) {
            return ShioriEmptyState(
              icon: Symbols.translate_rounded,
              title: l10n.no_result,
              compact: true,
            );
          }

          languages.sort((a, b) => a.compareTo(b));
          return SuperListView.builder(
            padding: pageInsets(context),
            itemCount: languages.length,
            itemBuilder: (context, index) {
              final lang = languages[index];
              return ExtensionLangListTileWidget(
                lang: lang,
                onChanged: (active) => sourceRepository.setSourcesActive(
                  itemType,
                  active,
                  ids: groups[lang]!.map((s) => s.id).nonNulls.toSet(),
                ),
                value: groups[lang]!.any((s) => s.isActive == true),
              );
            },
          );
        },
      ),
    );
  }
}
