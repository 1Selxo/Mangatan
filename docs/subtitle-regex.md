# Filtering anime subtitles

Open **REGEX** from the player’s subtitle track sheet or subtitle list. You
can also search Settings for **Subtitle regex** under **Subtitles & Jimaku**.
The preview uses the current cue when available. Changes are saved on this
device and take effect during playback, including while paused.

The six presets follow [Chimahon’s subtitle filters](https://github.com/Chimahon/chimahon/blob/dbfeb8d945227898b8eb3285e9845c971dc31e10/app/src/main/java/eu/kanade/tachiyomi/ui/player/utils/SubtitleRegexFilters.kt).
They remove speaker names in parentheses, text in square brackets, text in
braces, uppercase lines, or music markers. The remaining lines of each cue
can be joined into one line.

Enable **custom regex** to remove matches from each cue. Mangatan uses Dart
regular expressions with Unicode and multiline matching. A leading `(?i)`
ignores case and `(?s)` lets a dot match line breaks. Java-specific patterns
may need changes. An invalid expression shows a warning and is ignored.

| Pattern | Effect |
| --- | --- |
| `(?i)^note\s*:\s*` | Removes a leading “Note:” regardless of case |
| `【[^】]*】` | Removes text between Japanese corner brackets |
| `^[^：\n]{1,12}：\s*` | Removes a short speaker label followed by a full-width colon |

The overlay, dictionary lookup, and searchable cue list use the cleaned
text. Hidden cues keep their original timestamps in the source track.
Choose **None** to restore the original lines and keep your custom pattern
for later. The source file stays unchanged. Bitmap subtitles and text
burned into video have no text layer to filter.
