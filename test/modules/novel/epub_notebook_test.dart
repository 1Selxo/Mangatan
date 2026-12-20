import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart';
import 'package:mangayomi/modules/novel/utils/novel_notebook.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/services/reading_profiles.dart';

class MemoryProfile extends ReadingProfile {
  MemoryProfile() : super('novel.1');
  final values = <String, Object?>{};
  @override
  T get<T>(String key, T fallback) => (values[key] ?? fallback) as T;
  @override
  Future<void> set(String key, Object? value) async => values[key] = value;
}

void main() {
  const source =
      '<html><head><style>p { color: blue }</style></head>'
      '<body><section id="one"><p>辞書と辞書</p></section>'
      '<section id="two"><p>🍵<ruby>食<rt>た</rt></ruby>べた</p></section></body></html>';

  test(
    'sentence limits preserve quotes, decimal points and return offsets',
    () {
      final text = NovelText('<p>「何？」次。 3.14 is pi. Yes! 最後</p>');
      final line = text.paragraphs.single;
      List<String> pages(int limit) => text
          .pagesFor(0, limit)
          .map((r) => line.substring(r.start, r.end))
          .toList();
      expect(pages(0), [line]);
      expect(pages(1), ['「何？」', '次。 ', '3.14 is pi. ', 'Yes! ', '最後']);
      expect(pages(2), ['「何？」次。 ', '3.14 is pi. Yes! ', '最後']);
      expect(pages(3).join(), line);
    },
  );
  test(
    'one volume shares highlights across routes, preserving styles and ruby',
    () async {
      final profile = MemoryProfile();
      final book = NovelNotebook(profile, archive: 'Book 1.epub');
      final text = NovelText(source);
      final hit = text.find('辞書').last;
      final ruby = text.find('食べた').single;
      expect(ruby.start, 2);
      final note = NovelNote(11, 'One', hit, '辞書', 'Second occurrence', 2);
      await book.update(note);
      await book.update(NovelNote(12, 'Two', ruby, '食べた', '', 0));
      final reopened = NovelNotebook(profile, archive: 'Book 1.epub');
      final marked = reopened.annotate(source, 13, fullDocument: true);
      final html = parse(marked);
      expect(html.head!.querySelector('style')!.text, contains('blue'));
      expect(html.querySelector('#one p')!.nodes.first.text, '辞書と');
      expect(html.querySelector('#one [data-reader-note]')!.text, '辞書');
      expect(html.querySelector('#two ruby span')!.text, '食');
      expect(html.querySelector('#two rt')!.text, 'た');
      expect(NovelText(marked).paragraphs, text.paragraphs);
      expect(NovelNotebook(profile, archive: 'Book 2.epub').entries, isEmpty);
      expect(NovelNotebook(profile).entries, isEmpty);
      await reopened.update(note, remove: true);
      expect(book.entries.single.quote, '食べた');
    },
  );
  test(
    'chapter notes and stale anchors never highlight a different occurrence',
    () async {
      final notebook = NovelNotebook(MemoryProfile());
      final matches = NovelText(source).find('辞書');
      final note = NovelNote(2, 'Two', matches.last, '辞書', '', 0);
      await notebook.update(note);
      expect(notebook.annotate(source, 1), source);
      expect(notebook.annotate(source, 2), contains('data-reader-note'));
      expect(note.locate(NovelText('<p>あ辞書と辞書</p>')), isNull);
      expect(note.locate(NovelText('<p>い辞書</p>'))?.start, 1);
    },
  );
}
