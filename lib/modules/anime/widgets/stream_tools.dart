import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:mangayomi/services/reading_profiles.dart';

/// Mounted only while the player settings are open.
class StreamTools extends StatefulWidget {
  const StreamTools({
    super.key,
    required this.player,
    required this.profile,
    required this.showPip,
    required this.onAction,
  });
  final Player player;
  final ReadingProfile profile;
  final bool showPip;
  final ValueChanged<String> onAction;
  @override
  State<StreamTools> createState() => _StreamToolsState();
}

class _StreamToolsState extends State<StreamTools> {
  Timer? _timer;
  bool _busy = false;
  String _details = '';
  ReadingProfile get prefs => widget.profile;
  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final player = widget.player;
      final native = player.platform;
      if (native is! NativePlayer) return;
      Future<String> prop(String name) async {
        try {
          return (await native.getProperty(name)).trim();
        } catch (_) {
          return '';
        }
      }

      final info = await Future.wait(
        [
          'video-codec',
          'estimated-vf-fps',
          'video-bitrate',
          'frame-drop-count',
          'secondary-sid',
        ].map(prop),
      );
      if (!mounted) return;
      final state = player.state;
      final rate = double.tryParse(info[2]);
      setState(() {
        _secondary = info[4];
        _details = [
          if (state.width != null) '${state.width} × ${state.height}',
          if (info.first.isNotEmpty) info.first,
          if (double.tryParse(info[1]) case final fps?)
            '${fps.toStringAsFixed(1)} fps',
          if (rate != null) '${(rate / 1000000).toStringAsFixed(2)} Mbps',
          '${(state.buffer - state.position).inSeconds.clamp(0, 86400)}s buffered',
          if (info[3].isNotEmpty) '${info[3]} dropped frames',
        ].join('  ·  ');
      });
    } finally {
      _busy = false;
    }
  }

  String _secondary = '';
  Widget _toggle(String label, String key, bool initial) => SwitchListTile(
    title: Text(label),
    value: prefs.get(key, initial),
    onChanged: (enabled) => setState(() {
      unawaited(prefs.set(key, enabled));
    }),
  );
  Widget _option(String title, String key, List<int> options, String unit) {
    final selected = prefs.get(key, 0);
    return ListTile(
      title: Text(title),
      trailing: DropdownButton<int>(
        value: selected,
        items: [
          for (final opt in options)
            DropdownMenuItem(
              value: opt,
              child: Text(opt == 0 ? 'Auto' : '$opt$unit'),
            ),
        ],
        onChanged: (v) => setState(() {
          unawaited(prefs.set(key, v));
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.player.state.tracks.subtitle.where(
      (t) =>
          int.tryParse(t.id) != null &&
          t.id != widget.player.state.track.subtitle.id,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          title: const Text('Stream diagnostics'),
          subtitle: Text(
            _details.isEmpty ? 'Waiting for stream data…' : _details,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (widget.showPip)
              TextButton.icon(
                icon: const Icon(Icons.picture_in_picture_alt),
                onPressed: () => widget.onAction('pip'),
                label: const Text('Picture in picture'),
              ),
            for (final forward in [false, true])
              TextButton.icon(
                icon: Icon(forward ? Icons.skip_next : Icons.skip_previous),
                onPressed: () =>
                    widget.onAction(forward ? 'frame-step' : 'frame-back-step'),
                label: Text(forward ? 'Next frame' : 'Previous frame'),
              ),
          ],
        ),
        ListTile(
          title: const Text('Second subtitle'),
          subtitle: Text(
            tracks.isEmpty
                ? 'Load another subtitle track to use two at once.'
                : 'Choose a loaded track.',
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.subtitles_outlined),
            onSelected: (id) async {
              try {
                await (widget.player.platform as NativePlayer).setProperty(
                  'secondary-sid',
                  id,
                );
                if (mounted) setState(() => _secondary = id);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not enable this track.'),
                    ),
                  );
                }
              }
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'no',
                checked: _secondary == 'no',
                child: const Text('Off'),
              ),
              for (final t in tracks)
                CheckedPopupMenuItem(
                  value: t.id,
                  checked: _secondary == t.id,
                  child: Text(t.title ?? t.language ?? 'Track ${t.id}'),
                ),
            ],
          ),
        ),
        const Divider(),
        const ListTile(
          title: Text('This series'),
          subtitle: Text(
            'Stream preferences apply on the next open. Bitrate limits use advertised rates.',
          ),
        ),
        _toggle('Switch servers on failure or a 20s stall', 'fallback', true),
        _toggle('Prepare the next episode', 'prepare', true),
        _toggle(
          'Remember audio, subtitles and playback speed',
          'remember',
          true,
        ),
        _option('Preferred resolution', 'height', [
          0,
          360,
          480,
          720,
          1080,
          1440,
          2160,
        ], 'p'),
        _option('Bitrate limit', 'limit', [
          0,
          1000,
          2500,
          5000,
          10000,
          20000,
          50000,
        ], ' kbps'),
      ],
    );
  }
}
