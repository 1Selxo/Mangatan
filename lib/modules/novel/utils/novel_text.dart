import 'dart:math' as math;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// Positions are UTF-16 offsets within the visible text of a paragraph, the
/// same units that Flutter TTS uses for its word progress callbacks.
typedef NovelTextRange = ({int paragraph, int start, int end});

/// One reading order for chapter search, dictionary context and speech.
/// Inline tags are transparent. Ruby readings and fallback parentheses remain
/// in the document for display but never duplicate the text in the index.
class NovelText {
  NovelText(String source) : _document = html.parse(source) {
    _visit(_body);
    _flush();
  }

  final Document _document;
  late final Element _body = _document.body ?? Element.tag('body');
  final _runs = <List<Text>>[];
  final _current = <Text>[];
  final paragraphs = <String>[];

  static const blockTags = {
    'address',
    'article',
    'aside',
    'blockquote',
    'br',
    'dd',
    'div',
    'dt',
    'figcaption',
    'figure',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'li',
    'p',
    'pre',
    'section',
    'td',
    'th',
    'tr',
  };
  static const ignoredTags = {
    'rt',
    'rp',
    'rtc',
    'script',
    'style',
    'template',
    'noscript',
    'iframe',
  };
  static final _hidden = RegExp(
    r'(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden)\b',
    caseSensitive: false,
  );

  void _visit(Node node) {
    if (node is Text) {
      _current.add(node);
      return;
    }
    if (node is! Element ||
        ignoredTags.contains(node.localName) ||
        node.attributes.containsKey('hidden') ||
        node.attributes['aria-hidden'] == 'true' ||
        _hidden.hasMatch(node.attributes['style'] ?? '')) {
      return;
    }
    final breaks = blockTags.contains(node.localName);
    if (breaks) _flush();
    for (final child in node.nodes) {
      _visit(child);
    }
    if (breaks) _flush();
  }

  void _flush() {
    if (_current.isEmpty) return;
    final value = _current.map((node) => node.text).join().trim();
    if (value.isNotEmpty) {
      _runs.add(_current.toList());
      paragraphs.add(value);
    }
    _current.clear();
  }

  List<NovelTextRange> find(String query) {
    if (query.trim().isEmpty) return const [];
    final pattern = RegExp(
      RegExp.escape(query.trim()),
      caseSensitive: false,
      unicode: true,
    );
    return [
      for (var i = 0; i < paragraphs.length; i++)
        for (final match in pattern.allMatches(paragraphs[i]))
          (paragraph: i, start: match.start, end: match.end),
    ];
  }

  // Keep punctuation and closing quotes together. The ranges remain in the
  // original UTF-16 coordinate space for highlights and returning to the book.
  static final _sentenceEnd = RegExp(
    r'''(?:[。！？!?]+|[.]+(?=\s|$|[”’"」』]))[」』”’"）】]*\s*''',
  );

  List<NovelTextRange> pagesFor(int paragraph, int sentenceLimit) {
    final text = paragraphs[paragraph];
    final pages = <NovelTextRange>[];
    var start = 0;
    if (sentenceLimit > 0) {
      var count = 0;
      for (final match in _sentenceEnd.allMatches(text)) {
        if (++count < sentenceLimit) continue;
        pages.add((paragraph: paragraph, start: start, end: match.end));
        start = match.end;
        count = 0;
      }
    }
    if (start < text.length) {
      pages.add((paragraph: paragraph, start: start, end: text.length));
    }
    return pages;
  }

  static final _boundary = RegExp(r'[。！？!?\n]|\.(?=\s|$)');
  static final _closing = RegExp(r'[」』”’）】"!?。！？]');

  /// A selection alone has no DOM position. Avoid assigning the wrong
  /// sentence to a mined card when the same term occurs several times.
  String sentenceAt(NovelTextRange hit) {
    return sentenceIn(paragraphs[hit.paragraph], hit.start, hit.end);
  }

  String sentenceFor(String selection) {
    if (selection.isEmpty) return selection;
    String? sentence;
    for (final text in paragraphs) {
      final start = text.indexOf(selection);
      if (start < 0) continue;
      if (sentence != null || text.indexOf(selection, start + 1) >= 0) {
        return selection;
      }
      sentence = sentenceIn(text, start, start + selection.length);
    }
    return sentence ?? selection;
  }

