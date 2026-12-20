import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/anime/providers/state_provider.dart';
import 'package:mangayomi/modules/anime/utils/mpv_subtitle_options.dart';
import 'package:mangayomi/modules/more/settings/player/player_subtitle_screen.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      await Isar.initializeIsarCore(download: true);
    } finally {
      HttpOverrides.global = overrides;
    }
  });

  setUp(() async {
    dbWriteQueue.reset();
    directory = Directory.systemTemp.createTempSync('subtitle_override');
    isar = await Isar.open(
      [SettingsSchema, SourceSchema],
      directory: directory.path,
      name: 'subtitle_override_${directory.path.hashCode}',
    );
    await isar.writeTxn(() => isar.settings.put(Settings()));
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  testWidgets(
    'subtitle sliders and manual outline survive reopening settings',
    (tester) async {
      // Start the queue inside the widget test's clock so pump drains writes.
      dbWriteQueue.reset();
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<void> openSettings() async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            child: const MaterialApp(home: PlayerSubtitleScreen()),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tapSliderCenter(String title) async {
        await tester.tap(
          find.descendant(
            of: find.widgetWithText(ListTile, title),
            matching: find.byType(Slider),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openSettings();
      await tapSliderCenter('Font thickness');
      expect(find.text('500'), findsOneWidget);
      await tester.tap(find.text('Automatic outline thickness'));
      await tester.pumpAndSettle();
      await tapSliderCenter('Outline thickness');
      await tapSliderCenter('Shadow thickness');
      expect(find.text('500'), findsOneWidget);
      expect(find.text('4.00px'), findsOneWidget);
      expect(find.text('6.00px'), findsOneWidget);

      await openSettings();
      expect(find.text('500'), findsOneWidget);
      expect(find.text('4.00px'), findsOneWidget);
      expect(find.text('6.00px'), findsOneWidget);

      await tester.tap(find.text('Automatic outline thickness'));
      await tester.pumpAndSettle();
      expect(find.text('Outline thickness'), findsNothing);
      expect(find.text('6.00px'), findsOneWidget);
    },
  );

  test(
    'repairing partial subtitle settings keeps custom appearance and position',
    () async {
      final settings = Settings(
        playerSubtitleSettings: PlayerSubtitleSettings(
          fontWeight: 900,
          position: -20,
          outlineThickness: 0,
          shadowThickness: 2.75,
          overrideAssSubtitles: null,
        ),
      );
      await isar.writeTxn(() => isar.settings.put(settings));
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final subtitles = container.read(subtitleSettingsStateProvider);
      expect(subtitles.overrideAssSubtitles, isFalse);
      expect(subtitles.fontWeight, 900);
      expect(subtitles.position, -20);
      expect(subtitles.outlineThickness, 0);
      expect(subtitles.shadowThickness, 2.75);
      await dbWriteQueue.run(() {});
      expect(
        isar.settings.getSync(227)!.playerSubtitleSettings!.toJson(),
        subtitles.toJson(),
      );
    },
  );

  test('the player is told each time the ASS override is switched', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    // What the player's listener sends to mpv, one entry per change.
    final sent = <String>[];
    container.listen(subtitleSettingsStateProvider, (previous, next) {
      sent.add(mpvSubtitleStyle(next)['sub-ass-override']!);
    });
    final notifier = container.read(subtitleSettingsStateProvider.notifier);

    notifier.setOverrideAss(true);
    notifier.setOverrideAss(false);
    notifier.setOverrideAss(true);

    expect(sent, ['force', 'yes', 'force']);
    expect(container.read(overrideAssSubtitlesStateProvider), isTrue);
  });
}
