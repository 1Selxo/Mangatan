import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/services/mining/media_file_name.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:mangayomi/utils/share.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

bool _checkCoverSize(int bytes) {
  final length = bytes / (1024 * 1024);
  if (length < 5) return true;
  botToast(
    'Cover images must be smaller than 5 MB. This image is ${length.toStringAsFixed(2)} MB.',
  );
  return false;
}

extension Uint8ListExtensions on Uint8List {
  Uint8List? get getCoverImage => _checkCoverSize(lengthInBytes) ? this : null;
}

/// Shows the "use this as cover" confirmation.
/// Returns whether the user confirmed.
Future<bool> confirmUseAsMangaCover(BuildContext context) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (context) => ShioriDialog(
      title: context.l10n.use_this_as_cover_art,
      actions: [
        ShioriButton.quiet(
          label: context.l10n.cancel,
          onPressed: () => Navigator.pop(context, false),
        ),
        ShioriButton(
          label: context.l10n.ok,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return res ?? false;
}

/// Applies [bytes] as [manga]'s custom cover and saves it
Future<void> applyMangaCover(
  BuildContext context,
  Manga manga,
  Uint8List? bytes,
) async {
  final coverImage = bytes?.getCoverImage;
  if (coverImage == null) return;
  await mangaRepository.save(manga..customCoverImage = coverImage);
  if (context.mounted) botToast(context.l10n.cover_updated, second: 3);
}

/// Keep the title a single usable file name on both mobile and desktop.
String mangaCoverFileName(String? title) {
  var stem = sanitizeMediaFileName(title ?? '')
      .replaceAll(RegExp(r'[\x00-\x1f]'), '_')
      .replaceFirst(RegExp(r'[ .]+$'), '');
  if (stem.isEmpty) stem = 'cover';
  if (RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
    caseSensitive: false,
  ).hasMatch(stem)) {
    stem = '_$stem';
  }
  if (utf8.encode(stem).length > 240) {
    // At most four UTF-8 bytes per Unicode scalar, without splitting pairs.
    stem = String.fromCharCodes(stem.runes.take(60));
  }
  return '$stem.png';
}

Future<void> exportMangaCover(
  BuildContext context,
  ImageProvider image,
  String? title, {
  required bool share,
}) async {
  try {
    final bytes = await image.getBytes(context);
    if (!context.mounted) return;
    if (bytes == null) {
      botToast(context.l10n.image_loading_error);
      return;
    }
    final name = mangaCoverFileName(title);
    if (share) {
      final box = context.findRenderObject() as RenderBox?;
      await shareOrCopy(
        ShareParams(
          files: [XFile.fromData(bytes, name: name, mimeType: 'image/png')],
          fileNameOverrides: [name],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
        fallbackName: name,
      );
    } else {
      final directory = await StorageProvider().getGalleryDirectory();
      if (directory == null) throw const FileSystemException();
      await File(p.join(directory.path, name)).writeAsBytes(bytes, flush: true);
      if (context.mounted) botToast(context.l10n.cover_saved, second: 3);
    }
  } catch (error) {
    if (context.mounted) botToast(context.l10n.error_with_message('$error'));
  }
}

Future<void> pickMangaCover(BuildContext context, Manga manga) async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.image,
      linuxOptions: const LinuxOptions(lockParentWindow: true),
    );
    if (file == null || !context.mounted) return;
    final size = file.lengthSync();
    if (size != null && !_checkCoverSize(size)) return;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    await applyMangaCover(context, manga, bytes);
    if (context.mounted) Navigator.pop(context);
  } catch (error) {
    if (context.mounted) {
      botToast(context.l10n.error_reading_cover_image('$error'));
    }
  }
}
