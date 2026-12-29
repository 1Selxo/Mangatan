import 'dart:async';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/modules/anime/youtube/youtube_browser_screen.dart';
import 'package:mangayomi/modules/webview/browser_unavailable.dart';
import 'package:mangayomi/modules/webview/webview.dart';
import 'package:mangayomi/providers/general_state_provider.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

class _Platform extends InAppWebViewPlatform {
  late final _Browser browser;

  @override
  PlatformInAppBrowser createPlatformInAppBrowser(
    PlatformInAppBrowserCreationParams params,
  ) => browser = _Browser(params);

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _WebView(params);
}

class _Browser extends PlatformInAppBrowser {
  _Browser(super.params) : super.implementation();

  bool opened = false;
  int closeCount = 0;
  final controller = _WindowController();

  @override
  Future<void> openUrlRequest({
    required URLRequest urlRequest,
    Object? options,
    InAppBrowserClassSettings? settings,
  }) async {
    opened = true;
  }

  @override
  bool isOpened() => opened;

  @override
  PlatformInAppWebViewController get webViewController => controller;

  @override
  Future<void> close() async {
    closeCount++;
    exit();
  }

  void exit() {
    opened = false;
    final handler = eventHandler;
    dispose();
    handler?.onExit();
  }
}

class _WindowController extends Fake implements PlatformInAppWebViewController {
  int queries = 0;

  @override
  Future<bool> canGoBack() async => false;

  @override
  Future<bool> canGoForward() async => false;

  @override
  Future<WebUri?> getUrl() async => WebUri('https://example.org/article');

  @override
  Future<String?> getTitle() async {
    queries++;
    return 'Article';
  }
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

class _Controller extends Fake implements InAppWebViewController {
  @override
  void addJavaScriptHandler({
    required String handlerName,
    required Function callback,
  }) {}
}

Widget _app(Widget home) => ProviderScope(
  overrides: [
    userAgentStateProvider.overrideWithBuild((_, _) => defaultUserAgent),
  ],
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
    home: home,
  ),
);

const _source = MangaWebView(url: 'https://example.org/', title: 'Sample');

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final linux = TargetPlatformVariant.only(TargetPlatform.linux);
  const channel = MethodChannel('desktop_webview_window');
  late _Platform platform;

  setUp(() {
    final previous = InAppWebViewPlatform.instance;
    platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    if (previous != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previous);
    }
  });

  testWidgets('early WebView2 exit keeps the source link accessible', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_source));
    platform.browser.exit();
    await tester.pump();
    expect(find.text("Couldn't open the browser."), findsOneWidget);
    expect(find.text('Open in browser'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(platform.browser.closeCount, 0);
  }, variant: windows);

  testWidgets('late WebView2 creation after leaving closes the window once', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_source));
    await tester.pumpWidget(const SizedBox.shrink());
    platform.browser.eventHandler!.onBrowserCreated();
    await tester.pump();
    expect(platform.browser.closeCount, 1);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('progress queries the browser once per finished navigation', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_source));
    final handler = platform.browser.eventHandler!;
    handler.onBrowserCreated();
    for (var progress = 0; progress < 100; progress++) {
      handler.onProgressChanged(progress);
    }
    await tester.pump();
    expect(platform.browser.controller.queries, 0);
    handler.onProgressChanged(100);
    await tester.pump();
    expect(platform.browser.controller.queries, 1);
    expect(find.text('Article'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(platform.browser.closeCount, 1);
  }, variant: windows);

  testWidgets(
    'YouTube shows an external link until delayed WebView2 creation',
    (tester) async {
      await tester.pumpWidget(_app(const YouTubeBrowserScreen()));
      final view = tester.widget<InAppWebView>(find.byType(InAppWebView));
      await tester.pump(browserStartupTimeout);
      expect(find.text('Open in browser'), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.byType(InAppWebView, skipOffstage: false), findsOneWidget);
      view.platform.params.onWebViewCreated!(_Controller());
      await tester.pump();
      expect(find.byType(BrowserUnavailable), findsNothing);
      expect(find.byType(InAppWebView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: windows,
  );

  for (final screen in [_source, const YouTubeBrowserScreen()]) {
    testWidgets('Linux ${screen.runtimeType} handles failed window creation', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'creation_failed');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(_app(screen));
      await tester.pump();
      expect(find.text('Open in browser'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: linux);
  }

  testWidgets('leaving before Linux creation never launches an orphan window', (
    tester,
  ) async {
    final created = Completer<Map<String, int>>();
    final methods = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'create') return created.future;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(_app(_source));
    await tester.pumpWidget(const SizedBox.shrink());
    created.complete({'id': 40});
    await tester.pump();
    expect(methods, ['create', 'close']);
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onWindowClose', {'id': 40}),
      ),
      (_) {},
    );
    await tester.pump(const Duration(seconds: 3));
    expect(methods, ['create', 'close']);
  }, variant: linux);
}
