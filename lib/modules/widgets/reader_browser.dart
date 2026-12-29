import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

typedef ReaderHandler = dynamic Function(List<dynamic> arguments);

/// Shared script evaluation and named messages for books and Hoshi popups.
class ReaderBrowser {
  ReaderBrowser(this._evaluate, this._listen);
  final Future<dynamic> Function(String) _evaluate;
  final void Function(String, ReaderHandler) _listen;

  Future<dynamic> evaluateJavascript({required String source}) =>
      _evaluate(source);

  void addJavaScriptHandler({
    required String handlerName,
    required ReaderHandler callback,
  }) => _listen(handlerName, callback);
}

/// WebKitGTK is already part of Mangatan's Linux install. Keeping the web
/// content inside a texture lets Flutter draw menus and popups above it.
class LinuxReaderView extends StatefulWidget {
  // WebKitGTK needs a matching mouse release to reset its pressed state.
  // A release alone still fires a click, even outside the surface. Translate
  // the cancellation coordinate back before the document handles the event.
  static const pointerCancellationScript = r'''
(() => {
  let pressed;
  window.addEventListener('pointerdown', e => { pressed = e.target; }, true);
  for (const type of ['pointerup', 'mouseup', 'click', 'auxclick']) {
    window.addEventListener(type, e => {
      const target = pressed;
      if (type === 'pointerup') pressed = null;
      if (e.clientX !== -1 || e.clientY !== -1) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (type === 'pointerup') {
        (target?.isConnected ? target : document).dispatchEvent(
          new PointerEvent('pointercancel', {
            bubbles: true, pointerId: e.pointerId, pointerType: e.pointerType
          })
        );
      }
    }, true);
  }
})();
''';

  const LinuxReaderView({
    super.key,
    required Uri this.uri,
    required this.onCreated,
    required this.onFailure,
  }) : popupHtml = null;

  const LinuxReaderView.popup({
    super.key,
    required String this.popupHtml,
    required this.onCreated,
    required this.onFailure,
  }) : uri = null;

  final Uri? uri;
  final String? popupHtml;
  final ValueChanged<ReaderBrowser> onCreated;
  final ValueChanged<String> onFailure;

  @override
  State<LinuxReaderView> createState() => _LinuxReaderViewState();
}

class _LinuxReaderViewState extends State<LinuxReaderView> {
  static const _factory = MethodChannel('mangatan/novel');
  final _handlers = <String, ReaderHandler>{};
  MethodChannel? _channel;
  int? _texture;
  Size? _size;
  ({int id, int button})? _press;
  Timer? _loadTimeout;

  Future<void> _create(Size size) async {
    try {
      final id = await _factory.invokeMethod<int>('create', [
        widget.uri?.toString() ?? 'about:blank',
        size.width.round(),
        size.height.round(),
      ]);
      if (id == null) throw StateError('WebKitGTK could not create a surface.');
      final channel = MethodChannel('mangatan/novel/$id');
      if (!mounted) {
        await channel.invokeMethod<void>('dispose');
        return;
      }
      _channel = channel;
      channel.setMethodCallHandler((call) async {
        if (!mounted) return null;
        if (call.method == 'failed') {
          widget.onFailure('The WebKitGTK reader stopped.');
          return null;
        }
        final message = jsonDecode(call.arguments as String) as List;
        final name = message.first as String;
        final popup = widget.popupHtml != null;
        if (name == (popup ? 'popupReady' : 'readerReady')) {
          _loadTimeout?.cancel();
        }
        if (popup) {
          final result = await _handlers[name]?.call(message.sublist(1));
          return jsonEncode(result);
        }
        // The Flutter keyboard handler owns this offscreen surface.
        if (name != 'readerKeyboardFocus') {
          _handlers[name]?.call(message.sublist(1));
        }
      });
      widget.onCreated(
        ReaderBrowser(_eval, (key, handler) => _handlers[key] = handler),
      );
      setState(() => _texture = id);
      _loadTimeout = Timer(
        Duration(seconds: widget.popupHtml == null ? 20 : 5),
        () {
          if (mounted) widget.onFailure('WebKitGTK did not finish loading.');
        },
      );
      if (size != _size) _resize(_size!);
      await channel.invokeMethod<void>('load', widget.popupHtml);
    } catch (error) {
      if (mounted) widget.onFailure(error.toString());
    }
  }

  Future<dynamic> _eval(String source) async {
    final result = await _channel?.invokeMethod<String>('eval', source);
    return result == null ? null : jsonDecode(result);
  }

  void _resize(Size size) {
    _channel?.invokeMethod<void>('resize', [
      size.width.round(),
      size.height.round(),
    ]);
  }

  void _pointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      if (_press != null) return;
      final button = switch (event.buttons) {
        kPrimaryButton => 1,
        kMiddleMouseButton => 2,
        _ => 0,
      };
      if (button == 0) return;
      _press = (id: event.pointer, button: button);
    }
    final press = _press;
    if (press == null || event.pointer != press.id) return;
    final p = event is PointerCancelEvent
        ? const Offset(-1, -1)
        : event.localPosition;
    final kind = event is PointerDownEvent
        ? 1
        : event is PointerMoveEvent
        ? 0
        : 2;
    _channel?.invokeMethod<void>('pointer', [kind, p.dx, p.dy, press.button]);
    if (kind == 2) _press = null;
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    _channel?.setMethodCallHandler(null);
    _channel?.invokeMethod<void>('dispose');
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      if (size != _size) {
        final initial = _size == null;
        _size = size;
        if (initial) {
          unawaited(_create(size));
        } else {
          _resize(size);
        }
      }
      final texture = _texture;
      if (texture == null) return const SizedBox.expand();
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointer,
        onPointerMove: _pointer,
        onPointerUp: _pointer,
        onPointerCancel: _pointer,
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && widget.popupHtml == null) {
            final d = event.scrollDelta;
            unawaited(
              _eval(
                "document.dispatchEvent(new WheelEvent('wheel',{deltaX:${d.dx},deltaY:${d.dy},cancelable:true}));",
              ),
            );
          }
        },
        child: Texture(textureId: texture),
      );
    },
  );
}
