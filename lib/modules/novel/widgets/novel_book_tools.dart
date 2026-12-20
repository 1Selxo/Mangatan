import 'package:mangayomi/modules/reader_common/volume_page_turns.dart';

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/get_html_content.dart';

import 'package:mangayomi/src/rust/api/epub.dart';

import 'novel_dictionary_selection.dart';
import '../utils/novel_text.dart';
import '../utils/novel_notebook.dart';
import '../tts/novel_tts_service.dart';

typedef BookHit = ({int chapter, NovelTextRange range, String quote});

Future<NovelTextRange?> choosePassage(
  BuildContext context,
  NovelText text,
  String query,
) async {
  final found = text.find(query);
  if (found.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Select text within one paragraph.')),
    );
    return null;
  }
  if (found.length == 1) return found.single;
  return showModalBottomSheet<NovelTextRange>(
    context: context,
    builder: (context) => SafeArea(
      child: ListView.builder(
        itemCount: found.length,
        itemBuilder: (context, i) => ListTile(
          leading: Text('${i + 1}'),
          title: Text(text.sentenceAt(found[i])),
          onTap: () => Navigator.pop(context, found[i]),
        ),
      ),
    ),
  );
}

Future<void> editNote(
  BuildContext context,
  NovelNotebook notebook,
  NovelNote note, {
  bool existing = false,
}) async {
  if (!ReadingProfile.available) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Notes storage is unavailable. Check available space and restart Mangatan.',
        ),
      ),
    );
    return;
  }
  var color = note.color;
  var caption = note.note;
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('Highlight'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(note.quote, maxLines: 4, overflow: TextOverflow.ellipsis),
              Wrap(
                children: [
                  for (var i = 0; i < noteColors.length; i++)
                    IconButton(
                      tooltip: 'Color ${i + 1}',
                      onPressed: () => refresh(() => color = i),
                      style: IconButton.styleFrom(
                        backgroundColor: Color(
                          int.parse(
                            'ff${noteColors[i].substring(1)}',
                            radix: 16,
                          ),
                        ),
                      ),
                      icon: Icon(
                        Icons.check,
                        color: color == i ? Colors.black : Colors.transparent,
                      ),
                    ),
                ],
              ),
              TextFormField(
                initialValue: caption,
                minLines: 1,
                maxLines: 6,
                onChanged: (v) => caption = v,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
        ),
        actions: [
          if (existing)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: const Text('Delete'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null) {
    try {
      await notebook.update(
        NovelNote(
          note.chapter,
          note.label,
          note.range,
          note.quote,
          caption,
          color,
        ),
        remove: result == 'delete',
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save this change. Check available storage.',
            ),
          ),
        );
      }
    }
  }
}

class DownloadedBookSearch extends StatefulWidget {
  const DownloadedBookSearch({
    super.key,
    required this.chapters,
    required this.current,
    required this.text,
  });
  final List<Chapter> chapters;
  final Chapter current;
  final NovelText text;
  @override
  State<DownloadedBookSearch> createState() => _DownloadedBookSearchState();
}

