import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/extension_server_readiness.dart';

void main() {
  const message =
      'INFO controller - mextensionserver server started on port 4123';
  const deadline = Duration(seconds: 1);

  test('a half-closed old JVM cannot extend the shutdown deadline', () async {
    final blocked = Completer<bool>();
    var calls = 0;
    await waitForExtensionServerShutdown(
      isRunning: () {
        calls++;
        return blocked.future;
      },
      deadline: const Duration(milliseconds: 30),
    ).timeout(deadline);
    expect(calls, 1);
    blocked.complete(true);
  });

  test('a stopped listener ends polling immediately', () async {
    var calls = 0;
    await waitForExtensionServerShutdown(
      isRunning: () async => ++calls < 2,
      interval: Duration.zero,
    );
    expect(calls, 2);
  });

  test(
    'a listening message wakes a stuck pre-bind connection and rechecks HTTP',
    () async {
      final startup = ExtensionServerReadiness(4123);
      final stale = Completer<bool>();
      var probes = 0;
      final ready = startup.wait(
        probe: () => ++probes == 1 ? stale.future : Future.value(true),
        cancelled: () => false,
        deadline: deadline,
      );
      startup.onOutput('${message}4');
      startup.onOutput('Running MExtensionServer v1.0');
      await Future<void>.delayed(Duration.zero);
      expect(probes, 1);
      startup.onOutput(message);
      expect(await ready.timeout(deadline), isTrue);
      expect(probes, 2);
      stale.complete(false);
    },
  );

  test('an announcement alone never proves that a bridge is healthy', () async {
    final startup = ExtensionServerReadiness(4123)..onOutput(message);
    var probes = 0;
    final ready = await startup.wait(
      probe: () async => ++probes == 3,
      cancelled: () => false,
      deadline: deadline,
      interval: Duration.zero,
    );
    expect(ready, isTrue);
    expect(probes, 3);
  });

  test('a quiet server still starts through polling', () async {
    final startup = ExtensionServerReadiness(4123);
    var probes = 0;
    expect(
      await startup.wait(
        probe: () async => ++probes == 2,
        cancelled: () => false,
        deadline: deadline,
        interval: Duration.zero,
      ),
      isTrue,
    );
    expect(probes, 2);
  });

  test('an exited process interrupts a pending check', () async {
    final startup = ExtensionServerReadiness(4123);
    final blocked = Completer<bool>();
    final ready = startup.wait(
      probe: () => blocked.future,
      cancelled: () => false,
      deadline: deadline,
    );
    startup.onExit();
    expect(await ready.timeout(deadline), isFalse);
    blocked.complete(true);
  });

  test('exit still interrupts a probe after Java announces its port', () async {
    final startup = ExtensionServerReadiness(4123)..onOutput(message);
    final blocked = Completer<bool>();
    final ready = startup.wait(
      probe: () => blocked.future,
      cancelled: () => false,
      deadline: const Duration(minutes: 1),
    );
    startup.onExit();
    expect(await ready.timeout(deadline), isFalse);
    blocked.complete(true);
  });

  test('the overall deadline bounds an unresponsive probe', () async {
    final startup = ExtensionServerReadiness(4123);
    final blocked = Completer<bool>();
    final ready = startup.wait(
      probe: () => blocked.future,
      cancelled: () => false,
      deadline: const Duration(milliseconds: 15),
    );
    expect(await ready.timeout(deadline), isFalse);
    blocked.complete(true);
  });

  test('a cancelled launch cannot publish a late success', () async {
    final startup = ExtensionServerReadiness(4123);
    var cancelled = false;
    expect(
      await startup.wait(
        probe: () async {
          cancelled = true;
          return true;
        },
        cancelled: () => cancelled,
        deadline: deadline,
      ),
      isFalse,
    );
  });
}
