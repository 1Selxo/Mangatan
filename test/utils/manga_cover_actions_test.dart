import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:mangayomi/utils/manga_cover_actions.dart';

class _Frames extends ImageStreamCompleter {
  bool get attached => hasListeners;

  void fail() => reportError(exception: const FormatException('Invalid image'));

  void emit(ui.Image image) => setImage(ImageInfo(image: image));
}

class _Cover extends ImageProvider<_Cover> {
  final frames = _Frames();

  @override
  Future<_Cover> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  void resolveStreamForKey(
    ImageConfiguration configuration,
    ImageStream stream,
    _Cover key,
    ImageErrorListener handleError,
  ) => stream.setCompleter(frames);
}

void main() {
  test(
    'gallery names preserve Japanese titles and fit in one path component',
    () {
      expect(mangaCoverFileName('小説/挿絵: 1'), '小説_挿絵_ 1.png');
      expect(mangaCoverFileName(r'..\comic'), '.._comic.png');
      expect(mangaCoverFileName(null), 'cover.png');
      expect(mangaCoverFileName('..'), 'cover.png');
      expect(mangaCoverFileName('con'), '_con.png');
      final longName = mangaCoverFileName('𠮷' * 100);
      expect(longName, isNot(contains('\uFFFD')));
      expect(utf8.encode(longName).length, lessThanOrEqualTo(255));
    },
  );

  Future<BuildContext> contextFor(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    return tester.element(find.byType(SizedBox));
  }

  testWidgets('cover decode failure completes and releases the stream', (
    tester,
  ) async {
    final context = await contextFor(tester);
    final image = _Cover();
    final bytes = image.getBytes(context);
    expect(image.frames.attached, isTrue);
    image.frames.fail();
    await tester.pump();
    expect(await bytes, isNull);
    expect(image.frames.attached, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unresponsive load detaches after its deadline', (
    tester,
  ) async {
    final context = await contextFor(tester);
    final image = _Cover();
    final bytes = image.getBytes(context);
    expect(image.frames.attached, isTrue);
    await tester.pump(const Duration(seconds: 31));
    expect(await bytes, isNull);
    expect(image.frames.attached, isFalse);
  });

  testWidgets('only the first frame is encoded and all image handles close', (
    tester,
  ) async {
    final context = await contextFor(tester);
    final image = _Cover();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff112233), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final first = picture.toImageSync(1, 1);
    final second = picture.toImageSync(2, 2);
    picture.dispose();
    final bytes = await tester.runAsync(() {
      final result = image.getBytes(
        context,
        format: ui.ImageByteFormat.rawRgba,
      );
      image.frames.emit(first);
      image.frames.emit(second);
      return result;
    });
    expect(bytes, [0x11, 0x22, 0x33, 0xff]);
    expect(image.frames.attached, isFalse);
    expect(first.debugGetOpenHandleStackTraces(), isEmpty);
    expect(second.debugGetOpenHandleStackTraces(), isEmpty);
  });
}