  static String sentenceIn(String text, int start, int end) {
    var left = 0;
    for (final m in _boundary.allMatches(text.substring(0, start))) {
      left = m.end;
    }
    while (left < start && _closing.hasMatch(text[left])) {
      left++;
    }
    var right = text.indexOf(_boundary, end);
    if (right == -1) right = text.length;
    while (right < text.length && _closing.hasMatch(text[right])) {
      right++;
    }
    if (right < text.length && text[right] == '.') right++;
    return text.substring(left, right).trim();
  }

  /// Work from the end of each node so ranges never move underneath us.
  String decorate(
    Map<NovelTextRange, String> marks, {
    bool fullDocument = false,
  }) {
    for (var i = 0; i < _runs.length; i++) {
      final matches = marks.entries.where((m) => m.key.paragraph == i).toList()
        ..sort((a, b) => b.key.start.compareTo(a.key.start));
      if (matches.isEmpty) continue;
      final raw = _runs[i].map((n) => n.text).join();
      var offset = raw.trimLeft().length - raw.length;
      for (final node in _runs[i]) {
        final original = node.text;
        var right = original.length;
        final parent = node.parent!;
        final at = parent.nodes.indexOf(node) + 1;
        for (final mark in matches) {
          final start = math.max(0, mark.key.start - offset);
          final end = math.min(right, mark.key.end - offset);
          if (end <= start) continue;
          if (end < right) {
            parent.nodes.insert(at, Text(original.substring(end, right)));
          }
          parent.nodes.insert(
            at,
            Element.tag('span')
              ..attributes['data-reader-note'] = ''
              ..attributes['style'] =
                  'background-color: ${mark.value} !important; color: #171717 !important;'
              ..text = original.substring(start, end),
          );
          right = start;
        }
        if (right != original.length) node.text = original.substring(0, right);
        offset += original.length;
      }
    }
    if (fullDocument) return _document.outerHtml;
    return _body.innerHtml;
  }

  /// Mark one result in a fresh document. A separate zero-width widget
  /// gives Flutter an exact scroll target even inside a very long paragraph.
  String highlight(NovelTextRange range, {bool speech = false}) {
    final index = range.paragraph;
    if (index < 0 || index >= _runs.length) return _body.innerHtml;
    final nodes = _runs[index];
    final raw = nodes.map((node) => node.text).join();
    final leading = raw.length - raw.trimLeft().length;
    var offset = -leading;
    var anchored = false;
    for (final node in nodes) {
      final value = node.text;
      final start = math.max(0, range.start - offset);
      final end = math.min(value.length, range.end - offset);
      final anchor =
          !anchored && value.length + offset > (speech ? 0 : range.start);
      offset += value.length;
      if (!speech && start >= end) continue;
      final parent = node.parent!;
      final at = parent.nodes.indexOf(node);
      node.remove();
      final container = Element.tag('span');
      parent.nodes.insert(at, container);
      if (speech) {
        container.attributes['data-tts-index'] = '$index';
        container.attributes['data-tts-active'] = 'true';
      }
      if (anchor && speech) {
        container.append(Element.tag('novel-position'));
        anchored = true;
      }
      if (start >= end) {
        container.append(Text(value));
        continue;
      }
      if (start > 0) container.append(Text(value.substring(0, start)));
      if (anchor && !speech) {
        container.append(Element.tag('novel-position'));
        anchored = true;
      }
      final mark = Element.tag('span')
        ..attributes[speech ? 'data-tts-word' : 'data-novel-match'] = 'true'
        ..text = value.substring(start, end);
      container.append(mark);
      if (end < value.length) container.append(Text(value.substring(end)));
    }
    return _body.innerHtml;
  }
}

/// Flutter HTML reserves space for ruby even when the rt tag is hidden.
/// Unwrap the base nodes to remove the gap while preserving inline styling.
String withoutNovelReadings(String source) {
  final body = html.parse(source).body ?? Element.tag('body');
  for (final note in body.querySelectorAll('rt, rp, rtc')) {
    note.remove();
  }
  for (final ruby in body.querySelectorAll('ruby')) {
    final parent = ruby.parent!;
    final at = parent.nodes.indexOf(ruby);
    final base = ruby.nodes.toList();
    ruby.remove();
    parent.nodes.insertAll(at, base);
  }
  return body.innerHtml;
}
