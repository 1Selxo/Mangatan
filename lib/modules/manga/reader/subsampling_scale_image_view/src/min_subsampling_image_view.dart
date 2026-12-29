import 'package:mangayomi/services/reading_profiles.dart';

import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_page_states.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/modules/more/settings/reader/reader_screen.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/subsampling_scale_image_view.dart';

class MinSubsamplingImage extends ConsumerStatefulWidget {
  final UChapDataPreload data;
  final BoxFit fit;
  final Color? color;
  final BlendMode? colorBlendMode;
  final bool cropBorders;
  final bool isHorizontal;
  final Function(bool) failedToLoadImage;

  final Widget? Function(SubsamplingImageState)? loadStateChanged;
  final int rotation;
  final Function(double width, double height)? onImageLoaded;

  /// The key of the box [paintOverlay] paints in, to map its coordinates.
  final GlobalKey? overlayKey;

  /// Paints over the page, such as the OCR boxes.
  final PageOverlayPainter? paintOverlay;

  /// Repaints [paintOverlay] when it notifies.
  final Listenable? overlayRepaint;

  const MinSubsamplingImage({
    super.key,
    required this.data,
    required this.fit,
    this.color,
    this.colorBlendMode,
    required this.cropBorders,
    required this.isHorizontal,
    required this.failedToLoadImage,
    this.loadStateChanged,
    this.rotation = 0,
    this.onImageLoaded,
    this.overlayKey,
    this.paintOverlay,
    this.overlayRepaint,
  });

  @override
  ConsumerState<MinSubsamplingImage> createState() =>
      _MinSubsamplingImageState();
}

class _MinSubsamplingImageState extends ConsumerState<MinSubsamplingImage> {
  ui.Image? _uiImage;
  bool _isLoading = true;
  bool _hasError = false;
  ImageStreamListener? _streamListener;
  ImageStream? _imageStream;
  ImageChunkEvent? _loadingProgress;
  int _loadGeneration = 0;

  bool _isCurrent(int generation) => mounted && generation == _loadGeneration;

  /// Where the image shown lies in the whole original image, in its pixels:
  /// cropped borders or half of a page leave out part of it. Null while it
  /// is the whole image.
  Rect? _wholeImage;

  @override
  void initState() {
    super.initState();
    if (widget.data.decodedImage != null) {
      _uiImage = widget.data.decodedImage!.clone();
      _isLoading = false;
      _hasError = false;
    } else {
      _loadImage();
    }
  }

