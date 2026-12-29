import 'dart:async';

/// Wake a pending loopback probe when the Windows JVM announces its port.
/// Older or quiet servers continue to work by polling.
class ExtensionServerReadiness {
  ExtensionServerReadiness(this.port);

  final int port;
  final _listening = Completer<void>();
  final _exited = Completer<void>();

  void onOutput(String line) {
    if (!_listening.isCompleted &&
        line.trimRight().endsWith(
          'mextensionserver server started on port $port',
        )) {
      _listening.complete();
    }
  }

  void onExit() {
    if (!_exited.isCompleted) _exited.complete();
  }

  Future<bool> wait({
    required Future<bool> Function() probe,
    required bool Function() cancelled,
    required Duration deadline,
    Duration interval = const Duration(milliseconds: 200),
  }) async {
    if (deadline <= Duration.zero) return false;
    final expired = Completer<void>();
    final timer = Timer(deadline, expired.complete);
    final stopped = Future.any([_exited.future, expired.future]);
    bool done() => _exited.isCompleted || expired.isCompleted || cancelled();
    try {
      while (!done()) {
        // A log line is only a hint. Always require a successful capability
        // handshake, including when the message predates this call.
        final wake = _listening.isCompleted
            ? stopped
            : Future.any([_listening.future, stopped]);
        final result = await Future.any<bool?>([
          probe(),
          wake.then((_) => null),
        ]);
        if (done()) return false;
        if (result == true) return true;
        if (result == false) {
          await Future.any([Future<void>.delayed(interval), wake]);
        }
      }
      return false;
    } finally {
      timer.cancel();
    }
  }
}
