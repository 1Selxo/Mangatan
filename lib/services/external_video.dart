import 'dart:io';

import 'package:flutter/services.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:path/path.dart' as p;

const videoFileExtensions = {
  '.mp4',
  '.mkv',
  '.webm',
  '.mov',
  '.m4v',
  '.avi',
  '.flv',
  '.wmv',
  '.mpeg',
  '.mpg',
  '.ts',
  '.m2ts',
  '.ogv',
  '.3gp',
  '.3g2',
  '.vob',
};

const videoMimeTypes = {
  'video/mp4',
  'video/x-matroska',
  'video/webm',
  'video/quicktime',
  'video/x-m4v',
  'video/vnd.avi',
  'video/x-msvideo',
  'video/x-flv',
  'video/x-ms-wmv',
  'video/mpeg',
  'video/mp2t',
  'video/ogg',
  'video/3gpp',
  'video/3gpp2',
};

const videoFileChannel = MethodChannel('mangatan/open_video');

/// A shell path is not a URL. In particular, '#' and '%' in a filename
/// must survive the round trip, and a drive letter is not a scheme.
Uri? desktopVideoArgument(String argument, TargetPlatform platform) {
  final windows = platform == TargetPlatform.windows;
  if (!windows &&
      platform != TargetPlatform.linux &&
      platform != TargetPlatform.macOS) {
    return null;
  }
  try {
    final path = windows ? p.windows : p.posix;
    final uri = path.isAbsolute(argument)
        ? Uri.file(argument, windows: windows)
        : Uri.tryParse(argument);
    return uri != null && isVideoDocument(uri, platform) ? uri : null;
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
}

bool isVideoDocument(Uri uri, TargetPlatform platform) {
  if (uri.scheme == 'content') {
    // Android providers may supply an ID without any filename or extension.
    return platform == TargetPlatform.android && uri.host.isNotEmpty;
  }
  if (uri.scheme != 'file' ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort) {
    return false;
  }
  final windows = platform == TargetPlatform.windows;
  if (!windows && uri.host.isNotEmpty) return false;
  try {
    final file = uri.toFilePath(windows: windows);
    final path = windows ? p.windows : p.posix;
    return !file.contains('\x00') &&
        path.isAbsolute(file) &&
        videoFileExtensions.contains(path.extension(file).toLowerCase());
  } on UnsupportedError {
    return false;
  } on FormatException {
    return false;
  }
}

/// One playback session. Neither the file nor a temporary document-provider
/// grant belongs in the library, history, cloud sync or backups.
class ExternalVideo {
  ExternalVideo._(this.resource, this.name, [this._accessToken]);

  final String resource;
  final String name;
  String? _accessToken;

  static Future<ExternalVideo?> open(
    Uri uri, {
    required TargetPlatform platform,
  }) async {
    if (!isVideoDocument(uri, platform)) return null;
    if (uri.scheme == 'content') {
      final info = await videoFileChannel.invokeMapMethod<String, String?>(
        'describe',
      );
      // Dart normalizes URI escaping and lowercases authorities. Use the
      // provider's exact URI for playback, and ignore stale intents.
      final original = info?['uri'];
      if (info == null || original == null || Uri.tryParse(original) != uri) {
        return null;
      }
      final type = info['type']?.toLowerCase();
      final name = info['name'] ?? '';
      if (!(type?.startsWith('video/') ?? false) &&
          type != 'application/x-matroska' &&
          !videoFileExtensions.contains(p.extension(name).toLowerCase())) {
        return null;
      }
      return ExternalVideo._(original, name.isEmpty ? 'Video' : name);
    }
    final windows = platform == TargetPlatform.windows;
    final path = uri.toFilePath(windows: windows);
    final token = platform == TargetPlatform.iOS
        ? await videoFileChannel.invokeMethod<String>('acquire', path)
        : null;
    final video = ExternalVideo._(
      path,
      (windows ? p.windows : p.posix).basename(path),
      token,
    );
    if (!await File(path).exists()) {
      await video.close();
      throw const FileSystemException('Video file is unavailable');
    }
    return video;
  }

  Chapter createEpisode() {
    final series = Manga(
      id: null,
      source: 'archive',
      author: '',
      artist: '',
      genre: const [],
      imageUrl: null,
      lang: '',
      link: '',
      name: p.basenameWithoutExtension(name),
      status: Status.unknown,
      description: '',
      sourceId: null,
      itemType: ItemType.anime,
      isLocalArchive: true,
    );
    return Chapter(id: null, mangaId: null, name: name, archivePath: resource)
      ..manga.value = series;
  }

  Future<void> close() async {
    final token = _accessToken;
    _accessToken = null;
    if (token != null) {
      await videoFileChannel.invokeMethod<void>('release', token);
    }
  }
}
