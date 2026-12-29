import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/services/download_manager/download_isolate_pool.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/download.dart';
import 'package:path/path.dart' as p;

void fakeWorker(SendPort mainPort) {
  final port = ReceivePort();
  mainPort.send(port.sendPort);
  port.listen((dynamic task) {
    final reply = task.replyPort as SendPort;
    reply.send(DownloadProgress(0, 100, ItemType.anime));
    if (task.taskId != 'blocked') reply.send(DownloadComplete());
  });
}

void brokenWorker(SendPort mainPort) =>
    throw StateError('Test startup failure');

void main() {
  group('manga page downloads', () {
    late Directory directory;
    late ReceivePort port;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('manga-page-');
      port = ReceivePort();
      addTearDown(port.close);
      addTearDown(() => directory.delete(recursive: true));
    });

    Future<void> download(MockClient client) {
      addTearDown(client.close);
      return downloadFile(
        PageUrl(
          'https://example.com/page',
          fileName: p.join(directory.path, '001'),
        ),
        client,
        ItemType.manga,
        port.sendPort,
      );
    }

    test('empty and error responses never become cached pages', () async {
      const errors = [
        '',
        '  <!DOCTYPE html><html>Unavailable</html>',
        '{"error":"unavailable"}',
      ];
      var attempts = 0;
      final client = MockClient(
        (_) async => http.Response(
          errors[attempts++],
          200,
          headers: {'content-type': 'image/jpeg'},
        ),
      );
      await expectLater(
        download(client),
        throwsA(isA<DownloadPoolException>()),
      );
      expect(attempts, errors.length);
      expect(await directory.list().toList(), isEmpty);
    });

    test(
      'a short page is retried and only a complete image is published',
      () async {
        final partial = File(p.join(directory.path, '001.part'));
        await partial.writeAsString('interrupted write');
        final image = MockClient.pngResponse().bodyBytes;
        var attempts = 0;
        final client = MockClient(
          (_) async => http.Response.bytes(
            ++attempts == 1 ? image.sublist(0, 12) : image,
            200,
            headers: {
              'content-type': 'text/html',
              'content-length': '${image.length}',
            },
          ),
        );
        await download(client);
        expect(attempts, 2);
        expect(await partial.exists(), isFalse);
        expect(
          await File(p.join(directory.path, '001.png')).readAsBytes(),
          image,
        );
      },
    );
  });

  group('on-demand download workers', () {
    Future<void> submit(
      DownloadIsolatePool pool,
      String id,
      Completer<void> started,
      Completer<Object?> finished,
    ) => pool.submitFileDownload(
      taskId: id,
      pageUrls: [],
      concurrentDownloads: 1,
      itemType: ItemType.manga,
      onProgress: (_) {
        if (!started.isCompleted) started.complete();
      },
      onComplete: () => finished.complete(null),
      onError: finished.complete,
    );

    test('a second worker starts only when another task needs it', () async {
      final pool = DownloadIsolatePool.forTesting(
        poolSize: 6,
        workerEntryPoint: fakeWorker,
      );
      addTearDown(pool.dispose);
      expect(pool.workerCount, 0);
      expect(pool.activeWorkers, 0);
      final started = Completer<void>();
      final cancelled = Completer<Object?>();
      await submit(pool, 'blocked', started, cancelled);
      await started.future;
      expect(pool.workerCount, 1);
      expect(pool.activeWorkers, 1);

      final finished = Completer<Object?>();
      await submit(pool, 'another', Completer(), finished);
      expect(await finished.future, isNull);
      expect(pool.workerCount, 2);

      pool.cancelTask('blocked');
      expect(await cancelled.future, isA<Exception>());
      final next = Completer<Object?>();
      await submit(pool, 'reuse', Completer(), next);
      expect(await next.future, isNull);
      expect(pool.workerCount, 1);
      expect(pool.activeWorkers, 0);
    });

    test('a duplicate waits without blocking unrelated chapters', () async {
      final pool = DownloadIsolatePool.forTesting(
        poolSize: 2,
        workerEntryPoint: fakeWorker,
      );
      addTearDown(pool.dispose);
      final active = Completer<Object?>();
      final duplicate = Completer<Object?>();
      final other = Completer<Object?>();
      final started = Completer<void>();
      final queued = Completer<void>();
      await submit(pool, 'blocked', started, active);
      await started.future;
      await submit(pool, 'blocked', queued, duplicate);
      await submit(pool, 'other', Completer(), other);
      expect(await other.future, isNull);
      expect(queued.isCompleted, isFalse);
      expect(pool.pendingTasks, 1);
      expect(pool.activeWorkers, 1);

      pool.cancelTask('blocked');
      expect(await duplicate.future, isA<Exception>());
      expect(await active.future, isA<Exception>());
      expect(pool.pendingTasks, 0);
      expect(pool.activeWorkers, 0);
    });

    test('disposing settles both an active and a waiting download', () async {
      final pool = DownloadIsolatePool.forTesting(workerEntryPoint: fakeWorker);
      final started = Completer<void>();
      final active = Completer<Object?>();
      final waiting = Completer<Object?>();
      await submit(pool, 'blocked', started, active);
      await started.future;
      await submit(pool, 'waiting', Completer(), waiting);
      expect(pool.pendingTasks, 1);
      pool.dispose();
      expect(await active.future, isA<Exception>());
      expect(await waiting.future, isA<Exception>());
      expect(pool.workerCount, 0);
      expect(pool.activeWorkers, 0);
      expect(pool.pendingTasks, 0);
    });

    test('tasks get an error if the first worker fails to start', () async {
      final pool = DownloadIsolatePool.forTesting(
        workerEntryPoint: brokenWorker,
      );
      addTearDown(pool.dispose);
      final failed = Completer<Object?>();
      await submit(pool, 'first', Completer(), failed);
      expect(await failed.future, isA<DownloadPoolException>());
      expect(pool.pendingTasks, 0);
      expect(pool.activeWorkers, 0);
    });
  });

  test(
    'cancellation during cold worker initialization prevents submission',
    () async {
      final pool = DownloadIsolatePool.forTesting(workerEntryPoint: fakeWorker);
      final cancelled = Completer<Exception>();
      try {
        final submission = pool.submitFileDownload(
          taskId: 'cold',
          pageUrls: [],
          concurrentDownloads: 1,
          itemType: ItemType.anime,
          onProgress: (_) => fail('Cancelled task started'),
          onComplete: () => fail('Cancelled task completed'),
          onError: cancelled.complete,
        );
        pool.cancelTask('cold');
        await submission;
        expect(
          await cancelled.future.timeout(const Duration(seconds: 5)),
          isA<Exception>(),
        );
        expect(pool.pendingTasks, 0);
      } finally {
        pool.dispose();
      }
    },
  );
  test(
    'cancelling active and waiting tasks settles callers and releases worker',
    () async {
      final pool = DownloadIsolatePool.forTesting(workerEntryPoint: fakeWorker);
      final started = Completer<void>();
      final cancelled = Completer<Exception>();
      final queuedCancelled = Completer<Exception>();
      final completed = Completer<void>();
      try {
        final firstInit = pool.initialize();
        expect(identical(firstInit, pool.initialize()), isTrue);
        await firstInit;
        await pool.submitFileDownload(
          taskId: 'blocked',
          pageUrls: [],
          concurrentDownloads: 1,
          itemType: ItemType.anime,
          onProgress: (_) {
            if (!started.isCompleted) started.complete();
          },
          onComplete: () => fail('Cancelled task completed'),
          onError: cancelled.complete,
        );
        await started.future.timeout(const Duration(seconds: 5));
        await pool.submitFileDownload(
          taskId: 'queued',
          pageUrls: [],
          concurrentDownloads: 1,
          itemType: ItemType.anime,
          onProgress: (_) {},
          onComplete: () => fail('Cancelled waiting task completed'),
          onError: queuedCancelled.complete,
        );
        pool.cancelTask('queued');
        expect(
          await queuedCancelled.future.timeout(const Duration(seconds: 5)),
          isA<Exception>(),
        );
        expect(pool.pendingTasks, 0);
        pool.cancelTask('blocked');
        expect(
          await cancelled.future.timeout(const Duration(seconds: 5)),
          isA<Exception>(),
        );
        await pool.submitFileDownload(
          taskId: 'next',
          pageUrls: [],
          concurrentDownloads: 1,
          itemType: ItemType.anime,
          onProgress: (_) {},
          onComplete: completed.complete,
          onError: completed.completeError,
        );
        await completed.future.timeout(const Duration(seconds: 5));
      } finally {
        pool.dispose();
      }
    },
  );

  test('worker startup errors surface instead of hanging forever', () async {
    final pool = DownloadIsolatePool.forTesting(workerEntryPoint: brokenWorker);
    try {
      await expectLater(
        pool.initialize().timeout(const Duration(seconds: 5)),
        throwsA(isA<DownloadPoolException>()),
      );
      // Initialization failure is retryable, not a cached failed Future.
      await expectLater(
        pool.initialize().timeout(const Duration(seconds: 5)),
        throwsA(isA<DownloadPoolException>()),
      );
    } finally {
      pool.dispose();
    }
  });
}
