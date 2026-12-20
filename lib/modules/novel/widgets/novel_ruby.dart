import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';

/// Keep the base available to the dictionary. Flutter represents the entire
/// ruby pair as one placeholder in the surrounding paragraph.
class NovelRubySpan extends WidgetSpan {
  const NovelRubySpan({required this.base, required super.child})
    : super(alignment: PlaceholderAlignment.bottom);

  final String base;
}

/// Flutter HTML expects a bare text node immediately before each rt.
/// Real novels also use rb, fallback parentheses or inline formatting, and
/// chapter search can add marks inside the base. Keep each pair together.
TagExtension novelRubyExtension(GlobalKey anchor) => TagExtension.inline(
  tagsToExtend: const {'ruby'},
  builder: (context) {
    final ruby = context.node as dom.Element;
    final style = context.styledElement!.style.generateTextStyle();
    final spans = <InlineSpan>[];
    final base = StringBuffer();
    var marked = false;
    var hasAnchor = false;
    void flush(String reading) {
      final text = base.toString().trim();
      if (text.isEmpty) return;
      final textStyle = marked
          ? style.copyWith(
              // shiori: Match the search highlight in the surrounding HTML.
              backgroundColor: Colors.amber.shade200,
              color: Colors.black,
            )
          : style;
      spans.add(
        NovelRubySpan(
          base: text,
          child: Column(
            key: hasAnchor ? anchor : null,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (reading.isNotEmpty)
                SelectionContainer.disabled(
                  child: Text(
                    reading,
                    style: style.copyWith(
                      fontSize: (style.fontSize ?? 16) * .55,
                      height: 1,
                    ),
                  ),
                ),
              Text(text, style: textStyle),
            ],
          ),
        ),
      );
      base.clear();
      marked = false;
      hasAnchor = false;
    }

    void visit(dom.Node node) {
      if (node is dom.Text) {
        base.write(node.text);
      } else if (node is dom.Element) {
        switch (node.localName) {
          case 'rp':
          case 'rtc':
            return;
          case 'rt':
            flush(node.text.trim());
            return;
          case 'novel-position':
            hasAnchor = true;
            return;
        }
        marked |=
            node.attributes.containsKey('data-novel-match') ||
            node.attributes.containsKey('data-tts-word');
        node.nodes.forEach(visit);
      }
    }

    ruby.nodes.forEach(visit);
    flush('');
    return TextSpan(children: spans);
  },
);
