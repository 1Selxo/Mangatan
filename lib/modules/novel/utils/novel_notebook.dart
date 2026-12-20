import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:mangayomi/services/reading_profiles.dart';

import 'novel_text.dart';

const noteColors = ['#ffd580', '#abeab4', '#9bdaff', '#fbb3d1', '#d4bdff'];

class NovelNote {
  const NovelNote(
    this.chapter,
    this.label,
    this.range,
    this.quote,
    this.note,
    this.color,
  );
  final int chapter;
  final String label;
  final NovelTextRange range;
  final String quote;
  final String note;
  final int color;
  Map<String, Object> toJson() => {
    'id': chapter,
    'name': label,
    'p': range.paragraph,
    's': range.start,
    'e': range.end,
    'text': quote,
    'note': note,
    'color': color,
  };
  factory NovelNote.read(Map row) => NovelNote(
    row['id'],
    row['name'],
    (paragraph: row['p'], start: row['s'], end: row['e']),
    row['text'],
    row['note'],
    row['color'],
  );

  NovelTextRange? locate(NovelText text) {
    if (range.paragraph >= 0 && range.paragraph < text.paragraphs.length) {
      final line = text.paragraphs[range.paragraph];
      if (range.start >= 0 &&
          range.end <= line.length &&
          range.end >= range.start &&
          line.substring(range.start, range.end) == quote) {
        return range;
      }
    }
    final matches = text.find(quote);
    return matches.length == 1 ? matches.single : null;
  }
}

class NovelNotebook {
  NovelNotebook(this.profile, {String? archive})
    : storageKey = archive == null
          ? 'notes'
          : 'epub-notes.${sha256.convert(utf8.encode(archive))}';

  // An archive can appear as multiple navigation chapters, and one series
  // can have many archives. All chapter routes in one volume share a notebook.
  final String storageKey;
  final ReadingProfile profile;
  List<NovelNote> get entries =>
      (jsonDecode(profile.get(storageKey, '[]')) as List)
          .whereType<Map>()
          .map(NovelNote.read)
          .toList();
  Future<void> update(NovelNote value, {bool remove = false}) {
    final records = entries
      ..removeWhere(
        (n) => n.chapter == value.chapter && n.range == value.range,
      );
    if (!remove) records.add(value);
    return profile.set(storageKey, jsonEncode(records));
  }

  String annotate(String source, int? chapter, {bool fullDocument = false}) {
    final notes = entries
        .where((n) => fullDocument || n.chapter == chapter)
        .toList();
    if (notes.isEmpty) return source;
    final doc = NovelText(source);
    return doc.decorate({
      for (final entry in notes)
        ?entry.locate(doc):
            noteColors[entry.color.clamp(0, noteColors.length - 1)],
    }, fullDocument: fullDocument);
  }
}

/// Maps native offsets back to the original text after pronunciation edits.
class SpokenText {
  SpokenText(this.value, this._offsets);
  final String value;
  final List<int> _offsets;
  int original(int index) => _offsets[index.clamp(0, _offsets.length - 1)];
  factory SpokenText.replace(String text, String rules) {
    final substitutions = <String, String>{};
    for (final rule in rules.split('\n')) {
      final index = rule.indexOf('=');
      if (index <= 0) continue;
      final from = rule.substring(0, index).trim();
      final to = rule.substring(index + 1).trim();
      if (from.isNotEmpty && to.isNotEmpty) substitutions[from] = to;
    }
    final keys = substitutions.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final buffer = StringBuffer();
    final offsets = <int>[0];
    for (var i = 0; i < text.length;) {
      String? match;
      for (final key in keys) {
        if (text.startsWith(key, i)) {
          match = key;
          break;
        }
      }
      final length = match?.length ?? 1;
      final spoken = substitutions[match] ?? text[i];
      buffer.write(spoken);
      for (var n = 1; n <= spoken.length; n++) {
        offsets.add(i + (n * length ~/ spoken.length));
      }
      i += length;
    }
    return SpokenText(buffer.toString(), offsets);
  }
}

bool isDialogue(String paragraph) =>
    RegExp(r'^[「『“"«‘—]').hasMatch(paragraph.trimLeft());
