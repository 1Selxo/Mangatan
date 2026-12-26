import 'dart:convert';

import 'package:charset/charset.dart'
    show Utf16BytesToCodeUnitsDecoder, hasUtf16Bom, hasUtf32Bom, shiftJis;

/// Some Japanese releases use UTF-16 or Shift JIS even for plain ASS files.
/// Leave unrecognized data to the player's own encoding detection.
({String text, bool isUtf8})? decodeSubtitleBytes(List<int> bytes) {
  if (hasUtf16Bom(bytes)) {
    // UTF-32 LE shares the UTF-16 LE prefix. Leave it and incomplete UTF-16
    // untouched instead of writing replacement characters into the file.
    if (hasUtf32Bom(bytes) || bytes.length.isOdd) return null;
    final units = Utf16BytesToCodeUnitsDecoder(bytes).decodeRest();
    final text = String.fromCharCodes(units);
    // Paired surrogates form a single rune outside this range.
    if (text.runes.any((rune) => rune >= 0xd800 && rune <= 0xdfff)) return null;
    return (text: text, isUtf8: false);
  }
  try {
    return (text: utf8.decode(bytes), isUtf8: true);
  } on FormatException {
    // Only try legacy encodings when strict UTF-8 decoding failed.
  }
  try {
    return (text: shiftJis.decode(bytes), isUtf8: false);
  } on FormatException {
    return null;
  } on RangeError {
    // charset's Shift JIS decoder reads past a truncated two-byte character.
    return null;
  }
}
