import 'dart:convert';

import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart';
import 'package:html/dom.dart' as dom;
import 'package:mangayomi/modules/novel/widgets/novel_ruby.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/novel/tts/novel_tts_service.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_chapter_search.dart';
import 'package:mangayomi/modules/novel/widgets/novel_illustrations.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const fixture =
      '<div>Intro<p>  𠮷<ruby>猫<rp>(</rp><rt>ねこ</rt><rp>)</rp></ruby>'
      'は<b>元気</b>です。次の文。<br>Line two</p>End'
      '<style>css</style><span hidden>Hidden</span>'
      '<span style="display: none">Hidden</span><script>script</script></div>';

  test(
    'online and downloaded JSON, bare HTML and plain text preserve text',
    () {
      const chapter =
          '<p title="a &quot;quote&quot;">One &amp; two</p><p>二</p>';
      expect(
        buildExtensionReaderHtml(jsonEncode(chapter)),
        buildExtensionReaderHtml(chapter),
      );
      expect(NovelText(buildExtensionReaderHtml('"$chapter"')).paragraphs, [
        'One & two',
        '二',
      ]);
      expect(
        NovelText(buildExtensionReaderHtml(r'"A\n\u732b\nC"')).paragraphs,
        ['A', '猫', 'C'],
      );
      expect(NovelText(buildExtensionReaderHtml('x')).paragraphs, ['x']);
      expect(
        NovelText(buildExtensionReaderHtml(r'<p>C:\novels</p>'))
            .paragraphs
            .single,
        r'C:\novels',
      );
      expect(buildExtensionReaderHtml('a\n&lt;b&gt;'), contains('&lt;b&gt;'));
    },
  );

  test('speech follows visible mixed content and skips ruby, styles and hidden elements', () {
    final service = NovelTtsService.instance;
    final paragraphs = service.extractParagraphs(fixture);
    expect(paragraphs, ['Intro', '𠮷猫は元気です。次の文。', 'Line two', 'End']);
    final (html, count) = service.highlightHtml(
      fixture,
      1,
      wordStart: 2,
      wordEnd: 6,
    );
    final body = parse(html).body!;
    expect(count, paragraphs.length);
    expect(
      body.querySelectorAll('[data-tts-word]').map((node) => node.text).join(),
      '猫は元気',
    );
    expect(body.querySelectorAll('novel-position'), hasLength(1));
    expect(body.querySelector('rt')!.text, 'ねこ');
    expect(service.extractParagraphs(html), paragraphs);
    expect(
      service.extractParagraphs(withoutNovelReadings(fixture)),
      paragraphs,
    );
    expect(withoutNovelReadings(fixture), isNot(contains('<rt>')));
  });

  test('search follows literal matches across tags and retains the sentence for mining', () {
    final book = NovelText(fixture);
    final hit = book.find('猫は元気').single;
    expect(hit, (paragraph: 1, start: 2, end: 6));
    expect(book.find('ねこ'), isEmpty);
    expect(book.find('LINE TWO').single.paragraph, 2);
    expect(book.find('.*'), isEmpty);
    expect(book.sentenceFor('元気'), '𠮷猫は元気です。');
    expect(book.sentenceFor('次'), '次の文。');
    expect(NovelText('<p>Hi.</p><p>Hi again.</p>').sentenceFor('Hi'), 'Hi');
    final marked = parse(book.highlight(hit));
    expect(
      marked
          .querySelectorAll('[data-novel-match]')
          .map((node) => node.text)
          .join(),
      '猫は元気',
    );
    expect(marked.querySelectorAll('novel-position'), hasLength(1));
    expect(marked.querySelector('b')!.text, '元気');
  });

  test('images resolve relative paths, prefer lazy sources and protect credentials', () {
    ImageProvider? provider(String src) => novelImageProvider(
      src,
      chapter: Uri.parse('https://reader.test/story/chapter/2'),
      source: Uri.parse('https://reader.test/'),
      headers: const {
        'Cookie': 'secret',
        'Authorization': 'private',
        'Referer': 'https://reader.test/',
      },
    );
    final img = parse('<img data-src="../scene.jpg" src="loading.gif">')
        .querySelector('img')!;
    final image = provider(novelImageSource(img)!) as NetworkImage;
    expect(image.url, 'https://reader.test/story/scene.jpg');
    expect(image.headers!['Cookie'], 'secret');
    final cdn = provider('//img.test/scene.png') as NetworkImage;
    expect(cdn.headers, {'Referer': 'https://reader.test/'});
    expect(provider('file:///secret'), isNull);
    expect(provider('data:text/html,secret'), isNull);
    expect(provider('data:image/png;base64,aGk='), isA<MemoryImage>());
  });

  testWidgets(
    'search can jump to a later occurrence and reveal its inline marker',
    (tester) async {
      final source =
          '<p>Match here</p>${'<p>Other line.</p>' * 60}<p>Last <i>match</i></p>';
      final book = NovelText(source);
      final key = GlobalKey();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: NovelChapterSearch(text: book, initial: ''),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'match');
      await tester.pump();
      expect(find.byType(ListTile), findsNWidgets(2));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Html(
                data: book.highlight(book.find('match').last),
                extensions: [
                  TagExtension(
                    tagsToExtend: const {'novel-position'},
                    builder: (_) => SizedBox(key: key, width: 0, height: 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(key.currentContext, isNotNull);
      await Scrollable.ensureVisible(key.currentContext!, alignment: .35);
      await tester.pump();
      expect(scroll.offset, greaterThan(300));
    },
  );

  testWidgets(
    'ruby keeps the marked base visible with its reading and anchor',
    (tester) async {
      final key = GlobalKey();
      final text = NovelText(fixture);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SelectionArea(
              child: Html(
                data: text.highlight(text.find('猫').single),
                extensions: [novelRubyExtension(key)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('猫'), findsOneWidget);
      expect(find.text('ねこ'), findsOneWidget);
      expect(key.currentContext, isNotNull);
    },
  );

  testWidgets('inline illustration opens the gallery at the matching image', (
    tester,
  ) async {
    const html = '<p><img src="1"></p><p><img src="2"></p>';
    final image = MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    final gallery = NovelIllustrations(html, (_) => image);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Html(
              data: html,
              extensions: [
                TagExtension(
                  tagsToExtend: const {'img'},
                  builder: (ext) =>
                      gallery.inline(context, ext.node as dom.Element),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(image, tester.element(find.byType(Scaffold))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(2));
    await tester.tap(find.byType(Image).last);
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewGallery), findsOneWidget);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewGallery), findsNothing);
  });
}
