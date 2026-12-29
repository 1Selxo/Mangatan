import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/mining/widgets/hoshi_dictionary_popup.dart';
import 'package:mangayomi/services/hoshidicts/hoshidicts_backend.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';
import 'package:mangayomi/src/rust/api/hoshidicts/native.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:material_ui/material_ui.dart';

class _WebViewPlatform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _WebView(params);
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
  final handlers = <String, Function>{};
  final scripts = <String>[];
  Object? renderResult = true;

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required Function callback,
  }) => handlers[handlerName] = callback;

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    if (renderResult is PlatformException) throw renderResult!;
    return renderResult;
  }

  int get token => int.parse(
    RegExp(r'__mangayomiHoshiRenderToken = (\d+);')
        .firstMatch(scripts.last)!
        .group(1)!,
  );
}

const _query = '小学校の靴箱で上靴に履き替えていると';
const _school = HoshiLookupResult(
  matched: '小学校',
  deinflected: '小学校',
  trace: [],
  preprocessorSteps: 0,
  term: HoshiTermResult(
    expression: '小学校',
    reading: 'しょうがっこう',
    rules: 'n',
    score: 1,
    glossaries: [
      HoshiGlossaryEntry(
        dictName: '日本語',
        glossary: 'primary school',
        definitionTags: '',
        termTags: '',
      ),
    ],
    frequencies: [],
    pitches: [],
  ),
);

HoshiLookupResult _hit(String term) => HoshiLookupResult(
  matched: term,
  deinflected: term,
  trace: const [],
  preprocessorSteps: 0,
  term: HoshiTermResult(
    expression: term,
    reading: '',
    rules: 'n',
    score: 1,
    glossaries: const [],
    frequencies: const [],
    pitches: const [],
  ),
);

class _Session extends Fake implements HoshiLookupSession {
  @override
  void dispose() {}
}

class _RetryApi extends Fake implements RustLibApi {
  final lookups = <String>[];
  List<HoshiLookupResult> results = const [_school];

  @override
  Future<HoshiLookupSession>
  crateApiHoshidictsNativeCreateLookupSession() async => _Session();

  @override
  Future<void> crateApiHoshidictsNativeRebuildQuery({
    required HoshiLookupSession session,
    required List<String> termPaths,
    required List<String> freqPaths,
    required List<String> pitchPaths,
  }) async {}

  @override
  Future<List<HoshiDictionaryStyle>> crateApiHoshidictsNativeGetStyles({
    required HoshiLookupSession session,
  }) async => const [];

  @override
  Future<List<HoshiLookupResult>> crateApiHoshidictsNativeLookup({
    required HoshiLookupSession session,
    required String text,
    required int maxResults,
    required BigInt scanLength,
  }) async {
    lookups.add(text);
    return results;
  }
}

Future<DictionaryPopupPreferences> _prepare(WidgetTester tester) async {
  InAppWebViewPlatform.instance = _WebViewPlatform();
  await Hive.openBox<dynamic>('mining_preferences', bytes: Uint8List(0));
  await Hive.openBox<dynamic>('hachidori_preferences', bytes: Uint8List(0));
  addTearDown(Hive.close);
  // The asset bundle caches loadString futures. The previous test's fake
  // clock no longer runs, so none of its futures can deliver a new listener.
  rootBundle.clear();
  addTearDown(rootBundle.clear);
  // The fake controller records scripts without running the bundled JS.
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
    'flutter/assets',
    (_) async => ByteData(0),
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => null,
  );
  return MiningPreferences.getDictionaryPopupPreferences();
}

Future<void> _attach(WidgetTester tester, _Controller native) async {
  final webView = tester.widget<InAppWebView>(find.byType(InAppWebView));
  final params = webView.platform.params;
  params.onWebViewCreated!(native);
  params.onLoadStop!(native, null);
  await tester.pump();
}

