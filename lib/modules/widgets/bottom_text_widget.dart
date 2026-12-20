import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

class BottomTextWidget extends StatelessWidget {
  final bool isLoading;
  final String text;
  final bool isComfortableGrid;
  final double? fontSize;
  final int? maxLines;
  final Color? textColor;
  final bool? isTorrent;
  final Widget? trailing;
  final Widget? footer;
  const BottomTextWidget({
    super.key,
    required this.text,
    this.isLoading = false,
    this.isComfortableGrid = false,
    this.fontSize,
    this.trailing,
    this.footer,
    this.maxLines = 2,
    this.textColor,
    this.isTorrent = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final lines = isTorrent! ? 8 : maxLines;
    if (isComfortableGrid) {
      // Under the cover, on the page's own ground.
      return Padding(
        padding: const EdgeInsetsDirectional.only(
          start: ShioriSpace.s4,
          bottom: ShioriSpace.s4,
        ),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height:
                    MediaQuery.textScalerOf(context)
                        .scale(fontSize ?? tokens.text.card.fontSize!) *
                    1.25 *
                    (lines ?? 2),
                child: Text(
                  text,
                  style: tokens.text.card.copyWith(
                    fontSize: fontSize,
                    height: 1.25,
                    color: textColor ?? tokens.color.fg,
                  ),
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // Keep resume and any source badge in the same layout as the label.
    // A hidden resume action takes no width and long titles cannot run
    // under an interactive button.
    return Positioned.fill(
      child: Stack(
        alignment: AlignmentDirectional.bottomStart,
        children: [
          if (!isLoading)
            FractionallySizedBox(
              widthFactor: 1,
              heightFactor: isTorrent! ? 1 : .33,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, ShioriScrim.underText],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 6, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: 2,
                      bottom: 2,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            text,
                            style: tokens.text.card.copyWith(
                              fontSize: fontSize,
                              color: textColor ?? Colors.white,
                              height: 1.25,
                              shadows: const [
                                Shadow(color: Colors.black, blurRadius: 4),
                              ],
                            ),
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ?footer,
                      ],
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