class _DownloadedBookSearchState extends State<DownloadedBookSearch> {
  int _generation = 0;
  int _checked = 0;
  int _errors = 0;
  bool _running = false;
  final _hits = <({String name, String detail, BookHit hit})>[];
  Future<void> _search(String query) async {
    final generation = ++_generation;
    setState(() {
      _checked = 0;
      _errors = 0;
      _hits.clear();
      _running = query.trim().isNotEmpty;
    });
    if (!_running) return;
    final storage = StorageProvider();
    try {
      final base = await storage.getMangaMainDirectory(widget.current);
      for (final chapter in widget.chapters) {
        if (!mounted || generation != _generation) return;
        if (chapter.id == null) continue;
        try {
          NovelText? text;
          if (chapter.id == widget.current.id) {
            text = widget.text;
          } else if (base != null) {
            final dir = await storage.getMangaChapterDirectory(
              chapter,
              mangaMainDirectory: base,
            );
            if (dir == null || !await dir.exists()) continue;
            await for (final file in dir.list()) {
              if (file is File && file.path.toLowerCase().endsWith('.html')) {
                text = NovelText(
                  buildExtensionReaderHtml(await file.readAsString()),
                );
                break;
              }
            }
          }
          if (!mounted || generation != _generation) return;
          if (text == null) continue;
          _checked++;
          final results = text.find(query);
          for (final r in results) {
            final line = text.paragraphs[r.paragraph];
            _hits.add((
              name: chapter.name ?? '',
              detail: text.sentenceAt(r),
              hit: (
                chapter: chapter.id!,
                range: r,
                quote: line.substring(r.start, r.end),
              ),
            ));
          }
          if (_checked % 5 == 0 || results.isNotEmpty) setState(() {});
        } on FileSystemException {
          _errors++;
        } on FormatException {
          _errors++;
        }
      }
    } catch (_) {
      if (generation == _generation) _errors++;
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _running = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Search downloaded chapters')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
              decoration: const InputDecoration(
                hintText: 'Enter text and press Search',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (_running) const LinearProgressIndicator(),
          Text(
            '${_hits.length} matches · $_checked chapters${_errors > 0 ? " · $_errors unreadable" : ""}',
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _hits.length,
              itemBuilder: (ctx, i) {
                final entry = _hits[i];
                return ListTile(
                  title: Text(entry.name),
                  subtitle: Text(
                    entry.detail,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(ctx, entry.hit),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

const novelThemes = <String, (String, String)>{
  'Paper': ('F7F2E8', '302B25'),
  'Night': ('171923', 'EDE9E4'),
  'E-ink': ('FFFFFF', '000000'),
};

class BookPreferences extends StatefulWidget {
  const BookPreferences({super.key, required this.profile});
  final ReadingProfile profile;
  @override
  State<BookPreferences> createState() => _BookPreferencesState();
}

class _BookPreferencesState extends State<BookPreferences> {
  ReadingProfile get profile => widget.profile;
  late final _rules = TextEditingController(text: profile.get('rules', ''));
  List<Map<String, String>> _voices = [];
  @override
  void initState() {
    super.initState();
    if (!Platform.isLinux) _loadVoices();
  }

  Future<void> _loadVoices() async {
    try {
      final list = await NovelTtsService.instance.getVoices();
      final items = <String, Map<String, String>>{};
      for (final row in list.whereType<Map>()) {
        if (row['name'] is String && row['locale'] is String) {
          items['${row["name"]} • ${row["locale"]}'] = {
            'name': row['name'],
            'locale': row['locale'],
          };
        }
      }
      if (mounted) setState(() => _voices = items.values.toList());
    } catch (_) {
      /* Some platforms do not expose installed voices. */
    }
  }

  @override
  void dispose() {
    _rules.dispose();
    super.dispose();
  }

  Widget _voice(String title, String key) {
    final label = profile.get(key, const <dynamic, dynamic>{});
    return ListTile(
      title: Text(title),
      subtitle: Text(label['name']?.toString() ?? 'Default'),
      trailing: const Icon(Icons.arrow_drop_down),
      onTap: () async {
        final selected = await showModalBottomSheet<int>(
          context: context,
          builder: (ctx) => SafeArea(
            child: ListView.builder(
              itemCount: _voices.length + 1,
              itemBuilder: (ctx, i) => ListTile(
                title: Text(
                  i == 0
                      ? 'Default'
                      : '${_voices[i - 1]["name"]} • ${_voices[i - 1]["locale"]}',
                ),
                onTap: () => Navigator.pop(ctx, i),
              ),
            ),
          ),
        );
        if (!mounted || selected == null) return;
        setState(() {
          unawaited(
            profile.set(key, selected == 0 ? null : _voices[selected - 1]),
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'This book',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final name in ['Default', ...novelThemes.keys])
                  ChoiceChip(
                    label: Text(name),
                    selected: profile.get('theme', 'Default') == name,
                    onSelected: (_) => setState(() {
                      unawaited(profile.set('theme', name));
                    }),
                  ),
              ],
            ),
            ListTile(
              title: Text(
                'Text size adjustment   ${profile.get('size', 0)} px',
              ),
              subtitle: Slider(
                min: -6,
                max: 16,
                divisions: 22,
                value: profile.get('size', 0).toDouble(),
                onChanged: (v) => setState(() {
                  unawaited(profile.set('size', v.round()));
                }),
              ),
            ),
            if (!Platform.isLinux) ...[
              _voice('Narration', 'narrator'),
              _voice('Quoted dialogue', 'dialogue'),
              TextField(
                controller: _rules,
                minLines: 3,
                maxLines: 8,
                onChanged: (v) => unawaited(profile.set('rules', v)),
                decoration: const InputDecoration(
                  labelText: 'Pronunciation dictionary',
                  hintText: 'Name = pronunciation',
                  helperText: 'One replacement per line. Applies next time speech starts.',
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class ParagraphReader extends StatefulWidget {
  const ParagraphReader({
    super.key,
    required this.text,
    required this.initial,
    required this.background,
    required this.style,
    required this.chapter,
    this.chapterUri,
    this.book,
    this.onHighlight,
    this.backwards = false,
    this.initialOffset = 0,
    this.profile,
  });
  final Chapter chapter;
  final Uri? chapterUri;
  final EpubNovel? book;
  final void Function(String, NovelTextRange?)? onHighlight;
  final bool backwards;
  final ReadingProfile? profile;
  final int initialOffset;
  final NovelText text;
  final int initial;
  final Color background;
  final TextStyle style;
  @override
  State<ParagraphReader> createState() => _ParagraphReaderState();
}

class _ParagraphReaderState extends State<ParagraphReader> {
  late int _index = widget.initial;
  late int _offset = widget.initialOffset;
  late int _limit = widget.profile?.get('paragraphLimit', 0) ?? 0;
  late bool _tapBlank = widget.profile?.get('paragraphBlank', false) ?? false;
  late bool _animate = widget.profile?.get('paragraphFade', false) ?? false;
  // The transcript maps to whole paragraphs. Don't hide part of a spoken cue.
  List<NovelTextRange> get _pages =>
      widget.text.pagesFor(_index, _locations.isEmpty ? _limit : 0);
  NovelTextRange get _visible {
    final pages = _pages;
    return pages.firstWhere((p) => _offset < p.end, orElse: () => pages.last);
  }

  mk.Player? _player;
  StreamSubscription<Duration>? _sub;
  StreamSubscription<bool>? _playingSub;
  List<AnimeSubtitleCue> _cues = [];
  final _locations = <int, int>{};
  bool _playing = false;
  bool _busy = false;
  int _delay = 0;
  Future<void> _attach() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = (await FilePicker.pickFile(
        dialogTitle: 'Select audiobook audio',
        type: FileType.audio,
      ))?.path;
      if (!mounted || path == null) return;
      final captions = (await FilePicker.pickFile(
        dialogTitle: 'Select a timed transcript',
        type: FileType.custom,
        allowedExtensions: ['srt', 'ass', 'vtt', 'ssa'],
      ))?.path;
      if (!mounted || captions == null) return;
      final cues = parseAnimeSubtitleContent(
        captions,
        await File(captions).readAsString(),
      );
      if (!mounted) return;
      final locations = alignCueParagraphs(widget.text.paragraphs, cues);
      if (locations.isEmpty) throw const FormatException();
      final player = _player ??= mk.Player();
      await player.open(mk.Media(File(path).uri.toString()), play: false);
      if (!mounted) return;
      _cues = cues;
      _locations
        ..clear()
        ..addAll(locations);
      _playingSub ??= player.stream.playing.listen((playing) {
        if (mounted && _playing != playing) setState(() => _playing = playing);
      });
      _sub ??= player.stream.position.listen((time) {
        final active = activeSubtitleCueIndex(
          cues: _cues,
          playbackPosition: time,
          subtitleDelayMs: _delay,
        );
        final paragraph = _locations[active];
        if (mounted && paragraph != null && paragraph != _index) {
          setState(() {
            _index = paragraph;
            _offset = 0;
          });
        }
      });
      await _jump(_index);
      if (mounted) setState(() => _playing = false);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Choose local audio, then a matching SRT, VTT or ASS transcript.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _jump(int i, {bool fromEnd = false}) async {
    setState(() {
      _index = i;
      _offset = fromEnd ? widget.text.paragraphs[i].length - 1 : 0;
    });
    for (final item in _locations.entries) {
      if (item.value == i) {
        await _player?.seek(
          subtitleCuePlaybackTime(_cues[item.key], subtitleDelayMs: _delay),
        );
        break;
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _playingSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  void _turn(bool forward) {
    final visible = _visible;
    if (forward && visible.end < widget.text.paragraphs[_index].length) {
      setState(() => _offset = visible.end);
      return;
    }
    if (!forward && visible.start > 0) {
      setState(() => _offset = visible.start - 1);
      return;
    }
    final next = _index + (forward ? 1 : -1);
    if (next >= 0 && next < widget.text.paragraphs.length) {
      _jump(next, fromEnd: !forward);
    }
  }

  @override
  Widget build(BuildContext context) =>
      VolumePageTurns(onTurn: _turn, child: _page(context));

  Widget _page(BuildContext context) {
    final visible = _visible;
    final text = widget.text.paragraphs[_index]
        .substring(visible.start, visible.end)
        .trimRight();
    final pages = _pages;
    final part = pages.length <= 1
        ? ''
        : ' · ${pages.indexOf(visible) + 1}/${pages.length}';
    return Scaffold(
      backgroundColor: widget.background,
      appBar: AppBar(
        leading: CloseButton(onPressed: () => Navigator.pop(context, visible)),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${_index + 1} / ${widget.text.paragraphs.length}$part'),
        ),
        actions: [
          IconButton(
            tooltip: 'Add audio, then timed subtitles',
            onPressed: _busy ? null : _attach,
            icon: const Icon(Icons.library_music_outlined),
          ),
          PopupMenuButton<int>(
            tooltip: 'Paragraph options',
            onSelected: (value) {
              setState(() {
                if (value == -1) {
                  _tapBlank = !_tapBlank;
                  widget.profile?.set('paragraphBlank', _tapBlank);
                } else if (value == -2) {
                  _animate = !_animate;
                  widget.profile?.set('paragraphFade', _animate);
                } else {
                  _offset = visible.start;
                  _limit = value;
                  widget.profile?.set('paragraphLimit', value);
                }
              });
            },
            itemBuilder: (context) => [
              CheckedPopupMenuItem(
                value: -1,
                checked: _tapBlank,
                child: const Text('Tap blank space to advance'),
              ),
              CheckedPopupMenuItem(
                value: -2,
                checked: _animate,
                child: const Text('Fade in text'),
              ),
              const PopupMenuDivider(),
              if (_locations.isEmpty)
                for (final limit in [0, 1, 2, 3, 5])
                  CheckedPopupMenuItem(
                    value: limit,
                    checked: _limit == limit,
                    child: Text(
                      limit == 0
                          ? 'Whole paragraph'
                          : limit == 1
                          ? '1 sentence per page'
                          : '$limit sentences per page',
                    ),
                  )
              else
                const PopupMenuItem(
                  enabled: false,
                  child: Text('Audio follows whole paragraphs'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _tapBlank ? () => _turn(true) : null,
                onHorizontalDragEnd: (event) {
                  final velocity = event.primaryVelocity ?? 0;
                  if (velocity.abs() < 150) return;
                  final forward = (velocity < 0) != widget.backwards;
                  _turn(forward);
                },
                child: Center(
                  child: SingleChildScrollView(
                    key: ValueKey(visible),
                    primary: false,
                    padding: const EdgeInsets.all(24),
                    child: NovelDictionarySelection(
                      chapter: widget.chapter,
                      chapterUri: widget.chapterUri,
                      book: widget.book,
                      text: widget.text,
                      contextFor: (_) async => text,
                      onHighlight: widget.onHighlight == null
                          ? null
                          : (query) {
                              final found = widget.text
                                  .find(query)
                                  .where(
                                    (r) =>
                                        r.paragraph == _index &&
                                        r.start >= visible.start &&
                                        r.end <= visible.end,
                                  );
                              widget.onHighlight!(
                                query,
                                found.length == 1 ? found.first : null,
                              );
                            },
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin:
                              _animate &&
                                  !MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 1,
                          end: 1,
                        ),
                        duration: const Duration(milliseconds: 160),
                        builder: (_, opacity, child) =>
                            Opacity(opacity: opacity, child: child),
                        child: Text(text, style: widget.style),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_locations.isNotEmpty)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Move text 250 ms earlier',
                          onPressed: () => setState(() => _delay -= 250),
                          icon: const Icon(Icons.remove),
                        ),
                        Flexible(child: Text('Text offset  $_delay ms')),
                        IconButton(
                          tooltip: 'Move text 250 ms later',
                          onPressed: () => setState(() => _delay += 250),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        tooltip: 'Previous paragraph',
                        onPressed: _index > 0 || visible.start > 0
                            ? () => _turn(false)
                            : null,
                        icon: const Icon(Icons.skip_previous),
                      ),
                      if (_locations.isNotEmpty)
                        IconButton(
                          tooltip: _playing ? 'Pause audio' : 'Play audio',
                          onPressed: () async {
                            await _player?.playOrPause();
                            if (mounted) {
                              setState(() => _playing = _player!.state.playing);
                            }
                          },
                          icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                        ),
                      Flexible(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context, visible),
                          child: const Text(
                            'Read from here',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next paragraph',
                        onPressed:
                            _index + 1 < widget.text.paragraphs.length ||
                                visible.end <
                                    widget.text.paragraphs[_index].length
                            ? () => _turn(true)
                            : null,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Map<int, int> alignCueParagraphs(
  List<String> paragraphs,
  List<AnimeSubtitleCue> cues,
) {
  String normalize(String s) =>
      s.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').toLowerCase();
  final lines = paragraphs.map(normalize).toList();
  final matches = <int, int>{};
  var index = 0;
  var offset = 0;
  for (var i = 0; i < cues.length; i++) {
    final text = normalize(cues[i].text);
    if (text.isEmpty) continue;
    for (var p = index; p < lines.length; p++) {
      final start = lines[p].indexOf(text, p == index ? offset : 0);
      if (start < 0) continue;
      matches[i] = p;
      index = p;
      offset = start + text.length;
      break;
    }
  }
  return matches;
}
