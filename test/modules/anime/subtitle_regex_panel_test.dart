import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_regex_panel.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/subtitles/subtitle_regex_filters.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('REGEX opens above the track sheet and returns to it', (
    tester,
  ) async {
    await Hive.openBox<dynamic>('mining_preferences', bytes: Uint8List(0));
    addTearDown(Hive.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (playerContext) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: playerContext,
                  useRootNavigator: true,
                  builder: (_) => TextButton(
                    onPressed: () => showSubtitleRegexPanel(playerContext),
                    child: const Text('REGEX'),
                  ),
                ),
                child: const Text('Tracks'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tracks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('REGEX'));
    await tester.pumpAndSettle();
    final panel = find.byType(SubtitleFilterSettingWidget);
    final panelContext = tester.element(panel);
    expect(
      Navigator.of(panelContext),
      same(Navigator.of(panelContext, rootNavigator: true)),
    );
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('REGEX').hitTestable(), findsOneWidget);
    expect(find.text('Subtitle regex'), findsNothing);
  });

  testWidgets(
    'REGEX previews changes, warns and saves without losing the source',
    (tester) async {
      await Hive.openBox<dynamic>('mining_preferences', bytes: Uint8List(0));
      addTearDown(Hive.close);
      await tester.binding.setSurfaceSize(const Size(360, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showSubtitleRegexPanel(context, sample: '（話者） NOTE: こんにちは'),
                child: const Text('REGEX'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final item = find.text(label);
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await tap('REGEX');
      await tap('Remove speaker names');
      expect(find.text('NOTE: こんにちは'), findsOneWidget);
      await tap('Enable custom regex');
      final field = find.byType(TextFormField);
      await tester.ensureVisible(field);
      await tester.enterText(field, '[');
      await tester.pumpAndSettle();
      expect(
        find.text('Invalid regex. This pattern is ignored.'),
        findsOneWidget,
      );
      expect(find.text('NOTE: こんにちは'), findsOneWidget);
      await tester.enterText(field, '(?i)note:');
      await tester.pumpAndSettle();
      expect(find.text('こんにちは'), findsOneWidget);
      expect(
        find.text('Invalid regex. This pattern is ignored.'),
        findsNothing,
      );
      await tap('None');
      expect(find.text('（話者） NOTE: こんにちは'), findsOneWidget);
      final settings = SubtitleRegexFilterOptions.fromJson(
        await MiningPreferences.getSubtitleRegexFilters(),
      );
      expect(settings.enabled, isFalse);
      expect(settings.customRegexPattern, '(?i)note:');
      await tap('Enable custom regex');
      expect(find.text('(?i)note:'), findsOneWidget);
    },
  );
}
