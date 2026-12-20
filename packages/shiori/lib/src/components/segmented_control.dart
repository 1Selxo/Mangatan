import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'badge.dart';

/// One choice in a [ShioriSegmentedControl].
class ShioriSegment<T> {
  const ShioriSegment({
    required this.value,
    required this.label,
    this.icon,
    this.badge = 0,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// What waits behind the segment, such as new updates; shown as a count
  /// after the label, and nothing at zero.
  final int badge;
}

/// A row of mutually exclusive choices that switch what the screen shows:
/// the media of a library, Updates or History, a setting for this series or
/// for all of them.
///
/// Every segment is a full target and says so to a screen reader, as a
/// button that is selected or not. The row takes the width it is given and
/// shares it equally, so it reads the same with two segments or four.
class ShioriSegmentedControl<T> extends StatelessWidget {
  const ShioriSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
  });

  final List<ShioriSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = ShioriMotion.of(context, ShioriMotion.fast);
    final index = segments.indexWhere((s) => s.value == selected);
    final count = segments.length;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Material(
          type: MaterialType.transparency,
          clipBehavior: Clip.antiAlias,
          shape: StadiumBorder(side: BorderSide(color: scheme.outline)),
          child: Stack(
            children: [
              if (index >= 0)
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: motion,
                    curve: ShioriMotion.standardCurve,
                    alignment: AlignmentDirectional(
                      count == 1 ? 0 : -1 + 2 * index / (count - 1),
                      0,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 1 / count,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final (i, segment) in segments.indexed)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : BorderDirectional(
                                  start: BorderSide(color: scheme.outline),
                                ),
                        ),
                        child: _Segment(
                          segment: segment,
                          selected: segment.value == selected,
                          motion: motion,
                          onTap: () {
                            if (segment.value != selected) {
                              onSelected(segment.value);
                            }
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.motion,
    required this.onTap,
  });

  final ShioriSegment<T> segment;
  final bool selected;
  final Duration motion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: tokens.density.minTarget,
            padding: const EdgeInsets.symmetric(horizontal: ShioriSpace.s8),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: ShioriSpace.s4,
              children: [
                if (segment.icon != null)
                  Icon(
                    segment.icon,
                    size: tokens.scaled(18),
                    fill: selected ? 1 : 0,
                    color: fg,
                  ),
                Flexible(
                  child: AnimatedDefaultTextStyle(
                    duration: motion,
                    curve: ShioriMotion.standardCurve,
                    style: tokens.text.row.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                    child: Text(
                      segment.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (segment.badge > 0)
                  ShioriBadge(segment.badge, kind: ShioriStatusKind.newChapter),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
