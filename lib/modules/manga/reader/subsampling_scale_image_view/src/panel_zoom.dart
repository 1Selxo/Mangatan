part of 'subsampling_scale_image_view.dart';

extension _PanelZoom on _SubsamplingScaleImageViewState {
  Future<void> _focusTappedPanel(ui.Offset tap, int request) async {
    final data = widget.preloadData;
    final whole = _wholeImage;
    if (data == null || whole == null || whole.isEmpty) return;
    final point = CoordinateTransformer(
      scale: _scale,
      vTranslate: _vTranslate,
      rotation: widget.rotation,
      sWidth: _sWidth,
      sHeight: _sHeight,
    ).viewToSource(tap);
    final normalized = ui.Offset(
      (point.dx - whole.left) / whole.width,
      (point.dy - whole.top) / whole.height,
    );
    try {
      final bytes = await data.getImageBytes;
      if (bytes == null || !mounted || request != _tapRequest) return;
      final panels = await PanelDetectionService.instance.detect(bytes);
      if (!mounted ||
          !widget.isVisible ||
          request != _tapRequest ||
          widget.preloadData != data) {
        return;
      }
      final matches = panels
          .where(
            (p) =>
                p.kind == PanelDetectionKind.panel &&
                p.rect.contains(normalized),
          )
          .toList();
      if (matches.isEmpty) return;
      final rect = matches
          .reduce((a, b) => a.confidence > b.confidence ? a : b)
          .rect;
      final target = ui.Rect.fromLTWH(
        whole.left + rect.left * whole.width,
        whole.top + rect.top * whole.height,
        rect.width * whole.width,
        rect.height * whole.height,
      );
      if (target.isEmpty) return;
      final scale = min(
        _viewSize.width * .96 / target.width,
        _viewSize.height * .96 / target.height,
      ).clamp(_getMinScale(), _getMaxScale());
      _animateScaleAndCenter(
        scale,
        target.center,
        widget.doubleTapZoomDuration,
      );
    } catch (_) {
      /* Keep the ordinary tap zoom if the model is unavailable. */
    }
  }
}
