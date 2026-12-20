import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/settings/dictionary/dictionary_categories_screen.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/mining/anki_card_builder.dart';
import 'package:mangayomi/services/mining/anki_markers.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';

void main() {
  const profile = DictionaryProfile(
    id: 'ja',
    name: 'Japanese',
    dictionaryOrder: ['Notes', 'Missing', '国語', 'English', 'Second'],
    dictionaryCategories: {
      'Notes': 'exclude',
      'Missing': 'monolingual',
      '国語': 'monolingual',
      'Second': 'monolingual',
      'English': 'bilingual',
    },
  );
  const anki = AnkiMiningProfile(
    fieldMap: {
      'Mono': AnkiMarker.monolingualDefinition,
      'Bi': AnkiMarker.bilingualDefinition,
      'General': AnkiMarker.glossary,
      'First': AnkiMarker.glossaryFirst,
      'Names': AnkiMarker.dictionary,
      'Selected': AnkiMarker.selectedGlossary,
      'Notes': '{single-glossary-notes}',
    },
  );
  const context = MiningContext(sentence: '猫です。', sourceTitle: 'Sample');
  HoshiGlossaryEntry sense(String name, String text) => HoshiGlossaryEntry(
    dictName: name,
    glossary: text,
    definitionTags: '',
    termTags: '',
  );
  HoshiLookupResult lookup(List<HoshiGlossaryEntry> entries) =>
      HoshiLookupResult(
        matched: '猫',
        deinflected: '猫',
        trace: const [],
        preprocessorSteps: 0,
        term: HoshiTermResult(
          expression: '猫',
          reading: 'ねこ',
          rules: 'n',
          score: 1,
          glossaries: entries,
          frequencies: const [],
          pitches: const [],
        ),
      );

  test('categories round trip and follow dated revisions', () {
    expect(
      DictionaryProfile.fromJson(profile.toJson()).dictionaryCategories,
      profile.dictionaryCategories,
    );
    expect(
      profile.withoutDictionary('国語').dictionaryCategories,
      isNot(contains('国語')),
    );
    final restored = DictionaryProfile.fromJson({
      'dictionaryCategories': {
        'Unknown': 'other',
        'Unset': 'none',
        'JMdict [2025-01-01]': 'bilingual',
      },
    });
    expect(restored.categoriesFor(['JMdict [2026-01-01]']), {
      'JMdict [2026-01-01]': 'bilingual',
    });
    expect(DictionaryProfile.fromJson({}).dictionaryCategories, isEmpty);
  });

  test('Anki fields auto-detect both category markers', () {
    for (final name in [
      'Monolingual',
      'MonolingualDefinition',
      'Monolingual Definition',
    ]) {
      expect(
        AnkiMarker.autoDetectTemplate(name, 1),
        AnkiMarker.monolingualDefinition,
      );
    }
    for (final name in [
      'Bilingual',
      'BilingualDefinition',
      'Bilingual-definition',
    ]) {
      expect(
        AnkiMarker.autoDetectTemplate(name, 1),
        AnkiMarker.bilingualDefinition,
      );
    }
  });

  test(
    'takes all senses of the first matching dictionary in profile order',
    () async {
      final pending =
          await const AnkiCardBuilder(
            dictionaryProfile: profile,
            dictionaryTitles: {'English': 'JMdict'},
          ).buildPending(
            profile: anki,
            context: context,
            result: lookup([
              sense('Notes', 'private'),
              sense('Second', 'fallback'),
              sense('JMdict', 'cat'),
              sense('国語', '動物'),
              sense('国語', 'ねこ'),
            ]),
            renderedContent: const {
              'selectedDictionary': 'Notes',
              'glossary': 'private',
              'glossaryFirst': 'private',
              'singleGlossaries': '{"JMdict":"<em>cat</em>","Notes":"private"}',
            },
          );
      final fields = pending.placeholderDraft.fields;
      expect((await pending.prepare(null)).draft.fields, fields);
      expect(fields['Mono'], contains('動物'));
      expect(fields['Mono'], contains('ねこ'));
      expect(fields['Mono'], isNot(contains('fallback')));
      expect(fields['Bi'], '<em>cat</em>');
      expect(fields['First'], fields['Mono']);
      expect(fields['Names'], '国語, JMdict, Second');
      expect(fields['General'], isNot(contains('private')));
      expect(fields['General'], contains('<em>cat</em>'));
      expect(fields['Notes'], 'private');
      expect(fields['Selected'], 'private');
    },
  );

  test('excluded entries remain explicitly selectable, unmatched fields stay empty', () async {
    final draft = await const AnkiCardBuilder(dictionaryProfile: profile).build(
      profile: anki,
      context: context,
      result: lookup([sense('Notes', 'chosen')]),
      renderedContent: const {
        'selectedDictionary': 'Notes',
        'glossary': 'chosen',
      },
    );
    for (final field in ['Mono', 'Bi', 'General', 'First', 'Names']) {
      expect(draft.fields[field], isEmpty, reason: field);
    }
    expect(draft.fields['Selected'], contains('chosen'));
    expect(draft.fields['Notes'], contains('chosen'));
  });

  testWidgets(
    'categories only list term dictionaries and save profile changes',
    (tester) async {
      Map<String, String>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context)
                      .push<Map<String, String>>(
                        MaterialPageRoute(
                          builder: (_) => const DictionaryCategoriesScreen(
                            profile: DictionaryProfile(
                              id: 'ja',
                              name: 'Japanese',
                            ),
                            dictionaries: [
                              InstalledDictionary(
                                name: 'JMdict',
                                hasTerms: true,
                                hasFrequencies: false,
                                hasPitch: false,
                              ),
                              InstalledDictionary(
                                name: 'Freq',
                                hasTerms: false,
                                hasFrequencies: true,
                                hasPitch: false,
                              ),
                            ],
                          ),
                        ),
                      );
                },
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Freq'), findsNothing);
      await tester.tap(find.text('Bilingual'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, {'JMdict': 'bilingual'});
    },
  );
}
