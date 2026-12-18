import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/widgets/extension_error_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a chapter challenge opens the failed host and retries on return',
    (tester) async {
      var retries = 0;
      String? opened;
      const chapter = 'https://api.example.test/book/chapter/1';
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: ExtensionErrorState(
                error: LNReaderHttpException(
                  Uri.parse(chapter),
                  403,
                  challenge: true,
                ),
                sourceUrl: () => 'https://example.test',
                onRetry: () => retries++,
              ),
            ),
          ),
          GoRoute(
            path: '/mangawebview',
            builder: (_, state) {
              opened = (state.extra as Map)['url'];
              return const Scaffold(body: Text('Verification'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP 403'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.public));
      await tester.pumpAndSettle();
      expect(opened, chapter);
      expect(retries, 0);
      router.pop();
      await tester.pumpAndSettle();
      expect(retries, 1);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retries, 2);
    },
  );
}