Future<_RetryApi> _prepareBackend() async {
  final api = _RetryApi();
  RustLib.initMock(api: api);
  final backend = HoshidictsLookupBackend.instance;
  addTearDown(() async {
    await backend.clearSession();
    RustLib.dispose();
  });
  await backend.rebuildQuery(termPaths: ['日本語']);
  return api;
}

void main() {
  test(
    'nested matches count Han characters and distinguish errors from misses',
    () async {
      final hit = _hit('𠮷野');
      expect(await dictionaryPopupChildMatchLength(Future.value([hit])), 2);
      expect(
        await dictionaryPopupChildMatchLength(Future.value(const [])),
        isNull,
      );
      final failed = Future<List<HoshiLookupResult>>.error(
        StateError('unavailable'),
      );
      expect(await dictionaryPopupChildMatchLength(failed), 0);
      await expectLater(failed, throwsStateError);
    },
  );

  test('deep Windows scans reuse views and retain the whole back stack', () {
    final children = DictionaryPopupChildren<int>(reuseViews: true);
    final keys = <Key>{};
    for (var i = 0; i < 50; i++) {
      children.replaceAfter(i - 1, i);
      keys.addAll(children.views.map((view) => view.key));
      expect(
        children.views.map((view) => view.key).toSet(),
        hasLength(children.visible.length),
      );
      expect(children.views.last.child, i);
    }
    expect(keys, hasLength(3));
    expect(children.visible, [47, 48, 49]);
    expect(children.contains(0, 0), isFalse);
    for (var i = 49; i >= 0; i--) {
      expect(children.visible.last, i);
      children.closeAfter(i - 1);
      expect(children.views.map((view) => view.key), unorderedEquals(keys));
    }
    expect(children.visible, isEmpty);
    expect(children.views.every((view) => view.child == null), isTrue);
  });

  test(
    'replacement, dismissal and clearing a pending scan reject stale work',
    () {
      final children = DictionaryPopupChildren<Object>(reuseViews: true);
      final old = Object();
      children.replaceAfter(-1, old);
      final key = children.views.single.key;
      final pending = children.beginLookup();
      expect(children.closeAfter(0), isFalse);
      expect(children.isCurrent(pending), isFalse);
      final slow = children.beginLookup();
      final fast = children.beginLookup();
      expect(children.isCurrent(slow), isFalse);
      expect(children.isCurrent(fast), isTrue);
      children.replaceAfter(-1, Object());
      expect(children.contains(0, old), isFalse);
      expect(children.views.single.key, key);
      final closing = children.beginLookup();
      children.closeAfter(-1);
      expect(children.isCurrent(closing), isFalse);
      expect(children.views.single.child, isNull);
      children.replaceAfter(-1, old);
      expect(children.views.single.key, key);
    },
  );

  test('other platforms keep their full stack and release dismissed views', () {
    final children = DictionaryPopupChildren<int>(reuseViews: false);
    for (var i = 0; i < 5; i++) {
      children.replaceAfter(i - 1, i);
    }
    expect(children.visible, [0, 1, 2, 3, 4]);
    expect(children.views, hasLength(5));
    children.closeAfter(-1);
    expect(children.views, isEmpty);
  });

  for (final (kind, response) in [
    ('null', null),
    ('an exception', PlatformException(code: 'script-error')),
  ]) {
    testWidgets(
      'retry bypasses a failed prefetch and keeps the hit if WebView2 returns $kind',
      (tester) async {
        final preferences = await _prepare(tester);
        final api = await _prepareBackend();
        final prefetch = Completer<List<HoshiLookupResult>>();
        final errors = <Object>[];
        final matches = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HoshiDictionaryPopup(
                text: _query,
                initialResults: prefetch.future,
                preferences: preferences,
                onMatchChanged: matches.add,
                onLookupError: errors.add,
                onDismiss: () {},
                nativeFallback: (_, results) => DictionaryLookupResultsView(
                  text: _query,
                  miningContext: const MiningContext(),
                  initialResults: results,
                  preferences: preferences,
                  onMatchChanged: matches.add,
                  showAnkiButton: false,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final native = _Controller();
        await _attach(tester, native);
        final error = StateError('prefetch unavailable');
        prefetch.completeError(error);
        await tester.pumpAndSettle();
        expect(errors, [error]);
        expect(matches, isEmpty);
        expect(api.lookups, isEmpty);
        native.renderResult = response;
        await tester.tap(find.textContaining('Retry lookup'));
        await tester.pumpAndSettle();
        expect(api.lookups, [_query]);
        expect(errors, [error]);
        expect(find.byType(InAppWebView), findsNothing);
        expect(find.textContaining('Retry lookup'), findsNothing);
        expect(find.textContaining('小学校', findRichText: true), findsWidgets);
        expect(
          find.textContaining('primary school', findRichText: true),
          findsWidgets,
        );
        expect(matches, [3]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'missing kanji and history navigation preserve the visible term for mining',
    (tester) async {
      final preferences = await _prepare(tester);
      final api = await _prepareBackend();
      await tester.pumpWidget(
        MaterialApp(
          home: HoshiDictionaryPopup(
            text: _query,
            initialResults: Future.value(const [_school]),
            preferences: preferences,
            onMatchChanged: (_) {},
            onDismiss: () {},
            nativeFallback: (_, _) => const SizedBox(),
          ),
        ),
      );
      await tester.pump();
      final native = _Controller();
      await _attach(tester, native);
      dynamic invoke(String name, Object body) =>
          native.handlers[name]!(<dynamic>[body, native.token]);
      String currentWord() =>
          invoke('getEntries', {'start': 0, 'count': 1}).single['expression']
              as String;
      expect(currentWord(), '小学校');
      expect(await invoke('kanjiLookup', '小'), 0);
      expect(currentWord(), '小学校');
      api.results = const [];
      expect(await invoke('lookupRedirect', '空'), 0);
      expect(currentWord(), '小学校');
      api.results = [_hit('靴箱')];
      expect(await invoke('lookupRedirect', '靴箱'), 1);
      expect(currentWord(), '靴箱');
      invoke('navigationChanged', {'historyIndex': 0});
      expect(currentWord(), '小学校');
      invoke('navigationChanged', {'historyIndex': 1});
      expect(currentWord(), '靴箱');
      expect(api.lookups, ['空', '靴箱']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final stage in ['creation', 'navigation', 'script execution']) {
    testWidgets(
      'WebView2 stalled during $stage keeps the lookup and ignores late replies',
      (tester) async {
        final preferences = await _prepare(tester);
        final result = Future.value(const [_school]);
        final errors = <Object>[];
        final native = _Controller();
        final script = Completer<bool>();
        native.renderResult = script.future;
        await tester.pumpWidget(
          MaterialApp(
            home: HoshiDictionaryPopup(
              text: _query,
              initialResults: result,
              profile: const DictionaryProfile(id: 'ja', name: 'Japanese'),
              preferences: preferences,
              onMatchChanged: (_) {},
              onLookupError: errors.add,
              onDismiss: () {},
              nativeFallback: (_, current) {
                expect(current, same(result));
                return const Text('native view');
              },
            ),
          ),
        );
        await tester.pump();
        final params = tester
            .widget<InAppWebView>(find.byType(InAppWebView))
            .platform
            .params;
        if (stage != 'creation') params.onWebViewCreated!(native);
        if (stage == 'script execution') params.onLoadStop!(native, null);
        await tester.pump();
        expect(find.text('native view'), findsNothing);
        await tester.pump(const Duration(seconds: 6));
        await tester.pump();
        expect(find.text('native view'), findsOneWidget);
        expect(find.byType(InAppWebView), findsNothing);
        expect(find.byType(InAppWebView, skipOffstage: false), findsOneWidget);
        final renders = native.scripts.length;
        if (stage == 'creation') params.onWebViewCreated!(native);
        params.onLoadStop!(native, null);
        script.complete(true);
        await tester.pump();
        expect(errors, isEmpty);
        expect(find.text('native view'), findsOneWidget);
        expect(native.scripts, hasLength(renders));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'refreshing the same word ignores stale errors and uses the new results',
    (tester) async {
      final preferences = await _prepare(tester);
      final errors = <Object>[];
      final matches = <int>[];
      Future<void> show(Future<List<HoshiLookupResult>> results) async {
        await tester.pumpWidget(
          MaterialApp(
            home: HoshiDictionaryPopup(
              text: _query,
              initialResults: results,
              profile: const DictionaryProfile(id: 'ja', name: 'Japanese'),
              preferences: preferences,
              onMatchChanged: matches.add,
              onLookupError: errors.add,
              onDismiss: () {},
              nativeFallback: (_, _) => const Text('native view'),
            ),
          ),
        );
        await tester.pump();
      }

      final native = _Controller();
      await show(Future.value(const [_school]));
      await _attach(tester, native);
      expect(matches, [3]);
      final oldToken = native.token;
      final stale = Completer<List<HoshiLookupResult>>();
      await show(stale.future);
      await show(Future.value([_school, _school]));
      stale.completeError(StateError('superseded'));
      native.handlers['renderFailed']!(<dynamic>[oldToken, oldToken]);
      await tester.pump();
      expect(errors, isEmpty);
      expect(matches, [3, 3]);
      expect(native.token, isNot(oldToken));
      expect('primary school'.allMatches(native.scripts.last), hasLength(2));
      expect(find.text('native view'), findsNothing);

      native.handlers['renderFailed']!(<dynamic>[native.token, native.token]);
      await tester.pump();
      expect(find.text('native view'), findsOneWidget);
      expect(errors, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'a Windows scan releases the bridge before lookup and cannot highlight a reused view',
    (tester) async {
      final preferences = await _prepare(tester);
      final result = Future.value(const <HoshiLookupResult>[]);
      final lookup = Completer<int>();
      var scans = 0;
      var dismissals = 0;

      Future<void> show(String text) async {
        await tester.pumpWidget(
          MaterialApp(
            home: HoshiDictionaryPopup(
              text: text,
              controller: HoshiDictionaryPopupController(),
              profile: const DictionaryProfile(id: 'ja', name: 'Japanese'),
              initialResults: result,
              preferences: preferences,
              onMatchChanged: (_) {},
              onDismiss: () => dismissals++,
              nativeFallback: (_, _) => const SizedBox(),
              onTextSelected: (selection) {
                scans++;
                return lookup.future;
              },
            ),
          ),
        );
        await tester.pump();
      }

      await show('');
      final webView = find.byType(InAppWebView);
      expect(webView, findsOneWidget);
      final element = tester.element(webView);
      final native = _Controller();
      await _attach(tester, native);
      await show('軍団');

      final select = native.handlers['textSelected']!;
      final token = native.token;
      final args = <dynamic>[
        {'text': '秩序'},
        token,
      ];
      expect(select(args), isNull);
      expect(scans, 1);
      expect(lookup.isCompleted, isFalse);

      await show('軍団');
      expect(tester.element(webView), same(element));
      expect(native.token, isNot(token));
      expect(native.scripts.last, contains('hoshiSelection?.clearSelection'));
      native.handlers['dismissPopup']!(<dynamic>[null, token]);
      expect(dismissals, 0);
      select(args);
      expect(scans, 1);
      lookup.complete(2);
      await tester.pump();
      expect(native.scripts.join(), isNot(contains('highlightSelection')));

      final current = <dynamic>[
        {'text': '全軍'},
        native.token,
      ];
      select(current);
      await tester.pump();
      expect(scans, 2);
      expect(native.scripts.last, contains('highlightSelection?.(2)'));
      await tester.pumpWidget(const SizedBox());
      select(current);
      expect(scans, 2);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
