import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/external_video.dart';
import 'package:mangayomi/utils/url_protocol/linux_protocol.dart';
import 'package:mangayomi/utils/url_protocol/windows_protocol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(videoFileChannel, null));

  test('Explorer paths keep drive letters, UNC roots, spaces and Unicode', () {
    for (final path in [
      r'D:\レコーディング 2026-12-20 191506 #100%.MP4',
      r'\\nas\share\ep 01.mkv',
    ]) {
      final uri = desktopVideoArgument(path, TargetPlatform.windows);
      expect(uri?.toFilePath(windows: true), path);
    }
  });

  test('desktop paths and file URLs are decoded exactly once', () {
    for (final platform in [TargetPlatform.linux, TargetPlatform.macOS]) {
      const path = '/tmp/動画 #1%20.webm';
      final uri = desktopVideoArgument(path, platform);
      expect(uri?.toFilePath(windows: false), path);
      expect(
        desktopVideoArgument(
          'file:///tmp/%E5%8B%95%E7%94%BB%20%231%2520.webm',
          platform,
        ),
        uri,
      );
    }
  });

  test(
    'desktop opens exclude other schemes, malformed files and non-videos',
    () {
      for (final argument in [
        'https://example.com/episode.mp4',
        'content://media/1',
        'mangayomi://add-repo',
        'video.mp4',
        '/tmp/comic.cbz',
        '/tmp/audio.mp3',
        'file://host/share/video.mp4',
        'file:///tmp/video.mp4?x=3',
        'file:///tmp/bad%00.mp4',
        'file:///tmp/bad%2Fname.mp4',
      ]) {
        expect(
          desktopVideoArgument(argument, TargetPlatform.linux),
          isNull,
          reason: argument,
        );
      }
      expect(
        desktopVideoArgument('/tmp/1.mp4', TargetPlatform.android),
        isNull,
      );
    },
  );

  test(
    'Android preserves the original provider URI even when it lacks a filename',
    () async {
      const original = 'content://com.example.fileProvider/video/123';
      messenger.setMockMethodCallHandler(videoFileChannel, (call) async {
        expect(call.method, 'describe');
        return {'uri': original, 'type': 'video/mp4', 'name': '映像 #1.mp4'};
      });
      final video = await ExternalVideo.open(
        Uri.parse(original),
        platform: TargetPlatform.android,
      );
      expect(video?.name, '映像 #1.mp4');
      expect(video?.resource, original);
      expect(video?.createEpisode().archivePath, original);
      await video?.close();
    },
  );

  test('Android skips stale intents and unrelated documents', () async {
    final uri = Uri.parse('content://media/external/123');
    var intent = {'uri': 'content://media/external/456', 'type': 'video/mp4'};
    messenger.setMockMethodCallHandler(videoFileChannel, (_) async => intent);
    Future<ExternalVideo?> open() =>
        ExternalVideo.open(uri, platform: TargetPlatform.android);
    expect(await open(), isNull);
    intent = {'uri': uri.toString(), 'name': 'notes.txt', 'type': 'text/plain'};
    expect(await open(), isNull);
    intent = {
      'uri': uri.toString(),
      'name': 'episode.MKV',
      'type': 'application/octet-stream',
    };
    expect((await open())?.name, 'episode.MKV');
  });

  test('iOS releases a document grant on close or open failure', () async {
    final temp = Directory.systemTemp.createTempSync('mangatan-video-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}/Clip 1.mov')..createSync();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(videoFileChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'acquire') {
        expect(call.arguments, file.path);
        return 'grant';
      }
      expect(call.arguments, 'grant');
      return null;
    });
    Future<ExternalVideo?> open() =>
        ExternalVideo.open(file.uri, platform: TargetPlatform.iOS);
    final video = (await open())!;
    expect(calls, ['acquire']);
    await video.close();
    await video.close();
    file.deleteSync();
    await expectLater(open(), throwsA(isA<FileSystemException>()));
    expect(calls, ['acquire', 'release', 'acquire', 'release']);
  }, skip: Platform.isWindows);

  test(
    'Windows offers a quoted Open With command for every installer type',
    () {
      const exe = r'C:\Program Files\Mangatan\mangayomi.exe';
      final entries = WindowsProtocolHandler.videoRegistration(exe).toSet();
      final installer = File('pubspec.yaml').readAsLinesSync();
      for (final ext in videoFileExtensions) {
        final id = 'Mangatan$ext';
        expect(installer, contains('    - ${ext.substring(1)}'));
        expect(
          entries,
          contains((
            'Software\\Classes\\$id\\shell\\open\\command',
            '',
            '"$exe" "%1"',
          )),
        );
        expect(
          entries,
          contains(('Software\\Classes\\$ext\\OpenWithProgids', id, '')),
        );
        expect(
          entries,
          contains((r'Software\Mangatan\Capability\FileAssociations', ext, id)),
        );
      }
      expect(entries.any((e) => e.$1.contains('UserChoice')), isFalse);
    },
  );

  test('Linux advertises videos on the application only', () {
    String entry(String scheme) => LinuxProtocolHandler.buildDesktopEntry(
      scheme: scheme,
      executable: '/opt/Mangatan/mangayomi',
    );
    final app = entry('mangayomi');
    final packaged = File('linux/mangayomi.desktop').readAsStringSync();
    expect(app, contains('NoDisplay=false'));
    for (final type in videoMimeTypes) {
      expect(app, contains('$type;'));
      expect(packaged, contains('$type;'));
    }
    final auth = entry('app.chimahon.google.oauth');
    expect(auth, contains('NoDisplay=true'));
    expect(auth, isNot(contains('video/')));
  });
}
