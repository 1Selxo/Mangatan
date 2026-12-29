import 'dart:ui';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/modules/manga/reader/managers/chapter_preload_manager.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/manga/reader/utils/reader_page_index_math.dart';
import 'package:mangayomi/services/get_chapter_pages.dart';
import 'package:mangayomi/services/reader/decoded_image_budget.dart';

final ch1 = Chapter(id: 101, mangaId: 1, name: 'Chapter 1', url: '/c1');
final ch2 = Chapter(id: 102, mangaId: 1, name: 'Chapter 2', url: '/c2');

UChapDataPreload page(Chapter ch, int index, {bool wide = false}) =>
    UChapDataPreload(ch, null, null, null, null, index, null, index)
      ..loadedWidth = wide ? 2000 : 1000
      ..loadedHeight = 1400;

List<UChapDataPreload> chapterPages(Chapter ch, int count, {int? wideAt}) => [
  for (var i = 0; i < count; i++) page(ch, i, wide: i == wideAt),
];

UChapDataPreload transition() => UChapDataPreload.transition(
  currentChapter: ch1,
  nextChapter: ch2,
  mangaName: 'Manga',
  pageIndex: 0,
);

GetChapterPagesModel _model(List<UChapDataPreload> pages) =>
    GetChapterPagesModel(
      path: null,
      pageUrls: [],
      isLocaleList: [],
      archiveImages: [],
      uChapDataPreload: pages,
      localImagePaths: [],
    );

ReaderPageIndexMath doublePage(List<UChapDataPreload> pages) =>
    ReaderPageIndexMath(
      isDoublePageActive: true,
      singleFirst: false,
      pageCount: pages.length,
      pages: pages,
    );

