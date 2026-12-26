import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/src/ffi_image_decoder.dart';

void main() {
  late FfiImageDecoder decoder;
  late List<String> dispatched;
  void Function()? beforeFirstReply;

  setUp(() {
    final worker = ReceivePort();
    decoder = FfiImageDecoder.withWorker(worker.sendPort);
    dispatched = [];
    beforeFirstReply = null;
    worker.listen((message) {
      if (message == 'dispose') return;
      dispatched.add(message['params']['filePath'] as String);
      if (dispatched.length == 1) beforeFirstReply?.call();
      (message['responsePort'] as SendPort).send(<String, dynamic>{
        'success': true,
        'width': 4096,
        'height': 4096,
      });
    });
    addTearDown(() async {
      await decoder.stop();
      worker.close();
    });
  });

  Future<DecodeResult?> tile(
    String path, {
    int sample = 1,
    bool background = false,
    Object? token,
  }) => decoder.decodeRegionAsync(
    DecodeParams(
      filePath: path,
      left: 0,
      top: 0,
      right: 4096,
      bottom: 4096,
      sampleSize: sample,
    ),
    background: background,
    cancelToken: token,
  );

  // All three slots are in use before the first reply reaches the decoder.
  List<Future<DecodeResult?>> fillSlots() => [
    for (var i = 1; i <= 3; i++) tile('active $i'),
  ];

  test('queued page work precedes background colour sampling', () async {
    await Future.wait([
      ...fillSlots(),
      tile('older detail'),
      decoder.getImageDimensionsAsync('background size', background: true),
      tile('base', sample: 4),
      decoder.getImageDimensionsAsync('page size'),
      tile('background sample', sample: 16, background: true),
      tile('newer detail'),
      tile('overview', sample: 2048),
    ]);

    expect(dispatched, [
      'active 1',
      'active 2',
      'active 3',
      'page size',
      'overview',
      'base',
      'newer detail',
      'older detail',
      'background size',
      'background sample',
    ]);
  });

  test(
    'cancelling queued work preserves the order of remaining jobs',
    () async {
      final token = Object();
      beforeFirstReply = () => decoder.cancel(token);
      final active = fillSlots();
      final dimensions = decoder.getImageDimensionsAsync(
        'skip',
        cancelToken: token,
      );
      final detail = tile('skip', token: token);
      await Future.wait([...active, tile('detail'), tile('base', sample: 2)]);

      expect(await dimensions, isNull);
      expect((await detail)?.error, 'Cancelled');
      expect(dispatched, [
        'active 1',
        'active 2',
        'active 3',
        'base',
        'detail',
      ]);
    },
  );
}
