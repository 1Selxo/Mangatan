import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/library/library_screen.dart';
import 'package:mangayomi/modules/library/providers/add_torrent.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('failed or cancelled torrent imports keep the dialog usable', (
    tester,
  ) async {
    const url = 'https://example.com/example.torrent';
    var attempts = 0;
    var fileAttempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          addTorrentFromUrlOrFromFileProvider(
            null,
            init: true,
            url: url,
          ).overrideWith((_) async {
            attempts++;
            if (attempts == 1) throw const NoTorrentVideos();
            return true;
          }),
          addTorrentFromUrlOrFromFileProvider(null, init: true).overrideWith((
            _,
          ) async {
            fileAttempts++;
            return false;
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => addTorrent(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Open');
    final l10n = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    await tap(l10n.import_files);
    expect(fileAttempts, 1);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'bad input');
    await tester.pump();
    await tap(l10n.add);
    expect(find.text(l10n.invalid_url_format), findsOneWidget);
    expect(attempts, 0);

    await tester.enterText(find.byType(TextField), '  $url ');
    await tester.pump();
    await tap(l10n.add);
    expect(attempts, 1);
    expect(find.text(l10n.video_list_empty), findsOneWidget);
    await tap(l10n.add);
    expect(attempts, 2);
    expect(find.byType(TextField), findsNothing);
  });
}
