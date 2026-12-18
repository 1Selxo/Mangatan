import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/manga/home/manga_home_screen.dart';
import 'package:mangayomi/modules/widgets/cover_grid_skeleton.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:material_ui/material_ui.dart';

import '../test_utils/isar_library.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    directory = Directory.systemTemp.createTempSync('extension_browse');
    isar = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'extension_browse',
    );
    isar.writeTxnSync(() => isar.settings.putSync(Settings()));
  });
  tearDownAll(() async {
    await isar.close(deleteFromDisk: true);
    directory.deleteSync(recursive: true);
  });

  for (final (type, stall) in [
    (ItemType.manga, false),
    (ItemType.anime, false),
    (ItemType.novel, false),
    (ItemType.novel, true),
  ]) {
    final description = stall
        ? 'a stalled catalogue times out and can be retried before its late reply'
        : 'shows Popular and Latest for ${type.name}';
    testWidgets(description, (tester) async {
      final source = Source(
        id: 456 + type.index,
        name: 'Catalogue',
        lang: 'en',
        baseUrl: 'https://example.test',
        itemType: type,
        sourceCode: '''
class DefaultExtension extends MProvider {
  get supportsLatest() { return true; }
  getFilterList() { return []; }
  async getPopular(page) {
    return {list:[{name:'First result',link:'/a'}],hasNextPage:false};
  }
  async getLatestUpdates(page) {
    return {list:[{name:'Latest result',link:'/b'}],hasNextPage:false};
  }
}
''',
      )..sourceCodeLanguage = SourceCodeLanguage.javascript;
      final working = source.sourceCode!;
      if (stall) {
        source.sourceCode = working.replaceFirst(
          "return {list:[{name:'First result'",
          "await new Promise(resolve => setTimeout(resolve, 42000)); "
              "return {list:[{name:'Stale result'",
        );
      }
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [headersProvider.overrideWith((ref, args) => const {})],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MangaHomeScreen(source: source),
          ),
        ),
      );
      // Allow the native library watches to send their initial results
      // before unmounting, so Isar.close can release their subscriptions.
      addTearDown(() async {
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      });
      Future<void> expectResult(String name) async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.byType(CoverGridSkeleton), findsNothing);
        expect(find.byType(MangaHomeImageCard), findsOneWidget);
        expect(
          tester
              .widget<MangaHomeImageCard>(find.byType(MangaHomeImageCard))
              .manga
              .name,
          name,
        );
      }

      if (stall) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(CoverGridSkeleton), findsOneWidget);
        await tester.pump(const Duration(seconds: 40));
        await tester.pump();
        expect(find.byType(CoverGridSkeleton), findsNothing);
        expect(find.textContaining('took too long'), findsOneWidget);
        source.sourceCode = working;
        await tester.tap(find.byIcon(Icons.refresh));
        await tester.pump();
      }
      await expectResult('First result');
      if (stall) {
        await tester.pump(const Duration(seconds: 3));
        await expectResult('First result');
      }
      await tester.tap(find.text('Latest'));
      await expectResult('Latest result');
    });
  }
}
