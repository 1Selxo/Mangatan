import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A bounded in-memory series. No paths, titles or network addresses.
typedef DeviceSample = ({DateTime time, int memory, int? charge});

abstract final class DeviceSamples {
  static final samples = <DeviceSample>[];
  static Timer? _timer;
  static void start() {
    _timer?.cancel();
    unawaited(sample());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => sample());
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> sample() async {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    int? level;
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        level = await const MethodChannel('mangatan/device_metrics')
            .invokeMethod<int>('charge');
      } catch (_) {
        /* Unavailable on older builds. */
      }
    }
    try {
      samples.add((
        time: DateTime.now(),
        memory: ProcessInfo.currentRss,
        charge: level,
      ));
      if (samples.length > 90) samples.removeAt(0);
    } on UnsupportedError {
      return;
    }
  }
}
