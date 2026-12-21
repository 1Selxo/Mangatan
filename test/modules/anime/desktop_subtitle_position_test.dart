import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/anime/providers/state_provider.dart';
import 'package:mangayomi/modules/anime/widgets/custom_seekbar.dart';
import 'package:mangayomi/modules/anime/widgets/desktop.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_view.dart';
import 'package:mangayomi/services/subtitles/subtitle_regex_filters.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class _Player extends PlatformPlayer {
  _Player() : super(configuration: const PlayerConfiguration()) {
    state = const PlayerState(
      subtitle: ['今日の天気', 'Today’s weather'],
      duration: Duration(minutes: 25),
    );
  }
}

class _Controller extends Fake implements VideoController {
  @override
  final player = Player(platformPlayer: _Player());
}

void main() {
  testWidgets(
    'a paused subtitle updates and restores as custom filters change',
    (tester) async {
      await Hive.openBox('mining_preferences', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final controller = _Controller();
      addTearDown(controller.player.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CustomSubtitleView(
                controller: controller,
                configuration: const SubtitleViewConfiguration(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('今日の天気', findRichText: true), findsWidgets);
      expect(find.textContaining('weather', findRichText: true), findsNothing);
      await SubtitleRegexFilterState.set(
        const SubtitleRegexFilterOptions(
          customRegexEnabled: true,
          customRegexPattern: '^今日の',
        ),
      );
      await tester.pump();
      expect(find.text('天気', findRichText: true), findsWidgets);
      expect(find.text('今日の天気', findRichText: true), findsNothing);
      await SubtitleRegexFilterState.set(
        const SubtitleRegexFilterOptions(
          customRegexEnabled: true,
          customRegexPattern: '[',
        ),
      );
      await tester.pump();
      expect(find.text('今日の天気', findRichText: true), findsWidgets);
      await SubtitleRegexFilterState.set(const SubtitleRegexFilterOptions());
      await tester.pump();
      expect(find.text('今日の天気', findRichText: true), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'approaching a subtitle for lookup keeps the timeline hidden and the word still',
    (tester) async {
      await Hive.openBox('player_hotkeys', bytes: Uint8List(0));
      await Hive.openBox('mining_preferences', bytes: Uint8List(0));
      await Hive.openBox('hachidori_preferences', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final controller = _Controller();
      addTearDown(controller.player.dispose);
      final marks = ValueNotifier<List<(String, int)>>([]);
      addTearDown(marks.dispose);
      final lookup = Completer<MiningContext>();
      var lookups = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            subtitleSettingsStateProvider.overrideWithValue(
              PlayerSubtitleSettings(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DesktopControllerWidget(
                videoController: controller,
                topButtonBarWidget: const SizedBox(height: 48),
                primaryButtonBarWidget: const SizedBox.expand(),
                bottomButtonBarWidget: const SizedBox(height: 48),
                tempDuration: (_) {},
                doubleSpeed: (_) {},
                defaultSkipIntroLength: 85,
                desktopFullScreenPlayer: (_) {},
                chapterMarks: marks,
                subtitleMiningContextBuilder: (_) {
                  lookups++;
                  return lookup.future;
                },
              ),
            ),
          ),
        ),
      );
      // The prewarmed dictionary can keep scheduling frames offstage.
      Future<void> finishTransitions() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await finishTransitions();
      final text = find.text('今日の天気', findRichText: true).last;
      final timeline = find.byType(CustomSeekBar);
      final raised = tester.getRect(text);
      expect(raised.bottom, lessThan(tester.getTopLeft(timeline).dy));

      await tester.pump(const Duration(seconds: 3));
      await finishTransitions();
      expect(timeline, findsNothing);
      final lowered = tester.getRect(text);
      expect(lowered.bottom, greaterThan(raised.bottom));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(300, 240));
      await mouse.moveTo(const Offset(360, 400));
      await tester.pump(const Duration(milliseconds: 60));
      await mouse.moveTo(lowered.center);
      await tester.pump(const Duration(milliseconds: 500));
      expect(lookups, 1);
      expect(timeline, findsNothing);
      expect(tester.getRect(text), lowered);

      await mouse.moveTo(const Offset(300, 240));
      await finishTransitions();
      expect(timeline, findsOneWidget);
      expect(tester.getRect(text), raised);

      // Entering the word from visible controls fades them out. The lookup
      // target must stay at the height where the pointer found it.
      await mouse.moveTo(raised.center);
      await finishTransitions();
      expect(timeline, findsNothing);
      expect(tester.getRect(text), raised);
      await mouse.down(raised.center);
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 300));
      expect(timeline, findsNothing);
      expect(tester.getRect(text), raised);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
