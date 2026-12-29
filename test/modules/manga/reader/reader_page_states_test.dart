import 'dart:async';
import 'dart:typed_data';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/models/page.dart' show PageUrl;
import 'package:mangayomi/models/settings.dart' show BackgroundColor;
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/src/min_subsampling_image_view.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_archive_image.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_page_states.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/services/archive_reader/models/models.dart';
import 'package:mangayomi/services/archive_reader/providers/archive_reader_providers.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:shiori/shiori.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: buildShioriTheme(
        brightness: Brightness.dark,
        colors: FlexColor.schemesList[2].dark,
        tintSurfaces: false,
        blendLevel: 10,
        density: ShioriDensity.phone,
      ),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // A white reader background, where the old white text vanished.
      home: ColoredBox(color: Colors.white, child: child),
    ),
  );

  testWidgets('an evicted archive page can wait for its bytes and retry', (
    tester,
  ) async {
    const path = '/book/chapter.cbz';
    final page = UChapDataPreload(
      null,
      null,
      PageUrl(''),
      true,
      null,
      0,
      null,
      0,
      localArtifactPath: path,
    );
    // A local placeholder has no network cache key or download to wait for.
    expect(page.needsArchiveImage, isTrue);
    expect(await page.getImageBytes, isNull);
    final first = Completer<LocalArchive>();
    final bytes = Uint8List.fromList([1, 2, 3]);
    var attempts = 0;
    await pump(
      tester,
      ProviderScope(
        overrides: [
          getArchiveDataFromFileProvider(path).overrideWith((ref) async {
            if (++attempts == 1) return first.future;
            return LocalArchive()..images = [LocalImage()..image = bytes];
          }),
        ],
        child: Consumer(
          builder: (context, ref, _) =>
              restoreReaderArchiveImage(ref, page) ?? const Text('Page ready'),
        ),
      ),
    );
    expect(find.byType(ReaderPageLoading), findsOneWidget);
    first.complete(LocalArchive());
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPageError), findsOneWidget);
    tester.widget<ReaderPageError>(find.byType(ReaderPageError)).onRetry();
    await tester.pumpAndSettle();
    expect(find.text('Page ready'), findsOneWidget);
    expect(page.archiveImage, same(bytes));
    expect(page.needsArchiveImage, isFalse);
    expect(await page.getImageBytes, same(bytes));
    expect(attempts, 2);
  });

  testWidgets(
    'a slice with invalid dimensions offers retry instead of spinning',
    (tester) async {
      final failures = <bool>[];
      final page = UChapDataPreload(
        null,
        null,
        null,
        true,
        null,
        0,
        null,
        0,
        srcRect: Rect.zero,
        localImagePath: '/images/slice.png',
      );
      await pump(
        tester,
        ProviderScope(
          overrides: [
            backgroundColorStateProvider.overrideWithValue(
              BackgroundColor.black,
            ),
          ],
          child: MinSubsamplingImage(
            data: page,
            fit: BoxFit.contain,
            cropBorders: false,
            isHorizontal: false,
            failedToLoadImage: failures.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(failures, [true]);
      expect(find.byType(ReaderPageError), findsOneWidget);
      expect(find.byType(ReaderPageLoading), findsNothing);
      tester.widget<ReaderPageError>(find.byType(ReaderPageError)).onRetry();
      await tester.pumpAndSettle();
      expect(failures, [true, false, true]);
    },
  );

  testWidgets('loading says how far it has come once it knows', (tester) async {
    await pump(
      tester,
      const ReaderPageLoading(progress: 0.42, delay: Duration.zero),
    );
    await tester.pumpAndSettle();
    expect(find.text('42 %'), findsOneWidget);

    await pump(
      tester,
      const ReaderPageLoading(progress: 0, delay: Duration.zero),
    );
    await tester.pump();
    expect(find.byType(ShioriOverlayLabel), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a page that loads quickly never shows the ring', (tester) async {
    await pump(tester, const ReaderPageLoading(progress: 0));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pump(
      ReaderPageLoading.defaultDelay - const Duration(milliseconds: 1),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Loaded: the caller puts the page in its place.
    await pump(tester, const SizedBox.shrink());
    await tester.pump(ReaderPageLoading.defaultDelay);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a page that takes longer shows the ring, progress kept', (
    tester,
  ) async {
    await pump(tester, const ReaderPageLoading(progress: 0));
    await tester.pump(ReaderPageLoading.defaultDelay);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Bytes arriving rebuild the same ring rather than starting over.
    await pump(tester, const ReaderPageLoading(progress: 0.5));
    await tester.pumpAndSettle();
    expect(find.text('50 %'), findsOneWidget);
  });

  testWidgets('a failed page says so on its own card, and retries', (
    tester,
  ) async {
    var retried = false;
    await pump(tester, ReaderPageError(onRetry: () => retried = true));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ReaderPageError)),
    )!;
    expect(find.text(l10n.image_loading_error), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(l10n.image_loading_error),
        matching: find.byType(Material),
      ),
      findsWidgets,
    );
    await tester.tap(find.text(l10n.retry));
    expect(retried, isTrue);
  });
}
