import 'dart:async';
import 'dart:collection';

/// Caps how many source rows fetch at once.
///
/// Every row used to call getPopular/search in initState, so opening the
/// screen fired one isolate evaluation per installed source simultaneously —
/// the more extensions installed, the worse the stall. Gating it to a
/// handful in flight keeps the device's isolate pool from being flooded
/// while still finishing the full scan in the background.
class FetchGate {
  FetchGate(this._maxConcurrent) : assert(_maxConcurrent > 0);
  final int _maxConcurrent;
  int _active = 0;
  final _waiting = Queue<Completer<void>>();

  Future<void> acquire() async {
    if (_active < _maxConcurrent) {
      _active++;
      return;
    }
    final completer = Completer<void>();
    _waiting.addLast(completer);
    await completer.future;
  }

  void release() {
    assert(_active > 0);
    if (_waiting.isEmpty) {
      _active--;
    } else {
      // Hand the slot directly to the oldest waiter. A new search can
      // otherwise claim it before the waiting row's microtask runs.
      _waiting.removeFirst().complete();
    }
  }
}