void main() {
  group('page counter in double-page mode', () {
    test('a page of the next chapter is labelled from its own spread', () {
      // Chapter 1 has 5 pages, then the transition, then chapter 2. Chapter
      // 2's page 6 (index 5) used to be looked up at slot 5, the transition,
      // and the counter came out blank.
      final pages = [
        ...chapterPages(ch1, 5),
        transition(),
        ...chapterPages(ch2, 8),
      ];

      final math = doublePage(pages);

      expect(math.chapterPageLabel(5, ch2.id, 8), '5-6');
      expect(math.chapterPageLabel(0, ch2.id, 8), '1-2');
    });

    test('a wide page earlier in the list does not shift the next chapter', () {
      final pages = [
        ...chapterPages(ch1, 6, wideAt: 2),
        transition(),
        ...chapterPages(ch2, 6),
      ];

      // Chapter 1's own spreads are 1-2, 3, 4-5, 6; chapter 2 pairs from 1.
      expect(doublePage(pages).chapterPageLabel(2, ch2.id, 6), '3-4');
    });

    test('single-page mode shows the page number as is', () {
      final pages = chapterPages(ch1, 4);
      final math = ReaderPageIndexMath(
        isDoublePageActive: false,
        singleFirst: false,
        pageCount: pages.length,
        pages: pages,
      );

      expect(math.chapterPageLabel(2, ch1.id, 4), '3');
    });

    test('a page that is not loaded falls back to its number', () {
      expect(
        doublePage(chapterPages(ch1, 4)).chapterPageLabel(9, 999, 4),
        '10',
      );
    });
  });

  group('splitting a wide page', () {
    test('replacing a page releases its cached decoded pixels', () {
      final manager = ChapterPreloadManager()..initialize(chapterPages(ch1, 1));
      final original = manager.pages.single;
      final budget = DecodedImageBudget.instance;
      final bytes = budget.totalBytes;
      final recorder = PictureRecorder();
      Canvas(recorder);
      final picture = recorder.endRecording();
      original.decodedImage = picture.toImageSync(4, 5);
      picture.dispose();
      expect(budget.totalBytes, bytes + 80);

      manager.splitPage(0, page(ch1, 0), page(ch1, 0));
      expect(original.decodedImage, isNull);
      expect(budget.totalBytes, bytes);
    });

    test('every later page moves one slot down', () {
      final manager = ChapterPreloadManager()..initialize(chapterPages(ch1, 4));
      final wide = manager.pages[1];

      manager.splitPage(
        1,
        UChapDataPreload(ch1, null, null, null, null, 1, null, 1)
          ..srcRect = const Rect.fromLTWH(0, 0, 500, 1400),
        UChapDataPreload(ch1, null, null, null, null, 1, null, 1)
          ..srcRect = const Rect.fromLTWH(500, 0, 500, 1400),
      );

      expect(manager.pages, hasLength(5));
      expect(manager.pages.map((p) => p.pageIndex), [0, 1, 2, 3, 4]);
      // The pages after the split still know which page of the chapter
      // they are.
      expect(manager.pages.map((p) => p.index), [0, 1, 1, 2, 3]);
      expect(manager.pages, isNot(contains(wide)));
    });

    test('the two halves get different widget keys', () {
      final left = UChapDataPreload(ch1, null, null, null, null, 1, null, 1)
        ..srcRect = const Rect.fromLTWH(0, 0, 500, 1400);
      final right = UChapDataPreload(ch1, null, null, null, null, 1, null, 2)
        ..srcRect = const Rect.fromLTWH(500, 0, 500, 1400);

      expect(left.widgetKey(1), isNot(right.widgetKey(2)));
      expect(page(ch1, 1).widgetKey(1), '101-1');
    });
  });

  group('preloading', () {
    test(
      'revisiting an evicted chapter preserves neighbors and page slots',
      () async {
        final ch3 = Chapter(id: 103, mangaId: 1, name: 'Chapter 3', url: '/c3');
        final ch4 = Chapter(id: 104, mangaId: 1, name: 'Chapter 4', url: '/c4');
        final manager = ChapterPreloadManager()
          ..initialize(chapterPages(ch2, 1));
        await manager.preloadPrevChapter(_model(chapterPages(ch1, 1)), ch2);
        await manager.preloadNextChapter(_model(chapterPages(ch3, 1)), ch2);
        await manager.preloadNextChapter(_model(chapterPages(ch4, 1)), ch3);

        manager.evictOldChapters(ch3);
        expect(manager.isChapterEvicted(ch1), isTrue);
        expect(
          await manager.preloadPrevChapter(_model(chapterPages(ch1, 1)), ch2),
          0,
        );
        expect(
          await manager.preloadNextChapter(_model(chapterPages(ch1, 1)), ch2),
          isFalse,
        );
        expect(manager.pages, hasLength(7));

        manager.markChapterAsLoaded(ch1);
        manager.evictOldChapters(ch1);
        expect(manager.isChapterLoaded(ch1), isTrue);
        expect(manager.isChapterLoaded(ch2), isTrue);
        expect(manager.isChapterEvicted(ch3), isTrue);
        expect(manager.isChapterEvicted(ch4), isTrue);
        await manager.dispose();
        manager.markChapterAsLoaded(ch4);
        expect(manager.loadedChapterCount, 0);
      },
    );

    test('archive eviction and reload include split originals and the chapter model', () async {
      final ch3 = Chapter(id: 103, mangaId: 1, name: 'Chapter 3', url: '/c3');
      final original = page(ch1, 0);
      final model = _model([original]);
      final bytes = Uint8List.fromList([1, 2, 3]);
      model.archiveImages.add(bytes);
      final left = page(ch1, 0);
      final right = page(ch1, 0);
      for (final p in [original, left, right]) {
        p.chapterUrlModel = model;
        p.archiveImage = bytes;
      }
      final manager = ChapterPreloadManager()
        ..initialize(model.uChapDataPreload);
      manager.splitPage(0, left, right);
      await manager.preloadNextChapter(_model(chapterPages(ch2, 1)), ch1);
      await manager.preloadNextChapter(_model(chapterPages(ch3, 1)), ch2);
      expect(manager.evictOldChapters(ch3), [0, 1]);
      expect(model.archiveImages, [null]);
      for (final p in [original, left, right]) {
        expect(p.archiveImage, isNull);
      }
      expect(manager.restoreArchiveImages(ch1, []), isFalse);
      expect(manager.restoreArchiveImages(ch1, [null]), isFalse);
      expect(manager.isChapterEvicted(ch1), isTrue);
      expect(manager.restoreArchiveImages(ch1, [bytes]), isTrue);
      for (final p in [original, left, right]) {
        expect(p.archiveImage, same(bytes));
      }
      expect(model.archiveImages.single, same(bytes));
      expect(manager.isChapterLoaded(ch1), isTrue);
    });

    test('scrolling shares a read-only list with live page data', () {
      final manager = ChapterPreloadManager()..initialize(chapterPages(ch1, 3));
      final pages = manager.pages;
      expect(() => pages.clear(), throwsUnsupportedError);

      pages.first.loadedHeight = 1800;
      expect(manager.pages.first.loadedHeight, 1800);
      expect(manager.pages, same(pages));

      final replacement = page(ch1, 0);
      manager.replacePage(0, [replacement]);
      expect(manager.pages.first, same(replacement));
      expect(pages.first, isNot(same(replacement)));
    });

    test('listeners see the new page order before the next build', () async {
      final manager = ChapterPreloadManager()..initialize(chapterPages(ch2, 2));
      final initial = manager.pages;
      final updates = <List<UChapDataPreload>>[];
      manager.onPagesUpdated = () => updates.add(manager.pages);

      await manager.preloadPrevChapter(_model(chapterPages(ch1, 1)), ch2);
      manager.addLastChapterTransition(ch2);

      expect(initial, hasLength(2));
      expect(updates.first, hasLength(4));
      expect(updates.first[2], same(initial.first));
      expect(updates.last, same(manager.pages));
      expect(updates.last.last.isLastChapter, isTrue);

      manager.initialize(chapterPages(ch1, 1));
      expect(manager.pages, hasLength(1));
      await manager.dispose();
      expect(manager.pages, isEmpty);
    });

    test('the next chapter follows a transition page', () async {
      final manager = ChapterPreloadManager()..initialize(chapterPages(ch1, 3));
      final initial = manager.pages;

      final added = await manager.preloadNextChapter(
        _model(chapterPages(ch2, 2)),
        ch1,
      );

      expect(added, isTrue);
      expect(initial, hasLength(3));
      expect(manager.pages[3].isTransitionPage, isTrue);
      expect(manager.pages.sublist(4).map((p) => p.chapter?.id), [102, 102]);
      expect(manager.pages.sublist(4).map((p) => p.pageIndex), [4, 5]);
    });

    test(
      'only the chapters around the current one keep their images',
      () async {
        final ch3 = Chapter(id: 103, mangaId: 1, name: 'Chapter 3', url: '/c3');
        final ch4 = Chapter(id: 104, mangaId: 1, name: 'Chapter 4', url: '/c4');
        final manager = ChapterPreloadManager()
          ..initialize(chapterPages(ch1, 2));
        for (final ch in [ch2, ch3, ch4]) {
          await manager.preloadNextChapter(_model(chapterPages(ch, 2)), ch1);
        }

        final evicted = manager.evictOldChapters(ch3);

        expect(evicted.map((i) => manager.pages[i].chapter?.id).toSet(), {101});
        expect(manager.isChapterEvicted(ch1), isTrue);
        expect(manager.isChapterLoaded(ch2), isTrue);
        expect(manager.isChapterLoaded(ch4), isTrue);
      },
    );
  });
}
