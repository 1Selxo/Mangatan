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
