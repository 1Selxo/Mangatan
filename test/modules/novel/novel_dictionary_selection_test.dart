import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:mangayomi/modules/mining/reader_lookup_trigger.dart';
import 'package:mangayomi/modules/novel/widgets/novel_ruby.dart';
import 'package:mangayomi/modules/novel/widgets/novel_word_hit.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/modules/novel/widgets/novel_dictionary_selection.dart';
import 'package:mangayomi/services/get_html_content.dart';

Offset glyph(WidgetTester tester, String text, int index) {
  final paragraph = tester
      .renderObjectList<RenderParagraph>(find.byType(RichText))
      .firstWhere((p) => p.text.toPlainText().contains(text));
  final start = paragraph.text.toPlainText().indexOf(text) + index;
  final box = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + 1),
      )
      .first;
  return paragraph.localToGlobal(box.toRect().center);
}

void main() {
  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets('single ${kind.name} tap looks up the tapped ruby in context', (
      tester,
    ) async {
      final hits = <NovelWordHit>[];
      final taps = <Offset>[];
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              onTapUp: (_) => fail('Reader tap swallowed a lookup'),
              child: NovelDictionarySelection(
                key: key,
                chapter: Chapter(mangaId: 1, name: '章'),
                showLookup: (hit, onMatch, onHover) async {
                  hits.add(hit);
                  onMatch(2);
                  return null;
                },
                onReaderTap: taps.add,
                child: Html(
                  data: '<p>犬だ。<ruby>食<rt>た</rt></ruby><b>べ</b>た。</p>',
                  extensions: [novelRubyExtension(GlobalKey())],
                ),
              ),
            ),
          ),
        ),
      );
      final target = glyph(tester, '食', 0);
      await tester.tapAt(target, kind: kind);
      await tester.pumpAndSettle();
      expect(hits.single.query, '食べた');
      expect(hits.single.sentence, '食べた。');
      expect(hits.single.anchor.contains(target), isTrue);
      final boxes = hits.single.highlightBoxes(
        key.currentContext!.findRenderObject()! as RenderBox,
        2,
      );
      expect(boxes, isNotEmpty);
      expect(taps, isEmpty);
      await tester.tapAt(glyph(tester, '犬だ。', 2), kind: kind);
      await tester.pumpAndSettle();
      expect(taps, hasLength(1));
      expect(hits, hasLength(1));
    });
  }

  testWidgets('desktop lookup preferences do not disable touch taps', (
    tester,
  ) async {
    final previous = ReaderLookupTriggerState.trigger.value;
    addTearDown(() => ReaderLookupTriggerState.trigger.value = previous);
    ReaderLookupTriggerState.trigger.value =
        DictionaryLookupTrigger.middleClick;
    final hits = <NovelWordHit>[];
    final taps = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelDictionarySelection(
            chapter: Chapter(mangaId: 1, name: '章'),
            showLookup: (hit, onMatch, onHover) async {
              hits.add(hit);
              return null;
            },
            onReaderTap: taps.add,
            child: const Text('辞書だ。私の辞書です。'),
          ),
        ),
      ),
    );
    final target = glyph(tester, '辞書です', 0);
    await tester.tapAt(target, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(taps, hasLength(1));
    expect(hits, isEmpty);
    await tester.tapAt(
      target,
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pumpAndSettle();
    expect(hits.single.sentence, '私の辞書です。');
    await tester.tapAt(target);
    await tester.pumpAndSettle();
    expect(hits, hasLength(2));
  });

  test('Linux mouse selections trigger lookup without a context-menu step', () {
    expect(
      novelSelectionShouldAutoLookup(
        platform: TargetPlatform.linux,
        pointerKind: PointerDeviceKind.mouse,
        selectedText: '辞書',
      ),
      isTrue,
    );
    expect(
      novelSelectionShouldAutoLookup(
        platform: TargetPlatform.linux,
        pointerKind: PointerDeviceKind.touch,
        selectedText: '辞書',
      ),
      isFalse,
    );
    expect(
      novelSelectionShouldAutoLookup(
        platform: TargetPlatform.windows,
        pointerKind: PointerDeviceKind.mouse,
        selectedText: '辞書',
      ),
      isFalse,
    );
  });

  testWidgets('novel content is exposed through Flutter text selection', (
    tester,
  ) async {
    final chapter = Chapter(mangaId: 1, name: '第一章');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GestureDetector(
            onTapUp: (_) {},
            child: NovelDictionarySelection(
              chapter: chapter,
              child: const Text('すべての本文を辞書で検索できます。'),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('すべての本文を辞書で検索できます。'), findsOneWidget);

    await tester.longPress(find.text('すべての本文を辞書で検索できます。'));
    await tester.pumpAndSettle();

    expect(find.text('Dictionary'), findsOneWidget);
  });

  testWidgets('cleaned Japanese EPUB HTML renders as selectable text', (
    tester,
  ) async {
    final chapter = Chapter(mangaId: 1, name: '第一章');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelDictionarySelection(
            chapter: chapter,
            child: Html(
              data: buildReaderHtml(
                '<html><body><p>探偵はもう、死んでいる。</p></body></html>',
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.textContaining('探偵はもう、死んでいる。', findRichText: true),
      findsOneWidget,
    );
  });
}
