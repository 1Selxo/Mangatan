import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class GridViewWidget extends StatelessWidget {
  final ScrollController? controller;
  final int? itemCount;
  final bool reverse;
  final double childAspectRatio;
  final bool titleBelowCover;
  final Widget? Function(BuildContext, int) itemBuilder;
  final int? gridSize;
  const GridViewWidget({
    super.key,
    this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.reverse = false,
    this.childAspectRatio = coverAspect,
    this.titleBelowCover = false,
    this.gridSize,
  });

  @override
  Widget build(BuildContext context) {
    // CoverViewWidget reserves two pixels per side for the focus ring.
    // Together adjacent tiles have a 4 px gap and the outside inset is 8.
    final insets = EdgeInsets.all(isTv ? ShioriSpace.s12 : 6)
        .add(pageBottomInsets(context));
    final gap = isTv ? 10.0 : 0.0;
    return ColoredBox(
      color: context.shiori.color.ink0,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.maxWidth - insets.horizontal;
          final fixed = gridSize ?? 0;
          final columns = fixed > 0
              ? fixed
              : (isTv
                        ? (available / (150 + gap)).ceil()
                        : (available / (128 + ShioriSpace.s4)).floor())
                    .clamp(1, 1000);
          final width = (available - gap * (columns - 1)) / columns;
          final labelSize = MediaQuery.textScalerOf(context)
              .scale(context.shiori.text.card.fontSize!);
          return GridView.builder(
            padding: insets,
            controller: controller,
            reverse: reverse,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              childAspectRatio: childAspectRatio,
              mainAxisExtent: titleBelowCover
                  ? width / childAspectRatio + 8 + labelSize * 2.5
                  : null,
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
            ),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          );
        },
      ),
    );
  }
}
