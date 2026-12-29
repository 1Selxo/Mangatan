import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/mining/anki_markers.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';
import 'package:mangayomi/services/mining/mining_models.dart';

void main() {
  test('round-trips Chimahon-compatible profile state', () {
    const profile = DictionaryProfile(
      id: 'english-study',
      name: 'English study',
      languageCode: 'en',
      anki: AnkiMiningProfile(
        deckName: 'English',
        modelName: 'Lapis',
        tags: ['mangatan', 'english'],
        duplicateScope: 'decks',
        duplicateDeckNames: ['English', 'English::Archive'],
      ),
      dictionaryOrder: ['English Frequency', 'English Dictionary'],
      enabledDictionaries: {'English Dictionary'},
      dictionaryCollapseMode: 'custom',
      dictionaryDisplayModes: {'English Frequency': 'always_collapsed'},
    );

    final restored = DictionaryProfile.fromJson(profile.toJson());

    expect(restored.id, profile.id);
    expect(restored.languageCode, 'en');
    expect(restored.anki.deckName, 'English');
    expect(restored.anki.duplicateScope, 'decks');
    expect(restored.anki.duplicateDeckNames, ['English', 'English::Archive']);
    expect(restored.dictionaryOrder, profile.dictionaryOrder);
    expect(restored.enabledDictionaries, {'English Dictionary'});
    expect(restored.isDictionaryEnabled('English Dictionary'), isTrue);
    expect(restored.isDictionaryEnabled('English Frequency'), isFalse);
  });

  test('empty enabled set means all dictionaries are active', () {
    const profile = DictionaryProfile(id: 'default', name: 'Default');

    expect(profile.isDictionaryEnabled('JMdict'), isTrue);
    expect(profile.isDictionaryEnabled('Frequency'), isTrue);
  });

  test(
    'disabling the last active dictionary cannot turn all the others on',
    () {
      const profile = DictionaryProfile(id: 'default', name: 'Default');
      const names = ['日本語', 'English'];
      final japanese = profile.withDictionaryEnabled(
        'English',
        false,
        installed: names,
      );
      expect(japanese.enabledDictionaries, {'日本語'});
      expect(
        japanese.withDictionaryEnabled('日本語', false, installed: names),
        same(japanese),
      );
      final both = japanese.withDictionaryEnabled(
        'English',
        true,
        installed: names,
      );
      expect(both.enabledDictionaries, isEmpty);
      expect(both.effectiveEnabledDictionaries(names), names.toSet());
    },
  );

  test('preserves every Chimahon cropMode wire value', () {
    for (final mode in AnkiScreenshotMode.values) {
      final profile = DictionaryProfile.fromJson({
        'id': mode.name,
        'name': mode.name,
        'cropMode': mode.wireValue,
      });

      expect(profile.screenshotMode, mode);
      expect(profile.toJson()['cropMode'], mode.wireValue);
    }
    expect(
      DictionaryProfile.fromJson({
        'id': 'old',
        'name': 'Old',
        'cropMode': 'future_mode',
      }).screenshotMode,
      AnkiScreenshotMode.full,
    );
  });

  test('unknown and blank profile languages survive compatible storage', () {
    final profile = DictionaryProfile.fromJson({
      'id': 'legacy',
      'name': 'Legacy',
      'languageCode': 'x-future-language',
    });
    final blank = DictionaryProfile.fromJson({
      'id': 'language-neutral',
      'name': 'Language neutral',
      'languageCode': '',
    });

    expect(profile.languageCode, 'x-future-language');
    expect(blank.languageCode, isEmpty);
  });

  test('install and delete update every Chimahon dictionary field', () {
    const profile = DictionaryProfile(
      id: 'profile',
      name: 'Profile',
      dictionaryOrder: ['Alpha'],
      enabledDictionaries: {'Alpha'},
      dictionaryDisplayModes: {'Alpha': 'always_collapsed'},
    );

    final installed = profile.withInstalledDictionary('Beta');
    expect(installed.dictionaryOrder, ['Alpha', 'Beta']);
    expect(installed.enabledDictionaries, {'Alpha', 'Beta'});

    final deleted = installed.withoutDictionary('Alpha');
    expect(deleted.dictionaryOrder, ['Beta']);
    expect(deleted.enabledDictionaries, {'Beta'});
    expect(deleted.dictionaryDisplayModes, isNot(contains('Alpha')));
  });

  test('importing into a stale enabled set keeps existing dictionaries on', () {
    const profile = DictionaryProfile(
      id: 'profile',
      name: 'Profile',
      dictionaryOrder: ['Remote only'],
      enabledDictionaries: {'Remote only'},
    );

    final installed = profile.withInstalledDictionary(
      'New',
      installedBefore: const ['Local A', 'Local B'],
    );

    expect(
      installed.effectiveEnabledDictionaries(const [
        'Local A',
        'Local B',
        'New',
      ]),
      {'Local A', 'Local B', 'New'},
    );
    expect(installed.enabledDictionaries, contains('Remote only'));
  });
}
