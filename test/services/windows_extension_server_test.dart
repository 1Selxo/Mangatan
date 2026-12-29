import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/windows_extension_server.dart';

void main() {
  test('fresh Windows downloads use per-user local app data', () {
    expect(
      windowsLocalRuntimeRoot(r'C:\Users\Reader Name\AppData\Local'),
      r'C:\Users\Reader Name\AppData\Local\Mangatan\extension_server',
    );
  });

  test('unavailable or unsuitable Windows roots use the existing location', () {
    for (final candidate in [
      null,
      '',
      'relative',
      r'\\host\files',
      r'C:\利用者\Local',
    ]) {
      expect(windowsLocalRuntimeRoot(candidate), isNull);
    }
  });
}
