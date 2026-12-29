import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/widgets/in_library_badge.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/manga/detail/manga_detail_main.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/utils/cached_network.dart';
import 'package:mangayomi/services/kakuyomu_cover.dart';
import 'package:mangayomi/services/local_source_browser.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:mangayomi/modules/widgets/bottom_text_widget.dart';
import 'package:mangayomi/modules/widgets/cover_view_widget.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';

(ImageProvider?, bool) _browseCover(
  WidgetRef ref,
  Source source,
  Manga? saved,
  MManga? result, {
  Duration? maxAge,
}) {
  final bytes = saved?.customCoverImage;
  if (bytes != null && bytes.isNotEmpty) {
    return (
      MemoryImage(bytes is Uint8List ? bytes : Uint8List.fromList(bytes)),
      false,
    );
  }

  String? cover =
      [saved?.customCoverFromTracker, saved?.imageUrl, result?.imageUrl]
          .whereType<String>()
          .map((url) => url.trim())
          .where((url) => url.isNotEmpty)
          .firstOrNull;
  if (cover == null) {
    final id = kakuyomuCoverId(source, result?.link);
    if (id != null) cover = ref.watch(kakuyomuCoverProvider(id)).value;
    if (cover == null &&
        source.sourceCodeLanguage == SourceCodeLanguage.lnreader) {
      return (null, false);
    }
  }
  // Kakuyomu's fallback is a wide white title card. Cropping the card like
  // a printed cover cuts both ends off the text.
  final url = cover ?? '';
  final preview =
      url.startsWith('https://cdn-static.kakuyomu.jp/works/') &&
      url.contains('/ogimage.png');
  return (
    coverProvider(
      toImgUrl(url),
      headers: ref.watch(
        headersProvider(
          source: source.name!,
          lang: source.lang!,
          sourceId: source.id,
        ),
      ),
      cacheMaxAge: maxAge,
    ),
    preview,
  );
}

