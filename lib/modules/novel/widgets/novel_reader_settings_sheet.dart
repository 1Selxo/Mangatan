import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/services/volume_keys.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/modules/novel/novel_reader_controller_provider.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/app_font_family.dart';
import 'package:mangayomi/modules/novel/utils/novel_custom_fonts.dart';
import 'package:mangayomi/modules/novel/utils/novel_reader_fonts.dart';
import 'package:mangayomi/modules/novel/widgets/ttsu_epub_reader.dart';
import 'package:mangayomi/providers/l10n_providers.dart';

class ReaderSettingsTab extends ConsumerWidget {
  const ReaderSettingsTab({super.key, this.readingLayout});

  /// One persisted layout for web chapters, downloads and imported books.
  final ValueNotifier<EpubReadingLayout>? readingLayout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final padding = ref.watch(novelReaderPaddingStateProvider);
    final fontSize = ref.watch(novelFontSizeStateProvider);
    final lineHeight = ref.watch(novelReaderLineHeightStateProvider);
    final paragraphSpacing = ref.watch(
      novelReaderParagraphSpacingStateProvider,
    );
    final textAlign = ref.watch(novelTextAlignStateProvider);
    final backgroundColor = ref.watch(novelReaderThemeStateProvider);
    final textColor = ref.watch(novelReaderTextColorStateProvider);
    final fontFamilyKey = ref.watch(novelFontFamilyStateProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _SettingSection(
            title: context.l10n.theme,
            child: Column(
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ThemeButton(
                      backgroundColor: '#292832',
                      textColor: '#CCCCCC',
                      label: 'Dark',
                      isSelected: backgroundColor == '#292832',
                      onTap: () {
                        ref
                            .read(novelReaderThemeStateProvider.notifier)
                            .set('#292832');
                        ref
                            .read(novelReaderTextColorStateProvider.notifier)
                            .set('#CCCCCC');
                      },
                    ),
                    _ThemeButton(
                      backgroundColor: '#FFFFFF',
                      textColor: '#000000',
                      label: 'Light',
                      isSelected: backgroundColor == '#FFFFFF',
                      onTap: () {
                        ref
                            .read(novelReaderThemeStateProvider.notifier)
                            .set('#FFFFFF');
                        ref
                            .read(novelReaderTextColorStateProvider.notifier)
                            .set('#000000');
                      },
                    ),
                    _ThemeButton(
                      backgroundColor: '#000000',
                      textColor: '#FFFFFF',
                      label: 'Black',
                      isSelected: backgroundColor == '#000000',
                      onTap: () {
                        ref
                            .read(novelReaderThemeStateProvider.notifier)
                            .set('#000000');
                        ref
                            .read(novelReaderTextColorStateProvider.notifier)
                            .set('#FFFFFF');
                      },
                    ),
                    _ThemeButton(
                      backgroundColor: '#F5E6D3',
                      textColor: '#5F4B32',
                      label: 'Sepia',
                      isSelected: backgroundColor == '#F5E6D3',
                      onTap: () {
                        ref
                            .read(novelReaderThemeStateProvider.notifier)
                            .set('#F5E6D3');
                        ref
                            .read(novelReaderTextColorStateProvider.notifier)
                            .set('#5F4B32');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ColorPicker(
                        label: context.l10n.background,
                        color: backgroundColor,
                        onColorChanged: (color) {
                          ref
                              .read(novelReaderThemeStateProvider.notifier)
                              .set(color);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ColorPicker(
                        label: context.l10n.text,
                        color: textColor,
                        onColorChanged: (color) {
                          ref
                              .read(novelReaderTextColorStateProvider.notifier)
                              .set(color);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          _SettingSection(
            title: context.l10n.text_size,
            child: Row(
              children: [
                IconButton(
                  tooltip: context.l10n.text_size,
                  onPressed: fontSize <= 4
                      ? null
                      : () => ref
                            .read(novelFontSizeStateProvider.notifier)
                            .set(fontSize - 1),
                  icon: const Icon(Icons.text_decrease),
                ),
                Expanded(
                  child: Slider(
                    min: 4,
                    max: 40,
                    divisions: 36,
                    value: fontSize.toDouble(),
                    label: '$fontSize px',
                    onChanged: (value) => ref
                        .read(novelFontSizeStateProvider.notifier)
                        .set(value.round()),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(
                    '$fontSize px',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.text_size,
                  onPressed: fontSize >= 40
                      ? null
                      : () => ref
                            .read(novelFontSizeStateProvider.notifier)
                            .set(fontSize + 1),
                  icon: const Icon(Icons.text_increase),
                ),
              ],
            ),
          ),

          if (readingLayout != null) ...[
            const SizedBox(height: 16),
            _SettingSection(
              title: 'Reading layout',
              child: ValueListenableBuilder<EpubReadingLayout>(
                valueListenable: readingLayout!,
                builder: (context, layout, _) {
                  void setLayout({bool? vertical, bool? paged}) {
                    final next = EpubReadingLayout.fromAxes(
                      vertical: vertical ?? layout.isVerticalWriting,
                      paged: paged ?? layout.isPaged,
                    );
                    readingLayout!.value = next;
                    ref
                        .read(novelEpubReadingLayoutStateProvider.notifier)
                        .set(next.index);
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Writing direction',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.format_textdirection_l_to_r),
                            label: Text('Horizontal'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.format_textdirection_r_to_l),
                            label: Text('Vertical'),
                          ),
                        ],
                        selected: {layout.isVerticalWriting},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            setLayout(vertical: selection.first);
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Flow',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.view_stream_outlined),
                            label: Text('Continuous'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.menu_book_rounded),
                            label: Text('Paged'),
                          ),
                        ],
                        selected: {layout.isPaged},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            setLayout(paged: selection.first);
                          }
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 16),
          _SettingSection(
            title: context.l10n.text_align,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AlignButton(
                  icon: Icons.format_align_left,
                  isSelected: textAlign == NovelTextAlign.left,
                  onTap: () {
                    ref
                        .read(novelTextAlignStateProvider.notifier)
                        .set(NovelTextAlign.left);
                  },
                ),
                _AlignButton(
                  icon: Icons.format_align_center,
                  isSelected: textAlign == NovelTextAlign.center,
                  onTap: () {
                    ref
                        .read(novelTextAlignStateProvider.notifier)
                        .set(NovelTextAlign.center);
                  },
                ),
                _AlignButton(
                  icon: Icons.format_align_right,
                  isSelected: textAlign == NovelTextAlign.right,
                  onTap: () {
                    ref
                        .read(novelTextAlignStateProvider.notifier)
                        .set(NovelTextAlign.right);
                  },
                ),
                _AlignButton(
                  icon: Icons.format_align_justify,
                  isSelected: textAlign == NovelTextAlign.block,
                  onTap: () {
                    ref
                        .read(novelTextAlignStateProvider.notifier)
                        .set(NovelTextAlign.block);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          _SettingSection(
            title: 'Viewport padding',
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.space_bar_rounded,
                        size: 22,
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16,
                          ),
                          activeTrackColor: Theme.of(context).primaryColor,
                          inactiveTrackColor: Theme.of(context).primaryColor
                              .withValues(alpha: 0.2),
                          thumbColor: Theme.of(context).primaryColor,
                          overlayColor: Theme.of(context).primaryColor
                              .withValues(alpha: 0.2),
                        ),
                        child: Slider(
                          value: padding.toDouble(),
                          min: 0,
                          max: 25,
                          divisions: 25,
                          label: '$padding% of height',
                          onChanged: (value) {
                            ref
                                .read(novelReaderPaddingStateProvider.notifier)
                                .set(value.toInt());
                          },
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$padding%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          _SettingSection(
            title: context.l10n.line_height,
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.height_rounded,
                        size: 22,
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16,
                          ),
                          activeTrackColor: Theme.of(context).primaryColor,
                          inactiveTrackColor: Theme.of(context).primaryColor
                              .withValues(alpha: 0.2),
                          thumbColor: Theme.of(context).primaryColor,
                          overlayColor: Theme.of(context).primaryColor
                              .withValues(alpha: 0.2),
                        ),
                        child: Slider(
                          value: lineHeight,
                          min: 1.0,
                          max: 3.0,
                          divisions: 20,
                          label: lineHeight.toStringAsFixed(1),
                          onChanged: (value) {
                            ref
                                .read(
                                  novelReaderLineHeightStateProvider.notifier,
                                )
                                .set(value);
                          },
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        lineHeight.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          _SettingSection(
            title: 'Font',
            child: _NovelFontPicker(selectedKey: fontFamilyKey),
          ),

          const SizedBox(height: 16),

          _SettingSection(
            title: 'Paragraph spacing',
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).primaryColor
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.format_line_spacing_rounded,
                    size: 22,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Slider(
                    value: paragraphSpacing,
                    min: 0,
                    max: 2,
                    divisions: 20,
                    label: '${paragraphSpacing.toStringAsFixed(1)} em',
                    onChanged: (value) {
                      ref
                          .read(
                            novelReaderParagraphSpacingStateProvider.notifier,
                          )
                          .set(value);
                    },
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(
                    paragraphSpacing == 0
                        ? '0'
                        : '${paragraphSpacing.toStringAsFixed(1)} em',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Preset font chips plus a "Custom" chip that expands into the imported
/// fonts and an import action.
class _NovelFontPicker extends ConsumerStatefulWidget {
  const _NovelFontPicker({required this.selectedKey});

  final String? selectedKey;

  @override
  ConsumerState<_NovelFontPicker> createState() => _NovelFontPickerState();
}

class _NovelFontPickerState extends ConsumerState<_NovelFontPicker> {
  late bool _expanded = isNovelCustomFontKey(widget.selectedKey);
  List<NovelCustomFont>? _fonts;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final fonts = await listNovelCustomFonts();
      // Register each font so its chip can preview itself.
      for (final font in fonts) {
        unawaited(ensureNovelCustomFontLoaded(font.key));
      }
      if (mounted) setState(() => _fonts = fonts);
    } catch (_) {
      if (mounted) setState(() => _fonts = const []);
    }
  }

  void _select(String? key) =>
      ref.read(novelFontFamilyStateProvider.notifier).set(key);

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final font = await importNovelCustomFont();
      if (font != null) {
        await _refresh();
        _select(font.key);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is NovelFontImportException
                  ? error.message
                  : 'Could not import the font: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _delete(NovelCustomFont font) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove font?'),
        content: Text('"${font.label}" will be removed from Mangatan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (widget.selectedKey == font.key) _select(null);
    await deleteNovelCustomFont(font);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final selectedKey = widget.selectedKey;
    final customSelected = isNovelCustomFontKey(selectedKey);
    final selectedCustom = customSelected
        ? _fonts?.where((f) => f.key == selectedKey).firstOrNull
        : null;
    final customLabel = customSelected
        ? selectedCustom?.label ??
              novelCustomFontFileName(selectedKey)!.split('.').first
        : 'Custom';
    final primary = Theme.of(context).primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in novelReaderFontOptions)
              ChoiceChip(
                // "Default" follows the font picked in Appearance.
                label: Text(
                  option.key == null
                      ? ref.watch(appFontFamilyProvider.select((t) => t.$1)) ??
                            option.label
                      : option.label,
                ),
                selected: selectedKey == option.key,
                onSelected: (_) => _select(option.key),
              ),
            FilterChip(
              showCheckmark: false,
              selected: customSelected,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(customLabel, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: ShioriMotion.of(context, ShioriMotion.standard),
                    child: const Icon(Icons.expand_more_rounded, size: 18),
                  ),
                ],
              ),
              onSelected: (_) => setState(() => _expanded = !_expanded),
            ),
          ],
        ),
        AnimatedSize(
          duration: ShioriMotion.of(context, ShioriMotion.standard),
          curve: ShioriMotion.standardCurve,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(ShioriShape.card),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final font in _fonts ?? const <NovelCustomFont>[])
                        InputChip(
                          label: Text(
                            font.label,
                            style: TextStyle(fontFamily: font.familyName),
                          ),
                          selected: selectedKey == font.key,
                          showCheckmark: false,
                          onPressed: () => _select(font.key),
                          onDeleted: () => _delete(font),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          deleteButtonTooltipMessage: 'Remove font',
                        ),
                      ActionChip(
                        avatar: _importing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Import font'),
                        onPressed: _importing ? null : _import,
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class GeneralSettingsTab extends ConsumerWidget {
  final ValueNotifier<bool> autoScrollPage;
  final ValueNotifier<bool> autoScroll;
  final NovelReaderController readerController;
  final ValueNotifier<double> pageOffset;
  final bool isEpubReader;
  const GeneralSettingsTab({
    required this.autoScrollPage,
    required this.autoScroll,
    required this.readerController,
    required this.pageOffset,
    this.isEpubReader = false,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _SwitchListTileSetting(
            title: context.l10n.show_scroll_percentage,
            value: ref.watch(novelShowScrollPercentageStateProvider),
            onChanged: (value) {
              ref
                  .read(novelShowScrollPercentageStateProvider.notifier)
                  .set(value);
            },
          ),
          ValueListenableBuilder(
            valueListenable: autoScrollPage,
            builder: (context, valueT, child) {
              return Column(
                children: [
                  _SwitchListTileSetting(
                    secondary: Icon(
                      valueT ? Icons.timer : Icons.timer_outlined,
                    ),
                    value: valueT,
                    title: context.l10n.auto_scroll,
                    onChanged: (val) {
                      readerController.setAutoScroll(val, pageOffset.value);
                      autoScrollPage.value = val;
                      autoScroll.value = val;
                    },
                  ),
                  if (valueT)
                    ValueListenableBuilder(
                      valueListenable: pageOffset,
                      builder: (context, value, child) => Slider(
                        min: 2.0,
                        max: 30.0,
                        divisions: max(28, 3),
                        value: value,
                        onChanged: (val) {
                          pageOffset.value = val;
                        },
                        onChangeEnd: (val) {
                          readerController.setAutoScroll(valueT, val);
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          _SwitchListTileSetting(
            title: context.l10n.use_page_tap_zones,
            value: ref.watch(novelTapToScrollStateProvider),
            onChanged: (value) {
              ref.read(novelTapToScrollStateProvider.notifier).set(value);
            },
          ),
          if (VolumeKeys.isSupported) ...[
            _SwitchListTileSetting(
              title: context.l10n.volume_keys_paging,
              value: ref.watch(volumeKeysPagingStateProvider),
              onChanged: (value) =>
                  ref.read(volumeKeysPagingStateProvider.notifier).set(value),
            ),
            if (ref.watch(volumeKeysPagingStateProvider))
              _SwitchListTileSetting(
                title: context.l10n.volume_keys_inverted,
                value: ref.watch(volumeKeysInvertedStateProvider),
                onChanged: (value) => ref
                    .read(volumeKeysInvertedStateProvider.notifier)
                    .set(value),
              ),
          ],
          if (isEpubReader)
            _SwitchListTileSetting(
              title: 'Show return-to-saved-position button',
              value: ref.watch(
                novelShowReturnToSavedPositionButtonStateProvider,
              ),
              onChanged: (value) {
                ref
                    .read(
                      novelShowReturnToSavedPositionButtonStateProvider
                          .notifier,
                    )
                    .set(value);
              },
            ),
        ],
      ),
    );
  }
}

class _SettingSection extends StatelessWidget {
  final String title;
  final Widget child;

  const _SettingSection({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).textTheme.titleLarge?.color,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Theme.of(context).primaryColor.withValues(alpha: 0.04),
                Colors.transparent,
              ],
            ),
            border: Border.all(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ],
    );
  }
}

class _SwitchListTileSetting extends StatelessWidget {
  final String title;
  final bool value;
  final Widget? secondary;
  final ValueChanged<bool> onChanged;

  const _SwitchListTileSetting({
    required this.title,
    required this.value,
    required this.onChanged,
    this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: secondary,
      title: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).textTheme.bodyLarge!.color!
              .withValues(alpha: 0.9),
          fontSize: 14,
        ),
      ),

      value: value,
      onChanged: onChanged,
    );
  }
}

class _ThemeButton extends StatelessWidget {
  final String backgroundColor;
  final String textColor;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeButton({
    required this.backgroundColor,
    required this.textColor,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  Color _parseColor(String hex) {
    final hexColor = hex.replaceAll('#', '');
    return Color(int.parse('FF$hexColor', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 75,
          height: 70,
          decoration: BoxDecoration(
            color: _parseColor(backgroundColor),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).primaryColor
                  : Colors.grey.withValues(alpha: 0.3),
              width: isSelected ? 3 : 1.5,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Theme.of(context).primaryColor
                          .withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Aa',
                style: TextStyle(
                  color: _parseColor(textColor),
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: _parseColor(textColor),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorPicker extends StatelessWidget {
  final String label;
  final String color;
  final ValueChanged<String> onColorChanged;

  const _ColorPicker({
    required this.label,
    required this.color,
    required this.onColorChanged,
  });

  Color _parseColor(String hex) {
    final hexColor = hex.replaceAll('#', '');
    return Color(int.parse('FF$hexColor', radix: 16));
  }

  String _colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  }

  void _showColorPickerDialog(BuildContext context) {
    Color selectedColor = _parseColor(color);

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(context.l10n.select_label_color(label)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _colorOption(context, Colors.white, selectedColor),
                    _colorOption(context, Colors.black, selectedColor),
                    _colorOption(
                      context,
                      const Color(0xFF292832),
                      selectedColor,
                    ),
                    _colorOption(
                      context,
                      const Color(0xFFF5E6D3),
                      selectedColor,
                    ),
                    _colorOption(
                      context,
                      const Color(0xFF5F4B32),
                      selectedColor,
                    ),
                    _colorOption(
                      context,
                      const Color(0xFFCCCCCC),
                      selectedColor,
                    ),
                    _colorOption(context, Colors.grey[800]!, selectedColor),
                    _colorOption(context, Colors.grey[300]!, selectedColor),
                    _colorOption(context, Colors.brown[100]!, selectedColor),
                    _colorOption(context, Colors.blue[100]!, selectedColor),
                    _colorOption(context, Colors.green[100]!, selectedColor),
                    _colorOption(context, Colors.amber[100]!, selectedColor),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.cancel),
            ),
          ],
        );
      },
    );
  }

  Widget _colorOption(
    BuildContext context,
    Color optionColor,
    Color selectedColor,
  ) {
    final isSelected = optionColor.toARGB32() == selectedColor.toARGB32();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          onColorChanged(_colorToHex(optionColor));
          Navigator.of(context).pop();
        },
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: optionColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? Theme.of(context).primaryColor : Colors.grey,
              width: isSelected ? 3 : 1.5,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Theme.of(context).primaryColor
                          .withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: isSelected
              ? Icon(
                  Icons.check_circle_rounded,
                  size: 26,
                  color: optionColor.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showColorPickerDialog(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(
              color: Colors.grey.withValues(alpha: 0.3),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Theme.of(context).primaryColor.withValues(alpha: 0.03),
                Colors.transparent,
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _parseColor(color),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.grey.withValues(alpha: 0.5),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      color,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[600],
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.palette_outlined,
                color: Theme.of(context).primaryColor.withValues(alpha: 0.7),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlignButton extends StatelessWidget {
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _AlignButton({
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).primaryColor.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).primaryColor
                  : Colors.grey.withValues(alpha: 0.3),
              width: isSelected ? 2 : 1.5,
            ),
          ),
          child: Icon(
            icon,
            size: 22,
            color: isSelected
                ? Theme.of(context).primaryColor
                : Theme.of(context).iconTheme.color,
          ),
        ),
      ),
    );
  }
}
