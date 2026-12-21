import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/isolate_service.dart';
import 'package:mangayomi/services/sync/chimahon_novel_materializer.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolve the plugin's link only on demand. Some links are short-lived and
/// some plugins make another request to select an edition.
Future<void> downloadLnReaderEpub(Manga manga, Source source) async {
  final download = await getIsolateService.get<LNReaderEpubDownload>(
    source: source,
    serviceType: 'getEpubDownload',
    url: manga.link!,
  );
  final root = await getApplicationSupportDirectory();
  await importLnReaderEpub(
    manga: manga,
    download: download,
    client: MClient.init(
      useDefaultUserAgent: true,
      reqcopyWith: {'verifyCertificates': true},
    ),
    directory: Directory(p.join(root.path, 'lnreader-books')),
    cache: epubDocumentCache,
  );
}

Future<void> importLnReaderEpub({
  required Manga manga,
  required LNReaderEpubDownload download,
  required http.Client client,
  required Directory directory,
  required EpubDocumentCache cache,
}) async {
  final id = manga.id!;
  await directory.create(recursive: true);
  final file = File(
    p.join(directory.path, '$id-${DateTime.now().microsecondsSinceEpoch}.epub'),
  );
  await file.create(exclusive: true);
  try {
    await _downloadBook(client, download, file);
    // Validate with the reader itself and reuse the parsed document on open.
    final book = (await cache.load(file.path)).book;
    final chapters = epubShortcutChapters(
      book: book,
      manga: manga,
      mangaId: id,
      archivePath: file.path,
    );
    // The parent remains an online novel. Order its local shortcuts by TOC
    // and keep internal XHTML paths out of remote chapter matching and sync.
    for (final (index, chapter) in chapters.indexed) {
      chapter
        ..url = ''
        ..chapterNumber = (index + 1).toDouble();
    }
    await dbWriteQueue.run(
      () => isar.writeTxn(() async {
        // Another view could have imported the book or migrated the source
        // while the network request was running.
        final current = await isar.mangas.get(id);
        if (current == null ||
            current.itemType != ItemType.novel ||
            current.sourceId != manga.sourceId ||
            current.source != manga.source ||
            current.lang != manga.lang ||
            current.link != manga.link ||
            await isar.chapters.filter().mangaIdEqualTo(id).isNotEmpty()) {
          throw StateError('The novel changed during the download.');
        }
        final progress = const ChimahonNovelMaterializer()
            .progressForImportedEpub(
              progresses: await isar.epubBookProgress
                  .filter()
                  .mangaIdEqualTo(id)
                  .findAll(),
              mangaId: id,
              archivePath: file.path,
              title: book.name,
              author: book.author,
              lang: book.language,
            );
        current.hasLocalChapterOverlay = true;
        if ((current.description ?? '').isEmpty && book.summary != null) {
          current.description = book.summary;
        }
        await isar.mangas.put(current);
        await isar.chapters.putAll(chapters);
        await current.chapters.update(link: chapters);
        await isar.epubBookProgress.put(progress);
      }),
    );
  } catch (_) {
    await file.delete();
    rethrow;
  }
}

Future<void> _downloadBook(
  http.Client client,
  LNReaderEpubDownload download,
  File file,
) async {
  const timeout = Duration(seconds: 30);
  final request = http.Request('GET', download.url)
    ..headers.addAll(download.headers);
  final response = await client.send(request).timeout(timeout);
  if (response.statusCode != HttpStatus.ok) {
    await response.stream.listen(null).cancel();
    throw LNReaderHttpException(download.url, response.statusCode);
  }
  final sink = file.openWrite();
  try {
    await sink.addStream(response.stream.timeout(timeout));
  } finally {
    await sink.close();
  }
  // Download endpoints may return a login page or fall back to another
  // format. Check the ZIP signature before invoking the native EPUB parser.
  final signature = await http.ByteStream(file.openRead(0, 4)).toBytes();
  if (String.fromCharCodes(signature) != 'PK\x03\x04') {
    throw const FormatException('The download is not an EPUB file.');
  }
}
