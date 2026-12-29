import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/repositories/chapter_consolidation.dart';
import 'package:shiori/shiori.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/utils/utils.dart';

// Rows captured by History, Updates and detail views can outlive deletion,
// restore or consolidation. The reader opens by ID and needs a linked title.
({Manga title, int chapterId})? _readerEntry(Chapter snapshot) {
  final id = snapshot.id;
  if (id == null || id == Isar.autoIncrement || snapshot.mangaId == null) {
    return null;
  }
  final currentId = resolveChapterAlias(isar, id);
  final current = isar.chapters.getSync(currentId);
  if (current == null || current.mangaId != snapshot.mangaId) return null;
  final title = current.manga.value;
  if (title == null || title.id != current.mangaId) return null;
  return (title: title, chapterId: currentId);
}

String _readerRoute(ItemType type) => switch (type) {
  ItemType.manga => '/mangaReaderView',
  ItemType.anime => '/animePlayerView',
  ItemType.novel => '/novelReaderView',
};

Future<void> pushMangaReaderView({
  required BuildContext context,
  required Chapter chapter,
}) async {
  // Do not gate library reading on the Browse language visibility filter.
  // Prefer the source ID: a Mihon factory source's name follows its
  // preferences (Jellyfin's custom label), so an entry saved while the label
  // was not yet applied carries a name no installed source has any more.
  final entry = _readerEntry(chapter);
  if (entry == null) return;
  final manga = entry.title;
  final lang = manga.lang ?? '';
  final source = manga.source ?? '';
  final sourceExist =
      manga.isLocalArchive == true ||
      (manga.sourceId != null &&
          getSource(lang, source, manga.sourceId, installedOnly: true) !=
              null) ||
      (source.isNotEmpty &&
          isar.sources
              .filter()
              .langContains(lang, caseSensitive: false)
              .nameContains(source, caseSensitive: false)
              .idIsNotNull()
              .isAddedEqualTo(true)
              .isNotEmptySync());
  if (sourceExist) {
    await context.push(_readerRoute(manga.itemType), extra: entry.chapterId);
  } else {
    // Explain why an uninstalled extension cannot serve this series and
    // offer to migrate it to one that can.
    botToast(
      context.l10n.source_not_added,
      second: 6,
      tone: ShioriToastTone.warning,
      actions: [
        ShioriToastAction(
          context.l10n.migrate,
          () => context.push('/migrate', extra: manga),
        ),
      ],
    );
  }
}

void pushReplacementMangaReaderView({
  required BuildContext context,
  required Chapter chapter,
}) {
  final entry = _readerEntry(chapter);
  if (entry == null) return;
  context.pushReplacement(
    _readerRoute(entry.title.itemType),
    extra: entry.chapterId,
  );
}
