import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/main_view/providers/tv_mode_provider.dart';
import 'package:mangayomi/modules/more/settings/dictionary/dictionary_settings_section.dart';
import 'package:mangayomi/modules/more/settings/settings_screen.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:shiori/shiori.dart';

void main() {
  test('dictionary settings match the Chimahon learning categories', () {
    expect(DictionarySettingsSection.values.map((section) => section.title), [
      'Dictionaries & audio',
      'Dictionary popup',
      'Anki',
    ]);
    expect(DictionarySettingsSection.values.map((section) => section.summary), [
      'Import, order, enable',
      'Layout, theme, OCR',
      'Deck, fields, export',
    ]);
  });

  testWidgets('settings list exposes the sectioned learning entries', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeOnlyTvModeProvider.overrideWith(_TestAnimeOnlyTvMode.new),
          hideItemsStateProvider.overrideWith(_TestHideItems.new),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
      ),
    );

    for (final section in [
      'App',
      'Reading and watching',
      'Learning',
      'Sources and services',
    ]) {
      expect(
        find.descendant(
          of: find.byType(ShioriGroupLabel),
          matching: find.text(section),
        ),
        findsOneWidget,
      );
    }
    for (final section in DictionarySettingsSection.values) {
      expect(find.text(section.title), findsOneWidget);
      expect(find.text(section.summary), findsOneWidget);
    }
    expect(find.text('Dictionary & OCR'), findsNothing);
  });
}

class _TestAnimeOnlyTvMode extends AnimeOnlyTvMode {
  @override
  bool build() => false;
}

class _TestHideItems extends HideItemsState {
  @override
  List<String> build() => const [];
}
