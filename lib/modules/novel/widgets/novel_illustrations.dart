import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/utils/downloaded_page_file.dart';
import 'package:mangayomi/utils/share.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:mangayomi/services/download_manager/novel_images.dart';
export 'package:mangayomi/services/download_manager/novel_images.dart'
    show novelImageSource;
import 'package:material_ui/material_ui.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

/// A chapter may use relative URLs, a separate image host, or embedded data.
/// Only send source credentials to the extension's own origin.
ImageProvider? novelImageProvider(
  String src, {
  required Uri? chapter,
  required Uri? source,
  required Map<String, String> headers,
}) {
  try {
    final uri = chapter?.resolve(src) ?? Uri.tryParse(src);
    if (uri == null) return null;
    if (uri.scheme == 'data') {
      final data = uri.data;
      if (data == null || !data.mimeType.startsWith('image/')) return null;
      return MemoryImage(data.contentAsBytes());
    }
    if ((uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return NetworkImage(
      uri.toString(),
      headers: novelImageHeaders(uri, source, headers),
    );
  } on FormatException {
    return null;
  }
}

class NovelIllustrations {
  NovelIllustrations(String html, ImageProvider? Function(String) resolve) {
    for (final element in parse(html).querySelectorAll('body img')) {
      final key = novelImageSource(element);
      if (key == null || _images.containsKey(key)) continue;
      final image = resolve(key);
      if (image != null) _images[key] = image;
    }
  }

  final _images = <String, ImageProvider>{};

  bool get isNotEmpty => _images.isNotEmpty;

  void browse(BuildContext context) {
    final keys = _images.keys.toList(growable: false);
    if (keys.isEmpty) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(title: Text('Illustrations (${keys.length})')),
            body: SafeArea(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 200,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: .72,
                ),
                itemCount: keys.length,
                itemBuilder: (context, index) {
                  final key = keys[index];
                  return Material(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => open(context, key),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image(
                            image: ResizeImage.resizeIfNeeded(
                              400,
                              null,
                              _images[key]!,
                            ),
                            semanticLabel: 'Illustration ${index + 1}',
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                          PositionedDirectional(
                            bottom: 6,
                            end: 6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Text(
                                  '${index + 1}',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  void open(BuildContext context, String key) {
    final index = _images.keys.toList().indexOf(key);
    if (index < 0) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _Gallery(images: _images.values.toList(), initial: index),
      ),
    );
  }

  Widget inline(BuildContext context, dom.Element element) {
    final key = novelImageSource(element);
    final image = _images[key];
    if (image == null) return Text(element.attributes['alt'] ?? '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => open(context, key!),
        child: Image(
          image: image,
          fit: BoxFit.contain,
          frameBuilder: (context, child, frame, synchronous) => frame == null
              ? const SizedBox.square(
                  dimension: 48,
                  child: Icon(Icons.image_outlined),
                )
              : child,
          semanticLabel: element.attributes['alt'],
          errorBuilder: (context, error, trace) => Text(
            element.attributes['alt'] ?? context.l10n.image_loading_error,
          ),
        ),
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.images, required this.initial});
  final List<ImageProvider> images;
  final int initial;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  late final _controller = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _busy = false;

  // Keep original bytes for EPUB and offline images. For a remote image,
  // reuse the displayed frame and the provider's original request headers.
  Future<Uint8List> _bytes(ImageProvider provider) async {
    if (provider is MemoryImage) return provider.bytes;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final ready = Completer<ImageInfo>();
    final listener = ImageStreamListener(
      (info, _) {
        if (ready.isCompleted) {
          info.dispose();
        } else {
          ready.complete(info);
        }
      },
      onError: (error, stack) {
        if (!ready.isCompleted) ready.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    try {
      final frame = await ready.future.timeout(const Duration(seconds: 30));
      try {
        final bytes = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (bytes == null) throw const FormatException();
        return Uint8List.sublistView(bytes);
      } finally {
        frame.dispose();
      }
    } finally {
      stream.removeListener(listener);
    }
  }

  Future<void> _export({required bool share}) async {
    if (_busy) return;
    final index = _index;
    setState(() => _busy = true);
    try {
      final bytes = await _bytes(widget.images[index]);
      if (!mounted) return;
      final extension = detectImageExtension(bytes);
      final name =
          'Illustration-${index + 1}-${DateTime.now().millisecondsSinceEpoch}$extension';
      if (share) {
        final box = context.findRenderObject() as RenderBox;
        await shareOrCopy(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: name,
                mimeType: mimeTypeForImageExtension(extension),
              ),
            ],
            fileNameOverrides: [name],
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
          fallbackName: name,
        );
      } else {
        final directory = await StorageProvider().getGalleryDirectory();
        if (directory == null) throw const FileSystemException();
        await File(p.join(directory.path, name))
            .writeAsBytes(bytes, flush: true);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.l10n.picture_saved)));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              share
                  ? 'Could not share this illustration.'
                  : 'Could not save this illustration.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      leading: const CloseButton(),
      title: Text('${_index + 1} / ${widget.images.length}'),
      centerTitle: true,
      actions: [
        IconButton(
          tooltip: context.l10n.save,
          icon: const Icon(Icons.download_outlined),
          onPressed: _busy ? null : () => _export(share: false),
        ),
        IconButton(
          tooltip: context.l10n.share,
          icon: const Icon(Icons.share_outlined),
          onPressed: _busy ? null : () => _export(share: true),
        ),
      ],
    ),
    body: PhotoViewGallery.builder(
      pageController: _controller,
      itemCount: widget.images.length,
      onPageChanged: (index) => setState(() => _index = index),
      builder: (context, index) => PhotoViewGalleryPageOptions(
        imageProvider: widget.images[index],
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 4,
        errorBuilder: (context, error, trace) => Center(
          child: Text(
            context.l10n.image_loading_error,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    ),
  );
}
