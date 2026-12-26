import 'package:mangayomi/modules/anime/utils/secondary_subtitles.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class SecondarySubtitlePicker extends StatefulWidget {
  const SecondarySubtitlePicker({
    super.key,
    required this.subtitles,
    required this.tracks,
    required this.primary,
    required this.primaryId,
    required this.pickFile,
  });

  final SecondarySubtitles subtitles;
  final List<SubtitleTrack> tracks;
  final SubtitleTrack primary;
  final String primaryId;
  final Future<SubtitleTrack?> Function() pickFile;

  @override
  State<SecondarySubtitlePicker> createState() =>
      _SecondarySubtitlePickerState();
}

class _SecondarySubtitlePickerState extends State<SecondarySubtitlePicker> {
  String? _error;
  final _delay = TextEditingController();
  int? _observedDelayMs;

  @override
  void initState() {
    super.initState();
    widget.subtitles.addListener(_onSubtitlesChanged);
    _syncDelayInput();
  }

  @override
  void didUpdateWidget(SecondarySubtitlePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.subtitles == widget.subtitles) return;
    oldWidget.subtitles.removeListener(_onSubtitlesChanged);
    widget.subtitles.addListener(_onSubtitlesChanged);
    _syncDelayInput();
  }

  @override
  void dispose() {
    widget.subtitles.removeListener(_onSubtitlesChanged);
    _delay.dispose();
    super.dispose();
  }

  void _onSubtitlesChanged() {
    final delay = widget.subtitles.delayMs;
    if (delay == _observedDelayMs) return;
    _observedDelayMs = delay;
    // Restore can finish with the picker open. Leave edits and the caret
    // alone when a cue changes or the player confirms the typed value.
    if (delay != null && int.tryParse(_delay.text) != delay) _syncDelayInput();
  }

  void _syncDelayInput() {
    _observedDelayMs = widget.subtitles.delayMs;
    final text = '${_observedDelayMs ?? 0}';
    _delay.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _applyDelay(int? value, {bool editing = false}) async {
    if (_error != null) setState(() => _error = null);
    try {
      await widget.subtitles.setDelayMs(value);
      if (mounted && !editing) _syncDelayInput();
    } catch (error) {
      if (!mounted) return;
      _syncDelayInput();
      setState(() => _error = context.l10n.error_with_message(error));
    }
  }

  Future<void> _select(SubtitleTrack? track) async {
    setState(() => _error = null);
    try {
      final choice = track ?? await widget.pickFile();
      if (!mounted || choice == null) return;
      await widget.subtitles.select(choice.id == 'no' ? null : choice);
      if (mounted) _syncDelayInput();
    } catch (error) {
      if (mounted) {
        setState(() => _error = context.l10n.error_with_message(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.subtitles,
    builder: (context, _) {
      final subtitles = widget.subtitles;
      final options = subtitles.choices(
        widget.tracks,
        primary: widget.primary,
        primaryId: widget.primaryId,
      );
      final chosen = subtitles.selected;
      final off = context.l10n.off;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: PopupMenuButton<SubtitleTrack>(
                  tooltip: 'Choose secondary subtitles',
                  enabled: !subtitles.loading,
                  initialValue: chosen ?? SubtitleTrack.no(),
                  onSelected: _select,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: SubtitleTrack.no(), child: Text(off)),
                    for (final track in options)
                      PopupMenuItem(
                        value: track,
                        child: Text(secondaryTrackLabel(track)),
                      ),
                  ],
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.vertical_align_top),
                    title: const Text('Secondary subtitles'),
                    subtitle: Text(
                      chosen == null ? off : secondaryTrackLabel(chosen),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    trailing: subtitles.loading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Import secondary subtitles',
                onPressed: subtitles.loading ? null : () => _select(null),
                icon: const Icon(Icons.file_open_outlined),
              ),
            ],
          ),
          if (subtitles.delayMs case final delay?)
            Row(
              children: [
                IconButton(
                  tooltip: 'Decrease secondary delay by 50 ms',
                  onPressed: () => _applyDelay(delay - 50),
                  icon: const Icon(Icons.remove_circle),
                ),
                Expanded(
                  child: TextField(
                    controller: _delay,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Secondary delay',
                      suffixText: 'ms',
                      isDense: true,
                    ),
                    onChanged: (text) {
                      final value = int.tryParse(text);
                      if (value != null) _applyDelay(value, editing: true);
                    },
                    onSubmitted: (_) => _syncDelayInput(),
                  ),
                ),
                IconButton(
                  tooltip: 'Increase secondary delay by 50 ms',
                  onPressed: () => _applyDelay(delay + 50),
                  icon: const Icon(Icons.add_circle),
                ),
                IconButton(
                  tooltip: 'Match primary delay',
                  onPressed: () => _applyDelay(null),
                  icon: const Icon(Icons.sync),
                ),
                IconButton(
                  tooltip: 'Reset secondary delay',
                  onPressed: () => _applyDelay(0),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Only on hover'),
            value: subtitles.onlyOnHover,
            onChanged: subtitles.setOnlyOnHover,
          ),
          const Divider(),
        ],
      );
    },
  );
}
