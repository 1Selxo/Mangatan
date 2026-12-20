import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/mining/anki_markers.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';

/// Edit a draft so that backing out never changes the active export profile.
class DictionaryCategoriesScreen extends StatefulWidget {
  const DictionaryCategoriesScreen({
    super.key,
    required this.profile,
    required this.dictionaries,
  });

  final DictionaryProfile profile;
  final List<InstalledDictionary> dictionaries;

  @override
  State<DictionaryCategoriesScreen> createState() =>
      _DictionaryCategoriesScreenState();
}

class _DictionaryCategoriesScreenState
    extends State<DictionaryCategoriesScreen> {
  late final terms = widget.dictionaries
      .where((item) => item.hasTerms)
      .toList();
  late final enabled = widget.profile.effectiveEnabledDictionaries(
    widget.dictionaries.map((item) => item.name),
  );
  late final categories = widget.profile.categoriesFor(
    terms.map((item) => item.name),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dictionary categories'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(categories),
            child: const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Text(
                  widget.profile.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Anki uses the first enabled dictionary with a match in each category. '
                  'Drag dictionaries on the previous screen to change their priority.',
                ),
                const SizedBox(height: 12),
                const SelectableText(
                  'Monolingual  ${AnkiMarker.monolingualDefinition}\n'
                  'Bilingual  ${AnkiMarker.bilingualDefinition}',
                ),
                const SizedBox(height: 12),
                const Text(
                  'None keeps definitions in the general glossary. Exclude keeps them available for lookup and explicit selection only.',
                ),
                const SizedBox(height: 12),
                for (final item in terms) ...[
                  const Divider(),
                  const SizedBox(height: 8),
                  Text(
                    item.displayName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (!enabled.contains(item.name))
                    const Text('Disabled in this profile'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final category in DictionaryCategory.values)
                        ChoiceChip(
                          key: ValueKey('${item.name}/${category.name}'),
                          label: Text(category.label),
                          selected:
                              DictionaryCategory.parse(categories[item.name]) ==
                              category,
                          onSelected: (_) => setState(() {
                            if (category == DictionaryCategory.none) {
                              categories.remove(item.name);
                            } else {
                              categories[item.name] = category.name;
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (terms.isEmpty)
                  const Text('Import a term dictionary to assign categories.'),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset categories'),
                    onPressed: categories.isEmpty
                        ? null
                        : () => setState(categories.clear),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
