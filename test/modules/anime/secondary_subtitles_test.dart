import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/modules/anime/utils/secondary_subtitles.dart';
import 'package:mangayomi/modules/anime/widgets/secondary_subtitle_picker.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_view.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class _Profile extends ReadingProfile {
  _Profile() : super('dual-test');
  final values = <String, Object?>{};

  @override
  T get<T>(String key, T fallback) {
    final value = values[key];
    return value is T ? value : fallback;
  }

  @override
  Future<void> set(String key, Object? value) async {
    values[key] = value;
  }
}

class _Mpv extends Fake implements NativePlayer {
  final properties = {
    'current-tracks/sub/id': '1',
    'secondary-sid': 'no',
    'track-list/count': '4',
  };
  final commands = <List<String>>[];
  bool failImport = false;
  bool rejectDelay = false;
  Completer<void>? pending;
  Future<void> Function(String)? onText;

  @override
  Future<void> observeProperty(
    String property,
    Future<void> Function(String) listener, {
    bool waitForInitialization = true,
  }) async {
    expect(property, 'secondary-sub-text');
    expect(onText, isNull);
    onText = listener;
  }

  @override
  Future<void> unobserveProperty(
    String property, {
    bool waitForInitialization = true,
  }) async {
    expect(property, 'secondary-sub-text');
    expect(onText, isNotNull);
    onText = null;
  }

  @override
  final release = <Future<void> Function()>[];

  @override
  Future<String> getProperty(
    String property, {
    bool waitForInitialization = true,
  }) async => properties[property] ?? '';

  @override
  Future<void> setProperty(
    String property,
    String value, {
    bool waitForInitialization = true,
  }) async {
    if (property == 'secondary-sub-delay' && rejectDelay) return;
    properties[property] = value;
  }

  @override
  Future<void> command(
    List<String> command, {
    bool waitForInitialization = true,
  }) async {
    commands.add(command);
    await pending?.future;
    if (failImport) return;
    final n = int.parse(properties['track-list/count']!);
    properties['track-list/$n/type'] = 'sub';
    properties['track-list/$n/id'] = '${n + 3}';
    properties['track-list/count'] = '${n + 1}';
  }
}

