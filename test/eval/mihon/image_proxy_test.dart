import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/mihon/image_proxy.dart';

void main() {
  group('Mihon image proxy URLs', () {
    test('only local image tokens move to a new listener on wake', () {
      const active = 'http://127.0.0.1:42884';
      const path = '/image/token?size=full#page';
      for (final host in ['127.0.0.1', 'localhost', '[::1]']) {
        final url = 'http://$host:39641$path';
        expect(isLoopbackMihonImageProxyUrl(url), isTrue);
        expect(resolveMihonImageUrl(active, url), '$active$path');
      }
      for (final path in ['/video/token', '/image/', '/image/path/page.jpg']) {
        final url = 'http://localhost:39641$path';
        expect(isLoopbackMihonImageProxyUrl(url), isFalse);
        expect(resolveMihonImageUrl(active, url), url);
      }
    });

    test('recognizes transient loopback image URLs', () {
      expect(
        isTransientMihonImageUrl('http://127.0.0.1:39641/image/6e7a9ad0-token'),
        isTrue,
      );
      expect(
        isTransientMihonImageUrl('http://[::1]:39641/image/token'),
        isTrue,
      );
      expect(
        isTransientMihonImageUrl('http://localhost:39641/image/token'),
        isTrue,
      );
    });

    test('does not classify ordinary image URLs as transient', () {
      expect(
        isTransientMihonImageUrl('https://cdn.example/image/page.jpg'),
        isFalse,
      );
      expect(
        isTransientMihonImageUrl('http://192.168.1.20:39641/image/token'),
        isFalse,
      );
      expect(
        containsTransientMihonImageUrl([
          'https://cdn.example/001.jpg',
          'https://cdn.example/002.jpg',
        ]),
        isFalse,
      );
    });

    test('external tokens expire without waking the embedded listener', () {
      const current =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const legacy = '6e7a9ad0-a45a-4cb7-8b34-e83cdd38c985';
      for (final server in [
        'http://192.168.2.112:8080',
        'https://bridge.example',
      ]) {
        for (final token in [current, legacy]) {
          final url = '$server/image/$token';
          expect(isTransientMihonImageUrl(url), isTrue);
          expect(canReuseCachedMihonPageUrls([url]), isFalse);
          expect(isLoopbackMihonImageProxyUrl(url), isFalse);
          expect(resolveMihonImageUrl('http://127.0.0.1:42884', url), url);
        }
        expect(isTransientMihonImageUrl('$server/image/$current.jpg'), isFalse);
      }
    });

    test('recognizes legacy Mokuro CBZ-entry URLs as transient', () {
      const url =
          'https://mokuro.moe/volume.cbz#%7B%22name%22:%22001.jpg%22%7D';
      expect(isTransientMihonImageUrl(url), isTrue);
      expect(isLoopbackMihonImageProxyUrl(url), isFalse);
    });

    test('routes loopback proxy images through a LAN bridge', () {
      expect(
        resolveMihonImageUrl(
          'http://192.168.2.112:8080',
          'http://127.0.0.1:39641/image/6e7a9ad0-token',
        ),
        'http://192.168.2.112:8080/image/6e7a9ad0-token',
      );
    });

    test('routes loopback proxy images through a hosted HTTPS bridge', () {
      expect(
        resolveMihonImageUrl(
          'https://bridge.mangayomi.30062022.xyz/',
          'http://localhost:39641/image/token',
        ),
        'https://bridge.mangayomi.30062022.xyz/image/token',
      );
    });

    test('leaves ordinary and synthetic extension URLs unchanged', () {
      const ordinaryUrl = 'https://cdn.example/001.jpg';
      const syntheticUrl =
          'https://mokuro.moe/volume.cbz#%7B%22name%22:%22001.jpg%22%7D';

      expect(
        resolveMihonImageUrl('http://192.168.2.112:8080', ordinaryUrl),
        ordinaryUrl,
      );
      expect(
        resolveMihonImageUrl('http://192.168.2.112:8080', syntheticUrl),
        syntheticUrl,
      );
    });

    test('persists transient URLs for metadata but never reuses them', () {
      final proxyUrls = [
        'http://192.168.2.112:8080/image/6e7a9ad0-a45a-4cb7-8b34-e83cdd38c985',
      ];
      final ordinaryUrls = ['https://cdn.example/001.jpg'];

      expect(canReuseCachedMihonPageUrls(proxyUrls), isFalse);
      expect(canReuseCachedMihonPageUrls(ordinaryUrls), isTrue);
      expect(canReuseCachedMihonPageUrls(const []), isFalse);
    });
  });
}
