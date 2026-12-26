import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/modules/widgets/extension_error_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('recognizes bridge incompatibility even on a port containing 429', () {
    const detail =
        'APKBridge rejected the extension request '
        '(HTTP 500 at http://127.0.0.1:44291/dalvik). '
        'Call to wrong <init> method Exception Details: '
        r'java/lang/Object is not assignable to SManga$ExternalLink';
    expect(recoveryHint(detail), contains('Update the extension'));
    for (final port in [44291, 44019, 54039, 429]) {
      expect(recoveryHint('HTTP 500 at http://127.0.0.1:$port/dalvik'), isNull);
    }
  });

  test('preserves hints for actual HTTP errors, including upstream errors', () {
    for (final detail in [
      'HTTP 429',
      'HTTP 500 at http://127.0.0.1:44019/dalvik. HTTP error 429',
      'Status code: 429',
      'Too many requests',
    ]) {
      expect(recoveryHint(detail), contains('rate limiting'));
    }
    for (final detail in ['HTTP 401', '403 Forbidden', 'statusCode=403']) {
      expect(recoveryHint(detail), contains('WebView'));
    }
  });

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
