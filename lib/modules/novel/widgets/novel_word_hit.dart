import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_ruby.dart';

/// A lookup starts at the glyph under the pointer. Hoshi chooses how many
/// characters match, including across inline styles and ruby pairs.
class NovelWordHit {
  NovelWordHit._(
    this.query,
    this.sentence,
    this.anchor,
    this._paragraph,
    this._start,
    this._offsets,
  );

  final String query;
  final String sentence;
  final Rect anchor;
  final RenderParagraph _paragraph;
  final int _start;
  final List<int> _offsets;

  // Like the EPUB reader, keep enough following text for inflected forms.
  static final _word = RegExp(
    r'[\p{L}\p{N}][\p{L}\p{M}\p{N}]{0,31}',
    unicode: true,
  );
  static final _latin = RegExp(r'[a-zA-Z]');

  static NovelWordHit? at(RenderBox root, Offset global) {
    final result = BoxHitTestResult();
    root.hitTest(result, position: root.globalToLocal(global));
    final targets = result.path.map((entry) => entry.target);
    if (targets.whereType<TextSpan>().any((span) => span.recognizer != null)) {
      return null;
    }
    final paragraph = targets.whereType<RenderParagraph>().firstOrNull;
    if (paragraph == null) return null;
    final local = paragraph.globalToLocal(global);
    final caret = paragraph.getPositionForOffset(local).offset;
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);

    // Flutter returns the nearest caret, including in an empty line or margin.
    // Only accept a box that actually contains the pointer.
    for (var offset in [caret, caret - 1]) {
      if (offset < 0 || offset >= text.length) continue;
      if (offset > 0 && TextPainter.isLowSurrogate(text.codeUnitAt(offset))) {
        offset--;
      }
      final end = offset + text.substring(offset).characters.first.length;
      final box = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: end),
          )
          .map((box) => box.toRect())
          .where((box) => box.contains(local))
          .firstOrNull;
      if (box == null) continue;
      final anchor = MatrixUtils.transformRect(
        paragraph.getTransformTo(null),
        box,
      );

      // A ruby base has its own RenderParagraph. Resume in its containing
      // paragraph so 食<rt>た</rt>べた still looks up 食べた with its sentence.
      for (final target in targets.whereType<RenderBox>()) {
        final data = target.parentData;
        if (data is TextParentData && data.span is NovelRubySpan) {
          final ruby = data.span as NovelRubySpan;
          return _fromParagraph(
            target.parent! as RenderParagraph,
            anchor,
            text == ruby.base ? offset : 0,
            ruby,
          );
        }
      }
      return _fromParagraph(paragraph, anchor, offset, null);
    }
    return null;
  }

  static NovelWordHit? _fromParagraph(
    RenderParagraph paragraph,
    Rect anchor,
    int offset,
    NovelRubySpan? tappedRuby,
  ) {
    final buffer = StringBuffer();
    final offsets = <int>[];
    var rendered = 0;
    int? start;
    paragraph.text.visitChildren((span) {
      if (span is TextSpan) {
        final text = span.text ?? '';
        if (tappedRuby == null &&
            offset >= rendered &&
            offset < rendered + text.length) {
          start = buffer.length + offset - rendered;
        }
        buffer.write(text);
        for (var i = 0; i < text.length; i++) {
          offsets.add(rendered++);
        }
      } else {
        if (span is NovelRubySpan) {
          if (identical(span, tappedRuby)) start = buffer.length + offset;
          buffer.write(span.base);
          offsets.addAll(List.filled(span.base.length, rendered));
        } else if (span is! WidgetSpan ||
            span.child is! SizedBox ||
            (span.child as SizedBox).width != 0) {
          buffer.write('\n');
          offsets.add(rendered);
        }
        rendered++;
      }
      return true;
    });
    final text = buffer.toString();
    var index = start ?? -1;
    if (index < 0 || index >= text.length) return null;
    if (_latin.hasMatch(text[index])) {
      while (index > 0 && _latin.hasMatch(text[index - 1])) {
        index--;
      }
    }
    final match = _word.matchAsPrefix(text, index);
    if (match == null) return null;
    return NovelWordHit._(
      match[0]!,
      NovelText.sentenceIn(text, index, match.end),
      anchor,
      paragraph,
      index,
      offsets,
    );
  }

  List<Rect> highlightBoxes(RenderBox root, int length) {
    if (!_paragraph.attached || length <= 0) return const [];
    final end = _start + length.clamp(1, query.length);
    final transform = _paragraph.getTransformTo(root);
    return _paragraph
        .getBoxesForSelection(
          TextSelection(
            baseOffset: _offsets[_start],
            extentOffset: _offsets[end - 1] + 1,
          ),
        )
        .map((box) => MatrixUtils.transformRect(transform, box.toRect()))
        .toList();
  }
}