void main() {
  final primary = SubtitleTrack('1', 'Dialogue', 'jpn');
  final second = SubtitleTrack('2', 'Translation', 'eng');
  final file = SubtitleTrack.uri(
    '/tmp/translation.ass',
    title: 'translation.ass',
  );
  late _Mpv mpv;
  late _Profile profile;
  late SecondarySubtitles subtitles;

  setUp(() {
    mpv = _Mpv();
    profile = _Profile();
    subtitles = SecondarySubtitles(mpv, profile);
  });

  tearDown(() async {
    subtitles.dispose();
    for (final cleanup in mpv.release) {
      await cleanup();
    }
  });

  test(
    'primary text ignores the secondary slot and preserves multiline ASS cues',
    () {
      const cue = [' 一行目\n二行目 ', ' Line 1\nLine 2 '];
      expect(primarySubtitleText(cue), '一行目\n二行目');
      expect(primarySubtitleText(['', 'English']), isEmpty);
      expect(primarySubtitleText([]), isEmpty);
    },
  );

  test('offers distinct text tracks, excluding the primary and bitmaps', () {
    final another = SubtitleTrack('3', 'Translation', 'eng');
    final options = subtitles.choices(
      [
        SubtitleTrack.auto(),
        SubtitleTrack.no(),
        primary,
        second,
        another,
        file,
        file,
        SubtitleTrack('4', 'Bitmap', 'fr', codec: 'hdmv_pgs_subtitle'),
      ],
      primary: primary,
      primaryId: '1',
    );
    expect(options, unorderedEquals([second, another, file]));
  });

  test(
    'selecting and disabling secondary subtitles never writes sid',
    () async {
      mpv.properties['secondary-sub-text'] = 'Paused';
      await subtitles.select(second);
      expect(mpv.properties['secondary-sid'], '2');
      expect(mpv.properties['secondary-sub-visibility'], 'no');
      expect(subtitles.text, 'Paused');
      final onText = mpv.onText!;
      await onText(' Line 1\nLine 2 ');
      expect(subtitles.text, 'Line 1\nLine 2');
      await subtitles.beforePrimaryChange(primary);
      expect(subtitles.selected, second);
      expect(subtitles.text, 'Line 1\nLine 2');
      await onText('');
      expect(subtitles.text, isEmpty);
      await subtitles.beforePrimaryChange(second);
      expect(mpv.properties['secondary-sid'], 'no');
      expect(mpv.onText, isNull);
      await onText('late cue');
      expect(subtitles.text, isEmpty);
      expect(subtitles.selected, isNull);
      expect(mpv.properties, isNot(contains('sid')));
    },
  );

  test(
    'missing or read-only secondary delay leaves both tracks intact',
    () async {
      await subtitles.select(second);
      expect(subtitles.delayMs, isNull);
      await subtitles.setDelayMs(500);
      expect(mpv.properties, isNot(contains('secondary-sub-delay')));
      mpv.properties['secondary-sub-delay'] = '0.75';
      mpv.rejectDelay = true;
      await subtitles.select(second);
      await expectLater(subtitles.setDelayMs(-250), throwsStateError);
      expect(subtitles.delayMs, 750);
      expect(subtitles.selected, second);
      expect(mpv.properties, isNot(contains('sub-delay')));
    },
  );

  test(
    'external ASS is added without selecting it as primary and reused',
    () async {
      await subtitles.select(file);
      expect(mpv.commands.single, [
        'sub-add',
        file.id,
        'auto',
        'translation.ass',
        'auto',
      ]);
      expect(mpv.properties['secondary-sid'], '7');
      await subtitles.select(null);
      await subtitles.select(file);
      expect(mpv.commands, hasLength(1));
      expect(
        subtitles.choices(
          [SubtitleTrack('7', 'translation.ass', null)],
          primary: primary,
          primaryId: '1',
        ),
        [file],
      );
      await subtitles.resetForMedia();
      await subtitles.restore([primary, second]);
      expect(mpv.commands, hasLength(2));
      expect(mpv.properties['secondary-sid'], '8');
    },
  );

  test(
    'loads inline source subtitles and hides their contents from the menu',
    () async {
      const data = 'WEBVTT\n\n00:00:00.000 --> 00:00:03.000\nA cue';
      final track = SubtitleTrack.data(data);
      expect(secondaryTrackLabel(track), isNot(contains('A cue')));
      await subtitles.select(track);
      expect(await File(mpv.commands.single[1]).readAsString(), data);
      expect(mpv.properties['secondary-sid'], '7');
    },
  );

  test('an unreadable import leaves the existing selection intact', () async {
    await subtitles.select(second);
    mpv.failImport = true;
    await expectLater(subtitles.select(file), throwsFormatException);
    expect(subtitles.selected, second);
    expect(subtitles.loading, isFalse);
    expect(mpv.properties['secondary-sid'], '2');
  });

  test(
    'remembers hover and a unique language across episodes, until Off',
    () async {
      await subtitles.setOnlyOnHover(true);
      await subtitles.select(second);
      final next = SecondarySubtitles(_Mpv(), profile);
      addTearDown(next.dispose);
      expect(next.onlyOnHover, isTrue);
      final english = SubtitleTrack('6', 'Dialogue', 'eng');
      await next.restore([primary, english], primary: primary);
      expect(next.selected, english);
      await next.select(null);
      await next.restore([primary, english], primary: primary);
      expect(next.selected, isNull);
    },
  );

  test(
    'does not guess between tracks, reuse files or override disabled memory',
    () async {
      await subtitles.select(second);
      final next = SecondarySubtitles(_Mpv(), profile);
      addTearDown(next.dispose);
      await next.restore([
        primary,
        second,
        SubtitleTrack('3', 'Signs', 'eng'),
      ], primary: primary);
      expect(next.selected, isNull);
      await profile.set('remember', false);
      await next.restore([primary, second], primary: primary);
      expect(next.selected, isNull);
      await profile.set('remember', true);
      await subtitles.select(file);
      expect(profile.values.values, isNot(contains(file.id)));
      await next.restore([primary, second, file], primary: primary);
      expect(next.selected, isNull);
    },
  );

  test('a completed import cannot change the next media selection', () async {
    mpv.pending = Completer<void>();
    final loading = subtitles.select(file);
    await Future<void>.delayed(Duration.zero);
    await subtitles.resetForMedia();
    mpv.pending!.complete();
    await expectLater(loading, throwsStateError);
    expect(mpv.properties['secondary-sid'], 'no');
    expect(subtitles.selected, isNull);
  });

  testWidgets('changes secondary delay and copies primary delay once', (
    tester,
  ) async {
    mpv.properties.addAll({'sub-delay': '0.75', 'secondary-sub-delay': '-0.1'});
    await subtitles.select(second);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SecondarySubtitlePicker(
            subtitles: subtitles,
            tracks: [primary, second],
            primary: primary,
            primaryId: '1',
            pickFile: () async => null,
          ),
        ),
      ),
    );
    expect(find.text('-100'), findsOneWidget);
    await subtitles.resetForMedia();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    mpv.properties['secondary-sub-delay'] = '-0.2';
    await subtitles.restore([primary, second], primary: primary);
    await tester.pumpAndSettle();
    expect(find.text('-200'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '-');
    await mpv.onText!('A new subtitle');
    await tester.pump();
    expect(find.text('-'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase secondary delay by 50 ms'));
    await tester.pumpAndSettle();
    expect(find.text('-150'), findsOneWidget);
    await tester.tap(find.byTooltip('Match primary delay'));
    await tester.pumpAndSettle();
    expect(find.text('750'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '-0225');
    await tester.pumpAndSettle();
    expect(mpv.properties['secondary-sub-delay'], '-0.225');
    expect(find.text('-0225'), findsOneWidget);
    await tester.tap(find.byTooltip('Reset secondary delay'));
    await tester.pumpAndSettle();
    expect(subtitles.delayMs, 0);
    expect(mpv.properties['sub-delay'], '0.75');
  });

  testWidgets('choose, import, toggle hover and turn off from the picker', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SecondarySubtitlePicker(
            subtitles: subtitles,
            tracks: [primary, second],
            primary: primary,
            primaryId: '1',
            pickFile: () async => file,
          ),
        ),
      ),
    );
    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.text('Secondary subtitles'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dialogue'), findsNothing);
    await tester.tap(find.textContaining('Translation'));
    await tester.pumpAndSettle();
    expect(subtitles.selected, second);
    expect(find.text('Secondary delay'), findsNothing);
    await tester.tap(find.text('Only on hover'));
    await tester.pumpAndSettle();
    expect(subtitles.onlyOnHover, isTrue);
    await tester.tap(find.byTooltip('Import secondary subtitles'));
    await tester.pumpAndSettle();
    expect(subtitles.selected, file);
    await tester.tap(find.text('Secondary subtitles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(subtitles.selected, isNull);
    expect(mpv.properties, isNot(contains('sid')));
  });

  testWidgets('only hovering the top cue reveals it, including while paused', (
    tester,
  ) async {
    var speedChanged = false;
    Future<void> show(String text, bool hover) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () => speedChanged = true,
              ),
              SecondarySubtitleOverlay(
                text: text,
                style: const TextStyle(fontSize: 36, color: Colors.white),
                onlyOnHover: hover,
              ),
            ],
          ),
        ),
      ),
    );
    double opacity() => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byType(SecondarySubtitleOverlay),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    await show('Translation', true);
    expect(opacity(), 0);
    final target = tester.getCenter(
      find.text('Translation', findRichText: true).first,
    );
    expect(target.dy, lessThan(150));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 520));
    await tester.pump();
    expect(opacity(), 0);
    await mouse.moveTo(target);
    await tester.pump();
    expect(opacity(), 1);
    await show('Next line', true);
    expect(opacity(), 1);
    await mouse.moveTo(const Offset(400, 520));
    await tester.pump();
    expect(opacity(), 0);
    await mouse.removePointer();
    final finger = await tester.startGesture(target);
    await tester.pump(const Duration(seconds: 1));
    expect(opacity(), 1);
    expect(speedChanged, isFalse);
    await finger.up();
    await tester.pump();
    expect(opacity(), 0);
    await show('Always visible', false);
    expect(opacity(), 1);
    await tester.longPressAt(target);
    expect(speedChanged, isTrue);
  });
}