  @override
  void didUpdateWidget(MinSubsamplingImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool dataChanged = widget.data != oldWidget.data;
    if (dataChanged) {
      _loadGeneration++;
      _cleanStream();
      ffiImageDecoder.cancel(this);
      _uiImage?.dispose();
      _uiImage = null;
      _wholeImage = null;
      if (widget.data.decodedImage != null) {
        _uiImage = widget.data.decodedImage!.clone();
        _isLoading = false;
        _hasError = false;
        return;
      }
      _loadImage(refresh: false);
      return;
    }
    if (widget.cropBorders != oldWidget.cropBorders) {
      _loadImage(refresh: true, evictCache: false);
      return;
    }
    final bool imageLoaded =
        _uiImage == null && widget.data.decodedImage != null;
    if (imageLoaded) {
      _uiImage?.dispose();
      _uiImage = widget.data.decodedImage!.clone();
      _isLoading = false;
      _hasError = false;
      return;
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _cleanStream();
    ffiImageDecoder.cancel(this);
    _uiImage?.dispose();
    super.dispose();
  }

  void _cleanStream() {
    if (_streamListener != null && _imageStream != null) {
      _imageStream!.removeListener(_streamListener!);
    }
    _streamListener = null;
    _imageStream = null;
  }

  Future<void> _loadImage({
    bool refresh = false,
    bool evictCache = false,
  }) async {
    final generation = ++_loadGeneration;
    _cleanStream();
    ffiImageDecoder.cancel(this);

    if (evictCache) {
      widget.data.decodedImage?.dispose();
      widget.data.decodedImage = null;
      widget.data.resolvedFilePath = null;
      _uiImage?.dispose();
      _uiImage = null;
      try {
        final provider = widget.data.getImageProvider(ref, true);
        await provider.evict();
      } catch (_) {}
      if (!_isCurrent(generation)) return;
    } else if (refresh) {
      widget.data.decodedImage?.dispose();
      widget.data.decodedImage = null;
    }

    if (widget.data.decodedImage != null && !refresh && !evictCache) {
      _uiImage ??= widget.data.decodedImage!.clone();
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = false;
          _loadingProgress = null;
        });
        widget.failedToLoadImage(false);
      }
      return;
    }
    if (mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
        _loadingProgress = null;
      });
    }

    try {
      final path =
          widget.data.resolvedFilePath ?? await widget.data.getLocalFilePath;
      if (!_isCurrent(generation)) return;
      if (path != null) {
        widget.data.resolvedFilePath = path;
      }
      // A slice of a page is decoded on its own, from the file.
      if (path != null && (widget.cropBorders || widget.data.srcRect != null)) {
        await _loadFromPath(path, generation);
        return;
      }
      final provider = widget.data.getImageProvider(ref, true);
      _imageStream = provider.resolve(ImageConfiguration.empty);
      _streamListener = ImageStreamListener(
        (info, syncCall) async {
          try {
            if (!_isCurrent(generation)) return;
            _cleanStream();
            final cachedPath =
                widget.data.resolvedFilePath ??
                await widget.data.getLocalFilePath;
            if (!_isCurrent(generation)) return;
            if (cachedPath != null) {
              widget.data.resolvedFilePath = cachedPath;
            }
            if (cachedPath != null &&
                (widget.cropBorders || widget.data.srcRect != null)) {
              await _loadFromPath(cachedPath, generation);
              return;
            }
            widget.data.loadedWidth = info.image.width.toDouble();
            widget.data.loadedHeight = info.image.height.toDouble();
            widget.data.decodedImage?.dispose();
            widget.data.decodedImage = info.image.clone();
            final old = _uiImage;
            setState(() {
              _uiImage = info.image.clone();
              _wholeImage = null;
              _isLoading = false;
              _loadingProgress = null;
            });
            old?.dispose();
            widget.failedToLoadImage(false);
            widget.onImageLoaded?.call(
              info.image.width.toDouble(),
              info.image.height.toDouble(),
            );
          } catch (_) {
            _failLoad(generation);
          } finally {
            // The stream hands each listener an owned handle. Only the
            // clones held by the widget and its page should survive.
            info.dispose();
          }
        },
        onChunk: (ImageChunkEvent event) {
          if (_isCurrent(generation)) {
            setState(() {
              _loadingProgress = event;
            });
          }
        },
        onError: (err, stack) => _failLoad(generation),
      );
      _imageStream!.addListener(_streamListener!);
    } catch (_) {
      _failLoad(generation);
    }
  }

  void _failLoad(int generation) {
    if (!_isCurrent(generation)) return;
    _cleanStream();
    setState(() {
      _hasError = true;
      _isLoading = false;
      _loadingProgress = null;
    });
    widget.failedToLoadImage(true);
  }

  Future<void> _loadFromPath(String path, int generation) async {
    if (!_isCurrent(generation)) return;

    try {
      // A slice is a region of the whole image, so its borders are not
      // cropped: cropping needs the whole image to find them.
      final region = widget.data.srcRect;
      final cropBorders = widget.cropBorders && region == null;
      final dims = region != null
          ? [region.width.round(), region.height.round()]
          : await ffiImageDecoder.getImageDimensionsAsync(
              path,
              cropBorders: cropBorders,
              cancelToken: this,
            );

      if (!_isCurrent(generation)) return;
      if (dims == null || dims.length < 2 || dims[0] <= 0 || dims[1] <= 0) {
        _failLoad(generation);
        return;
      }

      final int croppedWidth = dims[0];
      final int croppedHeight = dims[1];
      final int left = region?.left.round() ?? 0;
      final int top = region?.top.round() ?? 0;

      // Width, height, then the crop's left and top and the whole size.
      final whole = region != null
          ? await ffiImageDecoder.getImageDimensionsAsync(
              path,
              cancelToken: this,
            )
          : dims;
      final wholeImage = whole != null && whole.length >= 6
          ? Rect.fromLTWH(
              -(left + whole[2]).toDouble(),
              -(top + whole[3]).toDouble(),
              whole[4].toDouble(),
              whole[5].toDouble(),
            )
          : null;

      if (!_isCurrent(generation)) return;

      final bool isRotated = widget.rotation == 90 || widget.rotation == 270;
      final double aspect = isRotated
          ? (croppedHeight / croppedWidth)
          : (croppedWidth / croppedHeight);
      double targetWidth;
      double targetHeight;

      if (widget.isHorizontal) {
        final screenHeight =
            MediaQuery.of(context).size.height -
            MediaQuery.of(context).padding.top -
            MediaQuery.of(context).padding.bottom;
        targetHeight = screenHeight;
        targetWidth = screenHeight * aspect;
      } else {
        final screenWidth = MediaQuery.of(context).size.width;
        targetWidth = screenWidth;
        targetHeight = screenWidth / aspect;
      }

      widget.data.loadedWidth = targetWidth;
      widget.data.loadedHeight = targetHeight;

      const int sampleSize = 1;

      final result = await ffiImageDecoder.decodeRegionAsync(
        DecodeParams(
          filePath: path,
          left: left,
          top: top,
          right: left + croppedWidth,
          bottom: top + croppedHeight,
          sampleSize: sampleSize,
          cropBorders: cropBorders,
        ),
        cancelToken: this,
      );

      if (!_isCurrent(generation)) {
        // Cancellation removes queued jobs. An already dispatched decode
        // can still return an allocated buffer after this page was replaced.
        final address = result?.pointerAddress;
        if (address != null) calloc.free(Pointer<Uint8>.fromAddress(address));
        return;
      }
      if (result == null ||
          result.pointerAddress == null ||
          result.error != null) {
        _failLoad(generation);
        return;
      }

      final decodedWidth = croppedWidth ~/ sampleSize;
      final decodedHeight = croppedHeight ~/ sampleSize;

      final pointer = Pointer<Uint8>.fromAddress(result.pointerAddress!);
      final bytes = pointer.asTypedList(decodedWidth * decodedHeight * 4);

      final Completer<ui.Image> completer = Completer<ui.Image>();
      try {
        ui.decodeImageFromPixels(
          bytes,
          decodedWidth,
          decodedHeight,
          ui.PixelFormat.rgba8888,
          (ui.Image img) {
            calloc.free(pointer);
            completer.complete(img);
          },
        );
      } catch (e) {
        calloc.free(pointer);
        rethrow;
      }

      final ui.Image img = await completer.future;

      if (_isCurrent(generation)) {
        widget.data.resolvedFilePath = path;
        widget.data.decodedImage?.dispose();
        widget.data.decodedImage = img.clone();
        final old = _uiImage;
        setState(() {
          _uiImage = img;
          _wholeImage = wholeImage;
          _isLoading = false;
          _hasError = false;
        });
        old?.dispose();
        widget.failedToLoadImage(false);
        widget.onImageLoaded?.call(
          croppedWidth.toDouble(),
          croppedHeight.toDouble(),
        );
      } else {
        img.dispose();
      }
    } catch (_) {
      _failLoad(generation);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_uiImage == null && widget.data.decodedImage != null) {
      _uiImage?.dispose();
      _uiImage = widget.data.decodedImage!.clone();
      _isLoading = false;
      _hasError = false;
    }

    final backgroundColor = ref.watch(backgroundColorStateProvider);
    final subsamplingState = SubsamplingImageState(
      loadState: _isLoading
          ? LoadState.loading
          : _hasError
          ? LoadState.failed
          : LoadState.completed,
      loadingProgress: _loadingProgress,
      reLoadCallback: () {
        widget.failedToLoadImage(false);
        _loadImage(refresh: true, evictCache: true);
      },
    );

    if (widget.loadStateChanged != null) {
      final customWidget = widget.loadStateChanged!(subsamplingState);
      if (customWidget != null) return customWidget;
    }

    final hasDimensions =
        widget.data.loadedHeight != null &&
        widget.data.loadedWidth != null &&
        widget.data.loadedWidth! > 0 &&
        widget.data.loadedHeight! > 0;

    final placeholderHeight = hasDimensions
        ? (widget.isHorizontal
              ? context.height(0.8)
              : MediaQuery.of(context).size.width *
                    (widget.data.loadedHeight! / widget.data.loadedWidth!))
        : context.height(0.8);
    final placeholderWidth = widget.isHorizontal
        ? (hasDimensions
              ? context.height(0.8) *
                    (widget.data.loadedWidth! / widget.data.loadedHeight!)
              : (widget.data.loadedWidth ?? context.width(0.8)))
        : double.infinity;

    if (_isLoading && _uiImage == null) {
      final double progress = _loadingProgress?.expectedTotalBytes != null
          ? _loadingProgress!.cumulativeBytesLoaded /
                _loadingProgress!.expectedTotalBytes!
          : 0;
      return Container(
        color: getBackgroundColor(backgroundColor),
        height: placeholderHeight,
        width: placeholderWidth,
        child: ReaderPageLoading(progress: progress),
      );
    }

    if (_hasError || _uiImage == null) {
      return Container(
        color: getBackgroundColor(backgroundColor),
        height: placeholderHeight,
        width: placeholderWidth,
        child: ReaderPageError(
          onRetry: () {
            widget.failedToLoadImage(false);
            _loadImage(refresh: true, evictCache: true);
          },
        ),
      );
    }

    final Widget rawImage = RawImage(
      image: _uiImage,
      fit: widget.fit,
      color: widget.color,
      colorBlendMode: widget.colorBlendMode,
      filterQuality:
          ReadingProfile.series(
            'manga',
            widget.data.chapter?.mangaId,
          ).get('upscale', false)
          ? FilterQuality.high
          : FilterQuality.medium,
    );

    if (widget.rotation != 0) {
      final quarterTurns = (widget.rotation ~/ 90) % 4;
      if (quarterTurns != 0) {
        return RotatedBox(quarterTurns: quarterTurns, child: rawImage);
      }
    }

    final paintOverlay = widget.paintOverlay;
    if (paintOverlay == null) return rawImage;
    return CustomPaint(
      key: widget.overlayKey,
      foregroundPainter: _PageOverlay(
        paintOverlay: paintOverlay,
        imageSize: Size(
          _uiImage!.width.toDouble(),
          _uiImage!.height.toDouble(),
        ),
        wholeImage: _wholeImage,
        fit: widget.fit,
        repaint: widget.overlayRepaint,
      ),
      child: rawImage,
    );
  }
}

