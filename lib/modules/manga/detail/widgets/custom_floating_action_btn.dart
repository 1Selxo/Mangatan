import 'package:material_ui/material_ui.dart';

class CustomFloatingActionBtn extends StatelessWidget {
  final bool isExtended;
  final VoidCallback onPressed;
  final String label;

  const CustomFloatingActionBtn({
    super.key,
    required this.isExtended,
    required this.onPressed,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 250);
    const curve = Curves.easeInOut;

    return AnimatedSize(
      duration: duration,
      curve: curve,
      alignment: Alignment.centerRight,
      child: FloatingActionButton.extended(
        tooltip: label,
        onPressed: onPressed,
        extendedIconLabelSpacing: 0,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 16),
        icon: const Icon(Icons.play_arrow_rounded, size: 24),
        label: AnimatedSwitcher(
          duration: duration,
          switchInCurve: curve,
          switchOutCurve: curve,
          transitionBuilder: (child, animation) {
            return SizeTransition(
              sizeFactor: animation,
              axis: Axis.horizontal,
              alignment: Alignment.centerLeft,
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: isExtended
              ? Padding(
                  key: const ValueKey('extended'),
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('collapsed')),
        ),
      ),
    );
  }
}
