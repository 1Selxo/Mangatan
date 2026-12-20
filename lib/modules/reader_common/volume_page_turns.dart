import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/services/volume_keys.dart';

/// Only the foreground page owns the native volume buttons. Return them while
/// another route (including a settings sheet) covers the reader.
class VolumePageTurns extends ConsumerStatefulWidget {
  const VolumePageTurns({required this.child, required this.onTurn, super.key});
  final Widget child;
  final ValueChanged<bool> onTurn;

  @override
  ConsumerState<VolumePageTurns> createState() => _VolumePageTurnsState();
}

class _VolumePageTurnsState extends ConsumerState<VolumePageTurns>
    with WidgetsBindingObserver {
  bool _enabled = false;
  bool _foreground = true;
  bool _attached = false;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _press(bool up) {
    if (!mounted || !_attached) return;
    widget.onTurn(ref.read(volumeKeysInvertedStateProvider) ? up : !up);
  }

  void _sync() {
    final next = _enabled && _foreground;
    if (next == _attached) return;
    _attached = next;
    if (next) {
      unawaited(VolumeKeys.enable(_press));
    } else {
      unawaited(VolumeKeys.disable(owner: _press));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _enabled = false;
    _sync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _enabled =
        VolumeKeys.isSupported &&
        ref.watch(volumeKeysPagingStateProvider) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
    return widget.child;
  }
}