/// Paints [paintOverlay] over an image drawn as [RawImage] draws it: fitted
/// by [fit] and centred.
class _PageOverlay extends CustomPainter {
  _PageOverlay({
    required this.paintOverlay,
    required this.imageSize,
    required this.wholeImage,
    required this.fit,
    super.repaint,
  });

  final PageOverlayPainter paintOverlay;
  final Size imageSize;
  final Rect? wholeImage;
  final BoxFit fit;

  @override
  void paint(Canvas canvas, Size size) {
    if (imageSize.isEmpty || size.isEmpty) return;
    final fitted = applyBoxFit(fit, imageSize, size);
    final shown = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    final scale = shown.width / fitted.source.width;
    final whole = wholeImage ?? Offset.zero & imageSize;
    final pageRect = Rect.fromLTWH(
      shown.left +
          (whole.left - (imageSize.width - fitted.source.width) / 2) * scale,
      shown.top +
          (whole.top - (imageSize.height - fitted.source.height) / 2) * scale,
      whole.width * scale,
      whole.height * scale,
    );
    paintOverlay(
      canvas,
      Offset.zero,
      pageRect,
      shown.intersect(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_PageOverlay old) =>
      old.paintOverlay != paintOverlay ||
      old.imageSize != imageSize ||
      old.wholeImage != wholeImage ||
      old.fit != fit;
}
