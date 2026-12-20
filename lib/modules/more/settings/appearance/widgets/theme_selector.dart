import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/theme_mode_state_provider.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/flex_scheme_color_state_provider.dart';
import 'package:flutter/services.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class ThemeSelector extends ConsumerStatefulWidget {
  const ThemeSelector({super.key, this.contentPadding});
  final EdgeInsetsGeometry? contentPadding;

  @override
  ConsumerState<ThemeSelector> createState() => _ThemeSelectorState();
}

class _ThemeSelectorState extends ConsumerState<ThemeSelector> {
  static const _extent = 126.0;
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    final selected = ref.read(flexSchemeColorStateProvider).$2;
    final position = ThemeAA.pickerOrder.indexOf(selected);
    _scroll = ScrollController(
      initialScrollOffset: position > 1 ? (position - 1) * _extent : 0,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(
      flexSchemeColorStateProvider.select((t) => t.$2),
    );
    final dark = ref.watch(themeModeStateProvider);
    final text = context.shiori.text.row;
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(text.fontSize!) * 1.5;
    return SizedBox(
      height: 236 + labelHeight,
      child: ListView.builder(
        controller: _scroll,
        padding:
            widget.contentPadding ?? const EdgeInsets.symmetric(horizontal: 10),
        scrollDirection: Axis.horizontal,
        itemExtent: _extent,
        itemCount: ThemeAA.pickerOrder.length,
        itemBuilder: (context, position) {
          final index = ThemeAA.pickerOrder[position];
          final scheme = ThemeAA.schemes[index];
          final accents = dark ? scheme.dark : scheme.light;
          final palette = ThemeAA.paletteAt(index);
          final colors = dark ? palette?.dark : palette?.light;
          void select() => ref
              .read(flexSchemeColorStateProvider.notifier)
              .setTheme(accents, index);
          return _TvSwatchFocus(
            onSelect: select,
            child: Semantics(
              selected: selected == index,
              button: true,
              label: scheme.name,
              excludeSemantics: true,
              onTap: select,
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: select,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      _ThemePreview(
                        accents: accents,
                        colors: colors,
                        selected: selected == index,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        scheme.name,
                        style: text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A miniature cover, badges and navigation bar show how the palette is used.
class _ThemePreview extends StatelessWidget {
  const _ThemePreview({
    required this.accents,
    required this.colors,
    required this.selected,
  });
  final FlexSchemeColor accents;
  final ColorScheme? colors;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final neutrals = ShioriNeutrals.of(Theme.of(context).brightness);
    final fg = colors?.onSurface ?? neutrals.fg;
    final outline = colors?.outlineVariant ?? neutrals.outlineVariant;
    Widget block(Color color, {double? width, double height = 17}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
    );
    return AspectRatio(
      aspectRatio: 9 / 16,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            width: 4,
            color: selected ? accents.primary : outline,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: ColoredBox(
            color: colors?.surface ?? neutrals.ground,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(child: block(fg)),
                        const SizedBox(width: 6),
                        SizedBox.square(
                          dimension: 24,
                          child: selected
                              ? Icon(
                                  Symbols.check_circle_rounded,
                                  fill: 1,
                                  color: accents.primary,
                                  size: 24,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8, top: 2),
                  child: Container(
                    width: 48,
                    height: 72,
                    padding: const EdgeInsets.all(4),
                    alignment: AlignmentDirectional.topStart,
                    decoration: BoxDecoration(
                      color: outline,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final fill in [
                            accents.tertiary,
                            accents.secondary,
                          ])
                            ColoredBox(
                              color: fill,
                              child: const SizedBox(width: 12, height: 16),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  color: colors?.surfaceContainer ?? neutrals.base,
                  child: Row(
                    children: [
                      block(accents.primary, width: 17),
                      const SizedBox(width: 8),
                      Expanded(child: block(fg.withValues(alpha: .6))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps a theme swatch so a remote can focus it: an accent ring on focus and
/// select on OK. Off-TV it is a transparent pass-through.
class _TvSwatchFocus extends StatefulWidget {
  const _TvSwatchFocus({required this.child, required this.onSelect});
  final Widget child;
  final VoidCallback onSelect;

  @override
  State<_TvSwatchFocus> createState() => _TvSwatchFocusState();
}

class _TvSwatchFocusState extends State<_TvSwatchFocus> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    if (!isTv) return widget.child;
    return Focus(
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f && context.mounted && Scrollable.maybeOf(context) != null) {
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: ShioriMotion.standard,
          );
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                event.logicalKey == LogicalKeyboardKey.gameButtonA ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedContainer(
        duration: ShioriMotion.fast,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ShioriShape.cover),
          border: Border.all(
            color: _focused ? context.primaryColor : Colors.transparent,
            width: 3,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
