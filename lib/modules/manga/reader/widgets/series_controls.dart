import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:mangayomi/models/settings.dart';

const defaultZones = '012012012';

bool pageEndVisible(double edge, double pixels, double viewport) =>
    edge.isFinite && edge > 0 && viewport > 0 && edge <= pixels + viewport + 1;

ReaderMode? suggestedLayout(Iterable<String> tags, Iterable<double> aspects) {
  final label = tags.join(' ').toLowerCase();
  if (aspects.where((ratio) => ratio > 2.3).length >= 2 ||
      RegExp('webtoon|long strip|manhwa|vertical scroll').hasMatch(label)) {
    return ReaderMode.webtoon;
  }
  if (label.contains('manhua') || label.contains('western comic')) {
    return ReaderMode.ltr;
  }
  if (RegExp(r'\bmanga\b').hasMatch(label)) return ReaderMode.rtl;
  return null;
}

class SeriesControls extends StatefulWidget {
  const SeriesControls({super.key, required this.profile});
  final ReadingProfile profile;
  @override
  State<SeriesControls> createState() => _SeriesControlsState();
}

class _SeriesControlsState extends State<SeriesControls> {
  ReadingProfile get prefs => widget.profile;
  late String zones = prefs.get('zones', defaultZones);
  Widget option(
    String name,
    String key, {
    String? detail,
    bool enabled = true,
  }) => SwitchListTile(
    title: Text(name),
    subtitle: detail == null ? null : Text(detail),
    value: prefs.get(key, false),
    onChanged: !enabled
        ? null
        : (v) => setState(() {
            unawaited(prefs.set(key, v));
          }),
  );
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Series controls',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            option(
              'Detect reading layout',
              'auto',
              detail: 'Use genre and page dimensions. A manual mode change overrides this.',
            ),
            option(
              'Double-tap a panel to fit it',
              'panel',
              detail: 'Uses the panel detector on paged images. Downloads the model on first use.',
            ),
            option(
              'Hold to magnify',
              'magnify',
              detail: 'Release to return. Replaces the long-press menu on single pages.',
            ),
            option('High-quality upscaling', 'upscale'),
            option(
              'Sharpen line art',
              'sharpen',
              detail: ui.ImageFilter.isShaderFilterSupported
                  ? null
                  : 'Requires the Impeller renderer.',
              enabled: ui.ImageFilter.isShaderFilterSupported,
            ),
            option(
              'Custom tap zones',
              'useZones',
              detail: 'Tap a cell to cycle actions. Page taps must be enabled.',
            ),
            if (prefs.get('useZones', false)) ...[
              for (int r = 0; r < 3; r++)
                Row(
                  children: [
                    for (int c = 0; c < 3; c++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 64),
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(ShioriShape.card),
                              ),
                              backgroundColor: zones[r * 3 + c] == '1'
                                  ? palette.primaryContainer
                                  : null,
                            ),
                            onPressed: () => setState(() {
                              final i = r * 3 + c;
                              final next = zones.replaceRange(
                                i,
                                i + 1,
                                '${(int.parse(zones[i]) + 1) % 3}',
                              );
                              if (!next.contains('1')) return;
                              zones = next;
                              unawaited(prefs.set('zones', zones));
                            }),
                            child: Text(
                              const ['Previous', 'Menu', 'Next'][int.parse(
                                zones[r * 3 + c],
                              )],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              TextButton(
                onPressed: () => setState(() {
                  zones = defaultZones;
                  unawaited(prefs.set('zones', zones));
                }),
                child: const Text('Reset zones'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SharpenedPage extends StatefulWidget {
  const SharpenedPage({super.key, required this.child});
  final Widget child;
  @override
  State<SharpenedPage> createState() => _SharpenedPageState();
}

class _SharpenedPageState extends State<SharpenedPage> {
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/reader_sharpen.frag',
  );
  ui.FragmentShader? _shader;
  @override
  void initState() {
    super.initState();
    _program.then((program) {
      if (mounted) setState(() => _shader = program.fragmentShader());
    }, onError: (Object error) => debugPrint('Reader shader: $error'));
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _shader == null
      ? widget.child
      : ImageFiltered(
          imageFilter: ui.ImageFilter.shader(_shader!),
          child: widget.child,
        );
}
