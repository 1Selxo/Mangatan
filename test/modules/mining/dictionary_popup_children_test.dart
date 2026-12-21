import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/mining/widgets/hoshi_dictionary_popup.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';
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

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required Function callback,
  }) => handlers[handlerName] = callback;

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async => scripts.add(source);

  int get token => int.parse(
    RegExp(r'__mangayomiHoshiRenderToken = (\d+);')
        .firstMatch(scripts.last)!
        .group(1)!,
  );
}

void main() {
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

  testWidgets(
    'a Windows scan releases the bridge before lookup and cannot highlight a reused view',
    (tester) async {
      InAppWebViewPlatform.instance = _WebViewPlatform();
      await Hive.openBox<dynamic>('mining_preferences', bytes: Uint8List(0));
      await Hive.openBox<dynamic>('hachidori_preferences', bytes: Uint8List(0));
      addTearDown(Hive.close);
      // The fake controller records scripts without running the bundled JS.
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        (_) async => ByteData(0),
      );
      // No installed dictionaries or native style loader are needed.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => null,
      );
      final preferences =
          await MiningPreferences.getDictionaryPopupPreferences();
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
              linuxFallback: (_) => const SizedBox(),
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
      final params = tester.widget<InAppWebView>(webView).platform.params;
      final native = _Controller();
      params.onWebViewCreated!(native);
      params.onLoadStop!(native, null);
      await tester.pump();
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
