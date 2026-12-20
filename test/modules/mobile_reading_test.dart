import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mangayomi/services/volume_keys.dart';
import 'package:mangayomi/modules/reader_common/volume_page_turns.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:isar_community/isar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/sources/widgets/source_list_tile.dart';
import 'package:mangayomi/modules/history/history_screen.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_book_tools.dart';
import 'package:mangayomi/modules/novel/widgets/novel_dictionary_selection.dart';
import 'package:mangayomi/modules/novel/widgets/novel_illustrations.dart';
import 'package:mangayomi/modules/widgets/reading_activity_row.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:shiori/shiori.dart';

void main() {
  const devices = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  late Directory dir;
  late Isar db;
  late Uint8List png;
  setUpAll(() async {
    png = await File('assets/transparent.png').readAsBytes();
    await Isar.initializeIsarCore(download: true);
    dir = await Directory.systemTemp.createTemp('mangatan-mobile-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
    await db.writeTxn(() async {
      for (var i = 1; i <= 3; i++) {
        final manga = Manga(
          author: null,
          artist: null,
          description: null,
          genre: null,
          imageUrl: null,
          link: null,
          sourceId: 1,
          status: Status.values.first,
          id: i,
          name: 'Book $i',
          source: 'local',
          lang: 'ja',
          itemType: ItemType.novel,
          favorite: i == 1,
          customCoverImage: png,
        );
        final chapter = Chapter(
          id: i,
          mangaId: i,
          name: 'Chapter $i',
          isBookmarked: i == 2,
          isRead: i == 3,
          lastPageRead: '0.35',
        );
        await db.mangas.put(manga);
        chapter.manga.value = manga;
        await db.chapters.put(chapter);
        await chapter.manga.save();
        final row = History(
          id: i,
          itemType: ItemType.novel,
          chapterId: i,
          mangaId: i,
          date: (1735600000000 + i).toString(),
        )..chapter.value = chapter;
        await db.historys.put(row);
        await row.chapter.save();
      }
    });
  });
  tearDownAll(() async {
    await db.close(deleteFromDisk: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Widget shell(Widget child, {double scale = 1.0}) => ProviderScope(
    child: MaterialApp(
      theme: buildShioriTheme(
        brightness: Brightness.dark,
        colors: FlexColor.schemesList[2].dark,
        tintSurfaces: false,
        blendLevel: 10,
        density: ShioriDensity.phone,
      ),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'volume turns follow the foreground reader and release on pause',
    (tester) async {
      const channel = MethodChannel('com.kodjodevf.mangayomi.volume_keys');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      final turns = <String>[];
      VolumeKeys.debugSupported = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() async {
        await VolumeKeys.disable();
        VolumeKeys.debugSupported = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      Future<void> press(String key) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall('press', key)),
          (_) {},
        );
        await tester.pump();
      }

      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            volumeKeysPagingStateProvider.overrideWithValue(true),
            volumeKeysInvertedStateProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            navigatorKey: nav,
            home: VolumePageTurns(
              onTurn: (forward) => turns.add('book $forward'),
              child: const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, ['enable']);
      await press('down');
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => VolumePageTurns(
            onTurn: (forward) => turns.add('paragraph $forward'),
            child: const SizedBox(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await press('up');
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      await press('up');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(calls.last, 'disable');
      await press('down');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(calls.last, 'enable');
      await press('down');
      expect(turns, [
        'book false',
        'paragraph true',
        'book true',
        'book false',
      ]);
      await tester.pumpWidget(const SizedBox());
      expect(calls.last, 'disable');
    },
    variant: devices,
  );
  testWidgets(
    'select, invert and filter history without deleting hidden entries',
    (tester) async {
      phone(tester);
      Widget history(HistoryFilter filter) => shell(
        HistoryTab(itemType: ItemType.novel, query: '', filter: filter),
        scale: 1.3,
      );
      await tester.pumpWidget(history(HistoryFilter.all));
      await settle(tester);
      expect(find.byType(ReadingActivityRow), findsNWidgets(3));
      expect(find.textContaining('35.0 %'), findsNWidgets(2));
      await tester.longPress(find.text('Book 1'));
      await tester.pump();
      expect(find.byType(Checkbox), findsNWidgets(3));
      await tester.tap(find.byIcon(Icons.flip_to_back_rounded));
      await tester.pump();
      expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .where((v) => v.value!)
            .length,
        2,
      );
      await tester.tap(find.byIcon(Icons.select_all_rounded));
      await tester.pump();
      expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .every((v) => v.value!),
        isTrue,
      );
      for (final entry in {
        HistoryFilter.bookmarked: 2,
        HistoryFilter.read: 3,
        HistoryFilter.library: 1,
      }.entries) {
        await tester.pumpWidget(history(entry.key));
        await settle(tester);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byType(ReadingActivityRow), findsOneWidget);
        expect(find.text('Book ${entry.value}'), findsOneWidget);
      }
      expect(db.historys.countSync(), 3);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    },
    variant: devices,
  );
  testWidgets('source actions remain available with large text and rotation', (
    tester,
  ) async {
    phone(tester);
    final source = Source(
      id: 1,
      name: 'A very long bilingual source name in Japanese',
      lang: 'ja',
      isNsfw: true,
      itemType: ItemType.novel,
    );
    await tester.pumpWidget(
      shell(
        SourceListTile(source: source, itemType: ItemType.novel),
        scale: 1.4,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Latest'), findsOneWidget);
    expect(find.text('Set dictionary profile'), findsOneWidget);
    await tester.tapAt(const Offset(6, 650));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(780, 320);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Set dictionary profile'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
  }, variant: devices);

  testWidgets(
    'paragraph swipes respect Japanese direction and keep lookup enabled',
    (tester) async {
      phone(tester);
      await tester.pumpWidget(
        shell(
          ParagraphReader(
            text: NovelText('<p>一つ</p><p>二つ</p>'),
            initial: 0,
            chapter: Chapter(id: 1, mangaId: 1, name: "One"),
            backwards: true,
            background: Colors.black,
            style: const TextStyle(fontSize: 22),
          ),
        ),
      );
      expect(find.byType(NovelDictionarySelection), findsOneWidget);
      await tester.flingFrom(const Offset(40, 200), const Offset(200, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('二つ'), findsOneWidget);
      await tester.flingFrom(
        const Offset(260, 200),
        const Offset(-200, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(find.text('一つ'), findsOneWidget);
    },
    variant: devices,
  );
  testWidgets('illustrations are deduplicated and open at the selected page', (
    tester,
  ) async {
    phone(tester);
    final images = NovelIllustrations(
      '<img src="a"><img src="a"><img src="b">',
      (_) => MemoryImage(png),
    );
    await tester.pumpWidget(
      shell(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => images.browse(context),
            child: const Text('Browse'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Browse'));
    await settle(tester);
    expect(find.text('Illustrations (2)'), findsOneWidget);
    await tester.tap(find.text('2'));
    await settle(tester);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: devices);
}
