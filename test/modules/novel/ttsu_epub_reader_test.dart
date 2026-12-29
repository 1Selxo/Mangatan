import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:mangayomi/modules/widgets/reader_browser.dart';
import 'package:mangayomi/modules/novel/utils/novel_custom_fonts.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/ttsu_epub_reader.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/src/rust/api/epub.dart';

void main() {
  test(
    'a replaced page cannot block or steal pending hover positions',
    () async {
      final controller = HoshiNovelReaderController();
      final oldReply = Completer<void>();
      final newReply = Completer<void>();
      final positions = <String>[];
      ReaderBrowser browser(Completer<void> reply) =>
          ReaderBrowser((source) async {
            positions.add(source);
            await reply.future;
            return true;
          }, (_, _) {});
      final old = browser(oldReply);
      final current = browser(newReply);
      controller.attach(old);
      controller.forwardPointer(const Offset(1, 1));
      controller.forwardPointer(const Offset(2, 2));
      controller.detach(old);
      controller.attach(current);
      controller.forwardPointer(const Offset(3, 3));
      controller.forwardPointer(const Offset(4, 4));
      expect(positions, [contains('(1.0, 1.0)'), contains('(3.0, 3.0)')]);
      oldReply.complete();
      await pumpEventQueue();
      controller.forwardPointer(const Offset(5, 5));
      expect(positions, hasLength(2));
      newReply.complete();
      await pumpEventQueue();
      expect(positions.last, contains('(5.0, 5.0)'));
      controller.forwardPointer(const Offset(6, 6));
      controller.forwardPointer(const Offset(7, 7));
      controller.clearPendingPointer();
      await pumpEventQueue();
      controller.detach(current);
      controller.forwardPointer(const Offset(8, 8));
      expect(positions, hasLength(4));
      expect(positions.last, contains('(6.0, 6.0)'));
    },
  );

  testWidgets('reader timeout covers missing platform callbacks', (
    tester,
  ) async {
    final failures = <int>[];
    EpubDocumentLoad load(int revision) => EpubDocumentLoad(
      File('chapter-$revision.html'),
      revision,
      () => failures.add(revision),
    );
    final replaced = load(1);
    final ready = load(2);
    final stuck = load(3);
    await tester.pump(const Duration(seconds: 19));
    expect(failures, isEmpty);
    replaced.dispose();
    ready.markReady();
    await tester.pump(const Duration(seconds: 2));
    expect(failures, [3]);
    expect(ready.isReady, isTrue);
    expect(stuck.isReady, isFalse);
    ready.dispose();
    stuck.dispose();
  });

  test(
    'reader captures the first visible line before changing layout',
    () async {
      final controller = HoshiNovelReaderController();
      expect(await controller.visiblePassage(), isNull);
      var response = '[42,17]';
      final browser = ReaderBrowser((script) async {
        expect(script, contains('visiblePassage()'));
        return response;
      }, (_, _) {});
      controller.attach(browser);
      expect(await controller.visiblePassage(), (paragraph: 42, offset: 17));
      // An illustration without any visible text falls back to scroll progress.
      response = 'null';
      expect(await controller.visiblePassage(), isNull);
      response = 'undefined';
      expect(await controller.visiblePassage(), isNull);
      response = '[5,-1]';
      expect(await controller.visiblePassage(), isNull);
      controller.detach(browser);
    },
  );

  for (final layout in EpubReadingLayout.values) {
    test('Japanese punctuation in ${layout.label} keeps the text intact', () {
      const source =
          '<p>「𠮷<ruby>先生<rt>せんせい</rt></ruby>」と'
          '<a href="#note" title="「引用」">『本』</a>――…（完）</p>'
          '<p>上―下—左【右】ー</p><p>コーヒー</p>'
          '<svg><text>「図」</text></svg>';
      final html = buildTtsuEpubDocument(
        html: source,
        title: '「題」',
        backgroundColor: '#292832',
        textColor: '#ffffff',
        fontSize: 24,
        lineHeight: 1.6,
        padding: 4,
        textAlign: 'left',
        initialProgress: 0,
        tapToScroll: true,
        layout: layout,
      );
      final content = html_parser.parse(html).querySelector('#reader-content')!;
      final punctuation = content
          .querySelectorAll('.mangatan-vertical-punctuation')
          .map((node) => node.text);
      if (layout.isVerticalWriting) {
        expect(punctuation, [
          '「',
          '」',
          '『',
          '』',
          '――…（',
          '）',
          '―',
          '—',
          '【',
          '】ー',
          'ー',
          'ー',
        ]);
        expect(html, contains('text-orientation: sideways !important'));
      } else {
        expect(punctuation, isEmpty);
      }
      expect(content.querySelector('a')!.attributes['title'], '「引用」');
      expect(content.querySelector('svg span'), isNull);
      expect(content.querySelector('rt')!.text, 'せんせい');
      final text = NovelText(content.innerHtml);
      expect(text.paragraphs, NovelText(source).paragraphs);
      expect(text.find('コーヒー'), [(paragraph: 2, start: 0, end: 4)]);
      expect(text.find('先生」と『本』'), [(paragraph: 0, start: 3, end: 10)]);
    });

    test(
      'extension and downloaded chapters use the shared ${layout.label} surface',
      () {
        final data = buildExtensionReaderHtml(
          '<p>犬だ。<ruby>食<rt>た</rt></ruby>べた。</p>'
          '<img data-src="../book.jpg" onload="bad()">'
          '<img src="file:///private">'
          '<script>bad()</script>',
        );
        final html = buildTtsuEpubDocument(
          html: data,
          title: 'Chapter',
          backgroundColor: '#000000',
          textColor: '#ffffff',
          fontSize: 22,
          lineHeight: 1.6,
          padding: 4,
          textAlign: 'left',
          initialProgress: .4,
          initialPassage: (paragraph: 0, offset: 3),
          tapToScroll: true,
          layout: layout,
          enableHighlights: true,
          hideReadings: true,
          chapterUri: Uri.parse('https://example.org/novel/chapter/1'),
        );
        final document = html_parser.parse(html);
        expect(
          document.documentElement!.attributes['data-mangatan-reader-layout'],
          layout.documentValue,
        );
        expect(document.querySelector('#reader-content ruby')?.text, '食た');
        expect(
          document.querySelector('img')!.attributes['src'],
          'https://example.org/novel/book.jpg',
        );
        expect(document.querySelectorAll('img').last.attributes['src'], isNull);
        expect(html, isNot(contains('bad()')));
        expect(document.querySelector('[data-highlight]'), isNotNull);
        expect(html, contains('readerDictionary'));
        expect(html, contains('readerHighlight'));
        expect(html, contains('reader-speech'));
        expect(html, contains('reader-passage'));
        expect(html, contains('const initialProgress = 0.4'));
        expect(html, contains('const initialPassage = [0,3]'));
        expect(
          html,
          contains('showPassage(paragraph, offset, offset + 1, false, true)'),
        );
        expect(html, contains("event.pointerType === 'touch'"));
        expect(
          html,
          contains("content.addEventListener('click', handleReaderClick)"),
        );
        expect(
          html,
          contains(
            'if (!content.contains(event.target)) handleReaderClick(event)',
          ),
        );
      },
    );
  }

  final book = EpubNovel(
    name: 'Reader fixture',
    chapters: const [],
    images: [
      EpubResource(
        name: 'OEBPS/images/cover.png',
        content: Uint8List.fromList([137, 80, 78, 71]),
      ),
    ],
    stylesheets: const [],
  );

  test('builds a selectable, self-contained DOM reader', () {
    final document = buildTtsuEpubDocument(
      html: '<p>探偵はもう、死んでいる。</p><img src="../images/cover.png"><script>bad()</script>',
      book: book,
      title: '探偵',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'justify',
      initialProgress: 0.25,
      tapToScroll: true,
    );

    expect(document, contains('探偵はもう、死んでいる。'));
    expect(document, contains('data:image/png;base64,'));
    expect(document, isNot(contains('bad()')));
    expect(document, contains("call('readerDictionary'"));
    expect(document, contains('const initialProgress = 0.25'));
    expect(document, contains('margin-block-end: 0.00em !important'));
    expect(document, contains('user-select: text'));
    expect(document, contains("const lookupTrigger = \"leftClick\""));
    expect(document, contains('const additionalLeftClick = false'));
    expect(document, contains('const pointsAtActiveLookup = (x, y)'));
    expect(document, contains('activeLookup.originNode === hit.node'));
    expect(document, contains('originOffset: hit.offset'));
    expect(document, contains('lookupToken }'));
    expect(document, contains(r'\p{Radical}'));
    expect(
      RegExp(r'\\p\{Script=Hangul\}').allMatches(document).length,
      greaterThanOrEqualTo(2),
      reason: 'Hangul must be accepted by progress and dictionary scanning',
    );
    expect(document, contains('chimahonContinuousProgress'));
    expect(document, contains('jumpToChimahonProgress'));
    expect(document, contains('jumpToLogicalSpine'));
    expect(document, contains('restorePreviewPosition'));
    expect(document, contains('clearLogicalTarget'));
    expect(document, contains("querySelector('.mangatan-logical-marker')"));
    expect(document, contains('break-after: column'));
    expect(document, contains('min-height: 100vh'));
    expect(document, contains('metrics,'));
  });

  test('imported Japanese fonts get distinct, stable CSS and file names', () {
    final first = novelCustomFontFamilyName('明朝.ttf');
    final second = novelCustomFontFamilyName('楷書.ttf');
    expect(first, isNot(second));
    expect(first, novelCustomFontFamilyName('明朝.ttf'));
    expect(first, matches(RegExp(r'^[A-Za-z_][A-Za-z0-9_]+$')));
    expect(novelCustomFontFamilyName('${'長' * 255}.ttf').length, lessThan(128));
  });

  test('puts an imported font first and keeps the Japanese fallbacks', () {
    String build({String? fontUrl}) => buildTtsuEpubDocument(
      html: '<p>本文</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 4,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: false,
      customFontUrl: fontUrl,
    );

    final withFont = build(fontUrl: '../mangatan-fonts/MangatanUserFont_a.ttf');
    expect(
      withFont,
      contains(
        'font-family: "MangatanReaderCustom"; '
        'src: url("../mangatan-fonts/MangatanUserFont_a.ttf")',
      ),
    );
    expect(
      withFont,
      contains('font-family: "MangatanReaderCustom", "Yu Mincho"'),
    );

    final withoutFont = build();
    expect(withoutFont, isNot(contains('MangatanReaderCustom')));
    expect(withoutFont, contains('font-family: "Yu Mincho"'));
  });

  test('sizes the reader without rem, which publisher CSS can zero', () {
    // Japanese EPUBs may set html { font-size: 0 }; a rem-based width then
    // collapsed horizontal continuous mode to one character per line.
    final document = buildTtsuEpubDocument(
      html: '<p>本文</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 4,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: false,
    );
    final style = document.substring(
      document.indexOf('<style>'),
      document.indexOf('</style>'),
    );
    expect(style, isNot(matches(RegExp(r'\d(?:\.\d+)?rem\b'))));
  });

  test('drops script URLs from every attribute', () {
    final document = buildTtsuEpubDocument(
      html:
          '<a href=" JaVa\tscript:bad1()">a</a>'
          '<svg><a xlink:href="javascript:bad2()"><text>b</text></a></svg>'
          '<form action="javascript:bad3()"><button formaction="vbscript:bad4">c</button></form>'
          '<a href="data:text/html,bad5">d</a>'
          '<a href="chapter2.xhtml#note">kept</a>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: false,
    );

    for (final payload in ['bad1', 'bad2', 'bad3', 'bad4', 'bad5']) {
      expect(document, isNot(contains(payload)));
    }
    expect(document, contains('chapter2.xhtml#note'));
  });

  test('applies configurable logical paragraph spacing', () {
    final document = buildTtsuEpubDocument(
      html: '<p>first</p><p>second</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 12,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      paragraphSpacing: 1.2,
      layout: EpubReadingLayout.verticalPaged,
    );

    expect(document, contains('margin-block-end: 1.20em !important'));
    expect(document, isNot(contains('margin: 0 0 0 1.2')));
  });

  test('positions an exact cold-open target before reporting ready', () {
    final document = buildTtsuEpubDocument(
      html: '<p>chapter</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#f4ecd8',
      textColor: '#302a24',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0.25,
      initialChapterIndex: 4,
      initialChapterProgress: 0.6,
      initialSpineIndex: 7,
      tapToScroll: true,
    );

    expect(document, contains('const initialChapterIndex = 4'));
    expect(document, contains('const initialChapterProgress = 0.6'));
    expect(document, contains('const initialSpineIndex = 7'));
    expect(document, contains('await jumpToLogicalSpine(initialSpineIndex)'));
    expect(
      document.indexOf('await jumpToLogicalSpine(initialSpineIndex)'),
      lessThan(document.indexOf("call('readerReady'")),
    );
    expect(
      document.indexOf('requestAnimationFrame(resolve)'),
      lessThan(document.indexOf("call('readerReady'")),
    );
    expect(
      document.indexOf(".catch((error) =>"),
      lessThan(document.indexOf("call('readerReady'")),
    );
  });

  test('dismisses an active EPUB lookup from any primary click', () {
    for (final trigger in DictionaryLookupTrigger.values) {
      final document = buildTtsuEpubDocument(
        html: '<p>辞書</p>',
        book: book,
        title: 'fixture',
        backgroundColor: '#101010',
        textColor: '#f0f0f0',
        fontSize: 18,
        lineHeight: 1.8,
        padding: 24,
        textAlign: 'left',
        initialProgress: 0,
        tapToScroll: true,
        lookupTrigger: trigger,
        additionalLeftClick: false,
      );

      expect(document, contains('const additionalLeftClick = false'));
      expect(document, contains('const dismissReaderDictionary = () =>'));
      expect(document, contains("call('readerDismissDictionary')"));
      expect(
        document,
        contains('const hadActiveLookup = activeLookup != null'),
      );
      final lookupModeIndex = document.indexOf(
        'if (leftClickLookupEnabled(event))',
      );
      final fallbackDismissalIndex = document.lastIndexOf(
        'if (hadActiveLookup)',
      );
      expect(lookupModeIndex, greaterThanOrEqualTo(0));
      expect(
        lookupModeIndex,
        lessThan(fallbackDismissalIndex),
        reason:
            '${trigger.name} must allow an enabled click lookup to replace '
            'the popup before applying the anywhere-dismiss fallback',
      );
    }
  });

  test('rewrites SVG xlink image references used by fixed-layout EPUBs', () {
    final document = buildTtsuEpubDocument(
      html: '<svg xmlns="http://www.w3.org/2000/svg"><image xlink:href="../images/cover.png"/></svg>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      chapterHref: 'OEBPS/text/chapter.xhtml',
    );

    expect(document, contains('xlink:href="data:image/png;base64,'));
  });

  test(
    'resolves duplicate image names by chapter and preserves URL characters',
    () {
      final images = [
        EpubResource(name: 'a/cover.png', content: Uint8List.fromList([1])),
        EpubResource(name: 'b/cover.png', content: Uint8List.fromList([2])),
        EpubResource(name: 'b/a%23b.png', content: Uint8List.fromList([3])),
      ];
      final output = buildTtsuEpubDocument(
        html:
            '<p><img loading="lazy" src="cover.png?size=100"><img src="../a/cover.png">'
            '<img src="a%23b.png"><img src="unknown/COVER.PNG"></p>',
        book: EpubNovel(
          name: 'fixture',
          chapters: const [],
          images: images,
          stylesheets: const [],
        ),
        title: 'fixture',
        backgroundColor: '#101010',
        textColor: '#f0f0f0',
        fontSize: 18,
        lineHeight: 1.8,
        padding: 4,
        textAlign: 'left',
        initialProgress: 0,
        tapToScroll: false,
        chapterHref: 'b/chapter.xhtml',
        resourceUrlFor: (image) => 'resolved/${image.content.single}',
      );
      final content = html_parser
          .parse(output)
          .querySelector('#reader-content')!;
      expect(content.querySelector('img[loading="lazy"]'), isNull);
      expect(content.querySelectorAll('img').map((e) => e.attributes['src']), [
        'resolved/2',
        'resolved/1',
        'resolved/3',
        'resolved/1',
      ]);
    },
  );

  test('document revision stays beside the encoded EPUB chapter', () {
    String render(String href) => buildTtsuEpubDocument(
      html: '<p>本文</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 4,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: false,
      chapterHref: href,
    );
    final output = render('本/part%20%231%22/chapter.xhtml');
    expect(
      renderedEpubDocumentHref(output, 8),
      '本/part #1"/.mangatan-reader-8.html',
    );
    for (final invalid in [
      '..',
      '../outside/chapter.xhtml',
      '..%5Coutside/chapter.xhtml',
      'C:/outside/chapter.xhtml',
    ]) {
      expect(
        renderedEpubDocumentHref(render(invalid), 2),
        '.mangatan-reader-2.html',
      );
    }
  });

  test('fits standalone SVG covers without changing inline artwork', () {
    for (final layout in EpubReadingLayout.values) {
      final document = buildTtsuEpubDocument(
        html: '''
          <section data-mangatan-spine-index="0">
            <div><svg id="cover" width="100%" height="100%"
                viewBox="0 0 507 751" preserveAspectRatio="none">
              <image width="507" height="751" xlink:href="../images/cover.png"/>
            </svg></div>
          </section>
          <section data-mangatan-spine-index="1">
            <p>Text <svg id="inline" viewBox="0 0 10 5" preserveAspectRatio="none">
              <image href="../images/cover.png"/>
            </svg> text</p>
            <div><svg id="aligned" viewBox="0 0 500 750" preserveAspectRatio="xMinYMin meet">
              <image href="../images/cover.png"/>
            </svg></div>
          </section>
          <section data-mangatan-spine-index="2">
            <svg id="bare" viewBox="0 0 507 751" preserveAspectRatio="none">
              <image href="../images/cover.png"/>
            </svg>
          </section>
        ''',
        book: book,
        title: 'fixture',
        backgroundColor: '#292832',
        textColor: '#ffffff',
        fontSize: 18,
        lineHeight: 1.6,
        padding: 7,
        textAlign: 'left',
        initialProgress: 0,
        tapToScroll: true,
        chapterHref: 'OEBPS/text/titlepage.xhtml',
        layout: layout,
      );

      final reader = html_parser.parse(document);
      final cover = reader.querySelector('#cover')!;
      expect(cover.attributes['viewBox'], '0 0 507 751');
      expect(cover.attributes['preserveAspectRatio'], 'xMidYMid meet');
      expect(cover.outerHtml, contains('xlink:href="data:image/png;base64,'));
      final bare = reader.querySelector('#bare')!;
      expect(bare.attributes['data-mangatan-full-page-candidate'], 'true');
      expect(bare.attributes['preserveAspectRatio'], 'xMidYMid meet');
      expect(
        reader.querySelector('#inline')!.attributes['preserveAspectRatio'],
        'none',
      );
      expect(
        reader.querySelector('#aligned')!.attributes['preserveAspectRatio'],
        'xMinYMin meet',
      );
    }
  });

  test('generates middle-click dictionary lookup handling', () {
    final document = buildTtsuEpubDocument(
      html: '<p>辞書</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      lookupTrigger: DictionaryLookupTrigger.middleClick,
    );

    expect(document, contains("const lookupTrigger = \"middleClick\""));
    expect(document, contains("document.addEventListener('pointerup'"));
    expect(document, contains("document.addEventListener('auxclick'"));
    expect(document, contains("event.button !== 1"));
    expect(document, contains('middleLookupActive = true'));
    expect(document, contains("document.addEventListener('pointercancel'"));
    expect(document, contains("middleLookupActive"));
    expect(document, contains('triggerHeldLookupAt(x, y)'));
    expect(document, contains("call('readerDismissDictionary')"));
    expect(document, contains("event.preventDefault()"));
  });

  test('bridges trackpad wheels and two-finger touch panning', () {
    final document = buildTtsuEpubDocument(
      html: '<p>scroll fixture</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 12,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
    );

    expect(document, contains('event.deltaMode === 1'));
    expect(document, contains('scrollByPixels(delta)'));
    expect(document, contains('const touchCenter = (touches) =>'));
    expect(document, contains("document.addEventListener('touchstart'"));
    expect(document, contains("document.addEventListener('touchmove'"));
    expect(document, contains('if (!twoFingerPan) return'));
    expect(document, contains('event.preventDefault()'));
    final wheelAndTouchHandlers = document.substring(
      document.indexOf("document.addEventListener('wheel'"),
      document.indexOf("content.addEventListener('scroll'"),
    );
    expect(wheelAndTouchHandlers, isNot(contains("call('readerChapter'")));
  });

  test('turns one page for every unmodified wheel event', () {
    final document = buildTtsuEpubDocument(
      html: '<p>paged scroll fixture</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 12,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      layout: EpubReadingLayout.horizontalPaged,
    );

    final wheelHandler = document.substring(
      document.indexOf("document.addEventListener('wheel'"),
      document.indexOf('const touchCenter = (touches) =>'),
    );
    expect(
      wheelHandler,
      contains('if (event.ctrlKey || event.metaKey) return'),
    );
    expect(
      wheelHandler,
      contains(
        'const pageDelta = event.deltaY !== 0 ? event.deltaY : event.deltaX',
      ),
    );
    expect(wheelHandler, contains('scrollPage(pageDelta > 0 ? 1 : -1)'));
    expect(wheelHandler, isNot(contains('wheelLocked')));
    expect(wheelHandler, isNot(contains('wheelUnlockTimer')));
  });

  test('bridges back inputs from the embedded reader to Flutter', () {
    final document = buildTtsuEpubDocument(
      html: '<p>back fixture</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 12,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
    );

    expect(document, contains("event.key === 'Escape'"));
    expect(document, contains("event.key === 'Backspace'"));
    expect(document, contains("event.key === 'BrowserBack'"));
    expect(document, contains('event.button === 3'));
    expect(document, contains("call('readerBack')"));
  });

  test('generates left/right-agnostic Shift dictionary lookup handling', () {
    final document = buildTtsuEpubDocument(
      html: '<p>辞書</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      lookupTrigger: DictionaryLookupTrigger.shift,
      additionalLeftClick: true,
    );

    expect(document, contains("const lookupTrigger = \"shift\""));
    expect(document, contains('const additionalLeftClick = true'));
    expect(document, contains('const leftClickLookupEnabled = (event) =>'));
    expect(document, contains("event.pointerType === 'mouse'"));
    expect(document, contains('triggerLookupAt(event.clientX, event.clientY)'));
    expect(document, contains("event.key === 'Shift'"));
    expect(document, contains('!event.repeat'));
    expect(document, contains('const setShiftLookupActive = (active) =>'));
    expect(document, contains('setShiftLookupActive(true);'));
    expect(document, contains("document.addEventListener('keyup'"));
    expect(document, contains('setShiftLookupActive(false);'));
    expect(document, contains("event.shiftKey || shiftLookupActive"));
    expect(document, contains('triggerHeldLookupAt(x, y)'));
    expect(document, contains("call('readerDismissDictionary')"));
  });

  test('accepts Flutter pointer positions and hover lookups', () {
    final document = buildTtsuEpubDocument(
      html: '<p>辞書</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      lookupOnHover: true,
    );

    expect(document, contains('const lookupOnHover = true'));
    expect(document, contains('pointerAt,'));
    expect(document, contains('pointerLeft,'));
    expect(document, contains('setPopupHovered,'));
    expect(document, contains("call('readerHoverMiss')"));
    expect(document, contains("call('readerHoverHit')"));
    expect(document, contains('if (hover) lookup.hover = true;'));
    // Shift is not a separate trigger while hover lookup is on.
    expect(
      document,
      contains("if (lookupTrigger !== 'shift' || lookupOnHover)"),
    );
  });

  test('does not allow EPUB markup to inject executable elements', () {
    final document = buildTtsuEpubDocument(
      html: '<iframe src="https://example.test"></iframe><p>safe</p>',
      book: book,
      title: 'fixture',
      backgroundColor: 'not-a-color',
      textColor: 'also-invalid',
      fontSize: 14,
      lineHeight: 1.5,
      padding: 12,
      textAlign: 'invalid',
      initialProgress: 4,
      tapToScroll: false,
    );

    expect(document, isNot(contains('<iframe')));
    expect(document, contains('--reader-bg: #292832'));
    expect(document, contains('text-align: left'));
    expect(document, contains('const initialProgress = 1.0'));
  });

  test(
    'keeps EPUB-relative resources and stylesheet links in a file session',
    () {
      final document = buildTtsuEpubDocument(
        html: '''
        <html><head><link rel="stylesheet" href="../css/book.css"></head>
        <body><p style="display:none">日本語</p><img src="../images/cover.png"></body></html>
      ''',
        book: EpubNovel(
          name: 'Reader fixture',
          chapters: const [],
          images: book.images,
          stylesheets: [
            EpubResource(
              name: 'OEBPS/css/book.css',
              content: Uint8List.fromList([]),
            ),
          ],
        ),
        title: 'fixture',
        backgroundColor: '#101010',
        textColor: '#f0f0f0',
        fontSize: 18,
        lineHeight: 1.8,
        padding: 24,
        textAlign: 'justify',
        initialProgress: 0,
        tapToScroll: true,
        chapterHref: 'OEBPS/text/chapter.xhtml',
        resourceUrlFor: (resource) => resource.name.endsWith('.css')
            ? '../css/book.css'
            : '../images/cover.png',
      );

      expect(document, contains('href="../css/book.css"'));
      expect(document, contains('src="../images/cover.png"'));
      expect(document, isNot(contains('data:image/png;base64,')));
      expect(document, isNot(contains('display:none')));
      expect(document, contains('const lookupAt = ('));
      expect(document, contains('existingHit = null'));
      expect(document, contains("call('readerLink', href)"));
      expect(document, contains('sentenceFor'));
    },
  );

  test('uses one selectable DOM for paged and vertical Japanese layouts', () {
    final document = buildTtsuEpubDocument(
      html: '<p>EPUB reader fixture</p>',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'justify',
      initialProgress: 0.5,
      tapToScroll: true,
      layout: EpubReadingLayout.verticalPaged,
    );

    expect(document, contains('data-mangatan-reader-layout="vertical-pages"'));
    expect(document, contains('writing-mode: vertical-rl'));
    expect(document, contains('const pageMode = true'));
    expect(document, contains('const verticalWriting = true'));
    expect(document, contains('const scanLookup ='));
    expect(document, contains('fragment.querySelectorAll'));
    expect(document, contains("const axis = verticalWriting\n          ? 'y'"));
    expect(
      document,
      contains(
        'const yMax = Math.max(0, root.scrollHeight - root.clientHeight)',
      ),
    );
    expect(
      document,
      contains(
        "const pageSize = axis === 'x' ? root.clientWidth : root.clientHeight",
      ),
    );
    expect(document, contains('const calculateProgress = () =>'));
    expect(document, contains('const restoreProgress = async (value)'));
    expect(document, contains('range.getClientRects()'));
    expect(document, isNot(contains('const estimatedPages =')));
    expect(document, isNot(contains('--mangatan-page-shift')));
    expect(document, contains("document.addEventListener('wheel'"));
    expect(document, contains("event.key === 'ArrowLeft'"));
    expect(document, contains('const highlightMatch = (count, expectedToken)'));
    // A hit on 𠮷野 in 𠮷野家 consumes three UTF-16 units, two glyphs.
    expect(document, contains('remaining -= character.length;'));
    expect(
      document,
      contains(
        "CSS.highlights.set('hoshi-selection', new Highlight(...ranges))",
      ),
    );
    expect(document, isNot(contains('selection.addRange(range)')));
    expect(document, contains('lookupToken'));
    expect(document, contains('const clearLookup = (expectedToken)'));
    expect(document, contains("call('readerPrefetch', { text })"));
    expect(document, isNot(contains('highlightMatch(1)')));
    expect(document, contains("content.querySelectorAll('ruby')"));
    expect(document, contains('column-count: auto !important'));
    expect(document, contains('column-gap: 48.0vh !important'));
    expect(document, contains('alignToPage(context, progress * context.max)'));
    expect(document, contains('const measureLastContentPage = () =>'));
    expect(document, contains('measuredPageMax = measureLastContentPage()'));
    expect(document, contains("'img, svg, video, canvas, table, hr'"));
    expect(document, contains("content.addEventListener('scroll'"));
    expect(document, contains('if (pageMode && !verticalWriting)'));
    expect(document, isNot(contains('maxAligned')));
    expect(document, contains('background: rgba(138, 180, 248, .62)'));
    expect(
      document,
      contains('background: rgba(160, 160, 160, .4) !important'),
    );
    expect(document, contains('const classifyFullPageMedia = () =>'));
    expect(
      document,
      contains('media === candidate ? null : media.parentElement'),
    );
    expect(
      document,
      contains('sectionStart(visibleMediaPage, rawPageContext())'),
    );
    expect(document, contains('if (!pageMode) return'));
    expect(document, contains("width >= 300 || height >= 300"));
    expect(document, contains('break-before: column !important'));
    expect(document, contains('break-after: column !important'));
    expect(
      document,
      contains("candidate.classList.add('mangatan-full-page-media')"),
    );
    expect(
      document,
      contains("wrapper.classList.add('mangatan-full-page-media-wrapper')"),
    );
    // The resize handler also measures pages. Check the initial load sequence.
    final loading = document.substring(document.indexOf('const imagesReady ='));
    final classify = loading.indexOf('.then(() => classifyFullPageMedia())');
    expect(classify, greaterThanOrEqualTo(0));
    expect(
      loading.indexOf('measuredPageMax = measureLastContentPage()'),
      greaterThan(classify),
    );
  });

  test('marks standalone media wrappers without promoting inline images', () {
    final document = buildTtsuEpubDocument(
      html: '''
        <section data-mangatan-spine-index="0">
          <p id="standalone"><span class="img"><img src="data:image/png;base64,AA=="></span></p>
          <p id="inline">before <img src="data:image/png;base64,AA=="> after</p>
          before <img id="direct-inline" src="data:image/png;base64,AA=="> after
          <p id="small"><img width="96" src="data:image/png;base64,AA=="></p>
          <p id="gaiji"><img class="gaiji-line" src="data:image/png;base64,AA=="></p>
          <div id="illustration" class="illustration"><img src="data:image/png;base64,AA=="></div>
          <h1 id="heading"><img src="data:image/png;base64,AA=="></h1>
          <div id="fixed"><svg viewBox="0 0 1434 2048"><image href="data:image/png;base64,AA=="></image></svg></div>
          <p id="page-one"><img src="data:image/png;base64,AA=="></p>
          <p id="page-two"><img src="data:image/png;base64,AA=="></p>
          <div id="consecutive"><img id="first" src="data:image/png;base64,AA=="><img id="second" src="data:image/png;base64,AA=="></div>
        </section>
      ''',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      layout: EpubReadingLayout.horizontalPaged,
    );

    final reader = html_parser
        .parse(document)
        .querySelector('#reader-content')!;
    final candidates = reader
        .querySelectorAll('[data-mangatan-full-page-candidate]')
        .map((element) => element.id)
        .toSet();
    expect(
      candidates,
      containsAll(<String>{'standalone', 'fixed', 'page-one', 'page-two'}),
    );
    expect(candidates, isNot(contains('inline')));
    expect(candidates, isNot(contains('direct-inline')));
    expect(candidates, isNot(contains('small')));
    expect(candidates, isNot(contains('gaiji')));
    expect(candidates, isNot(contains('illustration')));
    expect(candidates, isNot(contains('heading')));
    expect(candidates, isNot(contains('first')));
    expect(candidates, isNot(contains('second')));
  });

  test('promotes nested and display-utility picture wrappers', () {
    final document = buildTtsuEpubDocument(
      html: '''
        <section data-mangatan-spine-index="0">
          <div id="nested"><div><span><img src="data:image/png;base64,AA=="></span></div></div>
          <div id="kobo" class="display-inline-block"><img src="data:image/png;base64,AA=="></div>
          <div id="inline-img" class="inline-img"><img src="data:image/png;base64,AA=="></div>
          <div id="pair"><div><img id="left" src="data:image/png;base64,AA=="></div><div><img id="right" src="data:image/png;base64,AA=="></div></div>
        </section>
      ''',
      book: book,
      title: 'fixture',
      backgroundColor: '#101010',
      textColor: '#f0f0f0',
      fontSize: 18,
      lineHeight: 1.8,
      padding: 24,
      textAlign: 'left',
      initialProgress: 0,
      tapToScroll: true,
      layout: EpubReadingLayout.horizontalPaged,
    );

    final candidates = html_parser
        .parse(document)
        .querySelector('#reader-content')!
        .querySelectorAll('[data-mangatan-full-page-candidate]')
        .map((element) => element.id)
        .toSet();
    // A picture several levels down is still the wrapper's only picture.
    expect(candidates, contains('nested'));
    // "display-inline-block" is CSS layout, not an inline image.
    expect(candidates, contains('kobo'));
    expect(candidates, isNot(contains('inline-img')));
    // Two pictures side by side stay in the flow.
    expect(candidates, isNot(contains('pair')));
  });

  test(
    'supports continuous vertical writing on the horizontal scroll axis',
    () {
      final document = buildTtsuEpubDocument(
        html: '<p>縦書きの連続表示</p>',
        book: book,
        title: 'fixture',
        backgroundColor: '#292832',
        textColor: '#cccccc',
        fontSize: 18,
        lineHeight: 1.8,
        padding: 12,
        textAlign: 'justify',
        initialProgress: 0.25,
        tapToScroll: true,
        layout: EpubReadingLayout.verticalContinuous,
      );

      expect(
        document,
        contains('data-mangatan-reader-layout="vertical-scroll"'),
      );
      expect(document, contains('--reader-padding: 12.0vh'));
      expect(document, contains('const pageMode = false'));
      expect(document, contains('const verticalWriting = true'));
      expect(
        document,
        contains('const continuousVertical = verticalWriting && !pageMode'),
      );
      expect(document, contains('const continuousVerticalContext = () =>'));
      expect(document, contains('content.scrollWidth - content.clientWidth'));
      expect(document, contains('overflow-x: auto !important'));
      expect(document, contains('overflow-y: hidden !important'));
    },
  );

  test('exposes every writing direction and flow combination', () {
    expect(
      EpubReadingLayout.fromAxes(vertical: false, paged: false),
      EpubReadingLayout.horizontalContinuous,
    );
    expect(
      EpubReadingLayout.fromAxes(vertical: false, paged: true),
      EpubReadingLayout.horizontalPaged,
    );
    expect(
      EpubReadingLayout.fromAxes(vertical: true, paged: true),
      EpubReadingLayout.verticalPaged,
    );
    expect(
      EpubReadingLayout.fromAxes(vertical: true, paged: false),
      EpubReadingLayout.verticalContinuous,
    );
  });

  test('writes generated reader shells as HTML beside the source XHTML', () {
    const document =
        '<html data-mangatan-reader-href="OEBPS/text/chapter.xhtml"></html>';

    expect(
      renderedEpubDocumentHref(document, 7),
      'OEBPS/text/.mangatan-reader-7.html',
    );
  });
}