/// Some text-only catalogs, including Syosetu, publish no cover artwork.
/// Use the title while an optional cover is loading or unavailable.
class _NovelTitleCover extends StatelessWidget {
  const _NovelTitleCover(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final hue = (title.hashCode % 360).toDouble();
    Color tone(double lightness) =>
        HSLColor.fromAHSL(1, hue, 0.33, lightness).toColor();
    return LayoutBuilder(
      builder: (context, size) {
        final width = size.biggest.shortestSide;
        return Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [tone(0.34), tone(0.21)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: BorderDirectional(
              start: BorderSide(color: Colors.black26, width: width * 0.045),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: title.isEmpty
                    ? Alignment.center
                    : const Alignment(0, -0.68),
                child: Icon(
                  Icons.menu_book_outlined,
                  color: Colors.white70,
                  size: width * (title.isEmpty ? 0.5 : 0.16),
                ),
              ),
              if (title.isNotEmpty)
                FractionallySizedBox(
                  widthFactor: 0.82,
                  heightFactor: 0.49,
                  child: Center(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: (width * 0.1).clamp(11, 24),
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class MangaImageCardWidget extends ConsumerWidget {
  final Source source;
  final ItemType itemType;
  final bool isComfortableGrid;
  final MManga? getMangaDetail;
  final Manga? libraryManga;
  final bool autofocus;

  const MangaImageCardWidget({
    required this.source,
    super.key,
    required this.getMangaDetail,
    required this.isComfortableGrid,
    required this.itemType,
    this.libraryManga,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorite = libraryManga?.favorite == true;
    final (image, preview) = _browseCover(
      ref,
      source,
      libraryManga,
      getMangaDetail,
      maxAge: const Duration(days: 7),
    );
    return CoverViewWidget(
      autofocus: autofocus,
      placeholder: image == null
          ? _NovelTitleCover(getMangaDetail!.name!)
          : null,
      imageFit: preview ? BoxFit.contain : BoxFit.cover,
      imageBackground: preview ? Colors.white : null,
      bottomTextWidget: BottomTextWidget(
        maxLines: 2,
        text: getMangaDetail!.name!,
        isComfortableGrid: isComfortableGrid,
      ),
      isComfortableGrid: isComfortableGrid,
      image: image,
      onTap: () => _toMangaRdD(ref, context, false),
      onLongPress: () => _toMangaRdD(ref, context, true),
      onSecondaryTap: () => _toMangaRdD(ref, context, true),
      children: [
        Container(color: favorite ? inLibraryVeil : null),
        if (favorite)
          const PositionedDirectional(
            top: ShioriSpace.s4,
            start: ShioriSpace.s4,
            child: InLibraryBadge(),
          ),
        if (!isComfortableGrid && image != null)
          BottomTextWidget(
            isTorrent: source.isTorrent,
            text: getMangaDetail!.name!,
          ),
      ],
    );
  }

  Future<void> _toMangaRdD(WidgetRef ref, BuildContext context, bool favorite) {
    return pushToMangaReaderDetail(
      ref: ref,
      context: context,
      getManga: getMangaDetail!,
      lang: source.lang!,
      source: source.name!,
      itemType: itemType,
      addToFavourite: favorite,
      sourceId: source.id,
    );
  }
}

class MangaImageCardListTileWidget extends ConsumerWidget {
  final Source source;
  final ItemType itemType;
  final MManga? getMangaDetail;
  final Manga? libraryManga;

  const MangaImageCardListTileWidget({
    required this.source,
    super.key,
    required this.itemType,
    required this.getMangaDetail,
    this.libraryManga,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorite = libraryManga?.favorite == true;
    final (image, preview) = _browseCover(
      ref,
      source,
      libraryManga,
      getMangaDetail,
    );
    return Padding(
      padding: const EdgeInsets.all(ShioriSpace.s8),
      child: Material(
        borderRadius: BorderRadius.circular(ShioriShape.cover),
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => pushToMangaReaderDetail(
            ref: ref,
            context: context,
            getManga: getMangaDetail!,
            lang: source.lang!,
            source: source.name!,
            itemType: itemType,
            sourceId: source.id,
          ),
          onLongPress: () => pushToMangaReaderDetail(
            ref: ref,
            context: context,
            getManga: getMangaDetail!,
            lang: source.lang!,
            source: source.name!,
            itemType: itemType,
            addToFavourite: true,
            sourceId: source.id,
          ),
          onSecondaryTap: () => pushToMangaReaderDetail(
            ref: ref,
            context: context,
            getManga: getMangaDetail!,
            lang: source.lang!,
            source: source.name!,
            itemType: itemType,
            addToFavourite: true,
            sourceId: source.id,
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ShioriSpace.s12,
                ),
                child: Stack(
                  children: [
                    Material(
                      borderRadius: BorderRadius.circular(ShioriShape.cover),
                      color: preview ? Colors.white : Colors.transparent,
                      clipBehavior: Clip.antiAlias,
                      child: image == null
                          ? const SizedBox(
                              height: 55,
                              width: 40,
                              child: _NovelTitleCover(''),
                            )
                          : Image(
                              height: 55,
                              width: 40,
                              fit: preview ? BoxFit.contain : BoxFit.cover,
                              image: image,
                            ),
                    ),
                    Container(
                      height: 55,
                      width: 40,
                      color: favorite ? inLibraryVeil : null,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  getMangaDetail!.name!,
                  maxLines: 2,
                  style: TextStyle(
                    overflow: TextOverflow.ellipsis,
                    color: context.textColor,
                  ),
                ),
              ),
              if (favorite)
                const Padding(
                  padding: EdgeInsets.all(ShioriSpace.s8),
                  child: InLibraryBadge(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> pushToMangaReaderDetail({
  MManga? getManga,
  required WidgetRef ref,
  required String lang,
  required BuildContext context,
  required String source,
  required int? sourceId,
  int? archiveId,
  Manga? mangaM,
  ItemType? itemType,
  bool useMaterialRoute = false,
  bool addToFavourite = false,
}) async {
  int? mangaId;
  Manga? local;
  if (archiveId != null) {
    mangaId = archiveId;
  } else if (mangaM?.id != null) {
    // A library entry is already a stored row. Re-resolving it by title would
    // open another row with the same name, such as a different series' season
    // that is also called "Season 1" on the same source.
    mangaId = (await mangaRepository.findByIdAsync(mangaM!.id!))?.id;
  } else if (source == "local" && lang.isEmpty && getManga != null) {
    local = await resolveLocalSourceEntry(
      isar,
      getManga,
      itemType ?? ItemType.manga,
    );
    if (local == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.files_missing)));
      }
      return;
    }
    mangaId = local.id;
  }

  if (mangaId == null) {
    final manga =
        mangaM ??
        Manga(
          imageUrl: getManga!.imageUrl,
          name: getManga.name!.trim(),
          genre: getManga.genre?.map((e) => e.toString()).toList() ?? [],
          author: getManga.author ?? "",
          status: getManga.status ?? Status.unknown,
          description: getManga.description ?? "",
          link: getManga.link,
          source: source,
          lang: lang,
          lastUpdate: 0,
          itemType: itemType ?? ItemType.manga,
          artist: getManga.artist ?? '',
          sourceId: sourceId,
        );
    mangaId = await resolveBrowsedMangaId(manga, lang, sourceId);
  }

  final mang = local ?? await mangaRepository.findByIdAsync(mangaId);
  if (mang == null) return;
  if (local == null &&
      mang.sourceId == null &&
      !(mang.isLocalArchive ?? false)) {
    await mangaRepository.save(mang..sourceId = sourceId);
  }
  final settings = await settingsRepository.currentAsync;
  final exists =
      settings!.sortChapterList?.any((e) => e.mangaId == mangaId) ?? false;
  if (!exists) {
    await settingsRepository.update(
      (s) => s
        ..sortChapterList = [
          ...(settings.sortChapterList ?? []),
          SortChapter()..mangaId = mangaId,
        ]
        ..chapterFilterBookmarkedList = [
          ...(settings.chapterFilterBookmarkedList ?? []),
          ChapterFilterBookmarked()..mangaId = mangaId,
        ]
        ..chapterFilterDownloadedList = [
          ...(settings.chapterFilterDownloadedList ?? []),
          ChapterFilterDownloaded()..mangaId = mangaId,
        ]
        ..chapterFilterUnreadList = [
          ...(settings.chapterFilterUnreadList ?? []),
          ChapterFilterUnread()..mangaId = mangaId,
        ],
    );
  }
  if (!addToFavourite) {
    if (context.mounted) {
      if (useMaterialRoute) {
        await Navigator.push(
          context,
          createRoute(page: MangaReaderDetail(mangaId: mangaId)),
        );
      } else {
        await context.push('/manga-reader/detail', extra: mangaId);
      }
    }
  } else {
    final id = mangaId;
    await dbWriteQueue.run(
      () => isar.writeTxn(() async {
        final getManga = await isar.mangas.get(id);
        if (getManga == null) return;
        await isar.mangas.put(
          getManga..updateFavorite(!(getManga.favorite ?? false)),
        );
      }),
    );
  }
}

/// Finds the stored entry for a browsed title, saving [manga] when there is
/// none, and returns its ID.
@visibleForTesting
Future<int> resolveBrowsedMangaId(
  Manga manga,
  String lang,
  int? sourceId,
) async {
  // Also match by source ID: a Mihon factory source's name follows its
  // preferences (Jellyfin's custom label), and a name change must not
  // save the same title a second time.
  QueryBuilder<Manga, Manga, QAfterFilterCondition> sameEntry() => isar.mangas
      .filter()
      .itemTypeEqualTo(manga.itemType)
      .langEqualTo(lang)
      .titleMatchesSourceIdentity(manga.sourceTitle ?? manga.name)
      .group(
        (q) => sourceId == null
            ? q.sourceEqualTo(manga.source)
            : q.sourceEqualTo(manga.source).or().sourceIdEqualTo(sourceId),
      );
  // The title alone is not an identity: Jellyfin names every season
  // "Season 1", "Season 2", and so on. A stored row with a different source
  // URL is a different entry, while a row without a URL still matches by
  // title as before.
  final link = manga.link?.trim() ?? '';
  bool sameLink(Manga stored) {
    final storedLink = stored.link?.trim() ?? '';
    return link.isEmpty || storedLink.isEmpty || storedLink == link;
  }

  final foundMangas = (await sameEntry().findAll()).where(sameLink).toList()
    ..sort((left, right) {
      final leftExact = link.isNotEmpty && left.link?.trim() == link;
      final rightExact = link.isNotEmpty && right.link?.trim() == link;
      if (leftExact != rightExact) return leftExact ? -1 : 1;
      return (left.id ?? 0).compareTo(right.id ?? 0);
    });
  Manga? matchedManga;
  for (final foundManga in foundMangas) {
    if (foundManga.sourceId == null || foundManga.sourceId == sourceId) {
      matchedManga = foundManga;
      break;
    }
  }
  if (matchedManga == null) {
    await mangaRepository.save(manga);
    matchedManga = manga;
  }
  return matchedManga.id!;
}
