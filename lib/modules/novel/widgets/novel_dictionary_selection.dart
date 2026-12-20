import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:mangayomi/modules/mining/reader_lookup_trigger.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_popup_aim.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/modules/novel/widgets/novel_word_hit.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/src/rust/api/epub.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/services/mining/dictionary_profile_resolver.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/services/sync/chimahon_novel_progress_adapter.dart';

@visibleForTesting
bool novelSelectionShouldAutoLookup({
  required TargetPlatform platform,
  required PointerDeviceKind pointerKind,
  required String selectedText,
}) =>
    platform == TargetPlatform.linux &&
    pointerKind == PointerDeviceKind.mouse &&
    selectedText.trim().isNotEmpty;

MiningContext novelMiningContext(
  Chapter chapter,
  String sentence, {
  Uri? chapterUri,
  EpubNovel? book,
}) {
  final manga = chapter.manga.value;
  final source = manga?.sourceId == null
      ? null
      : isar.sources.getSync(manga!.sourceId!);
  final archivePath = chapter.archivePath ?? '';
  final progress = manga?.id == null || archivePath.isEmpty
      ? null
      : isar.epubBookProgress
            .filter()
            .mangaIdEqualTo(manga!.id!)
            .archivePathEqualTo(archivePath)
            .findFirstSync();
  final isLocalNovel = archivePath.isNotEmpty;
  return MiningContext(
    mediaType: MiningMediaType.novel,
    mangaId: isLocalNovel ? null : manga?.id,
    sourceId: isLocalNovel
        ? null
        : DictionaryProfileResolver.overrideIdForSource(source),
    sourceLanguage: isLocalNovel
        ? progress?.lang ?? book?.language ?? ''
        : DictionaryProfileResolver.sourceLanguageForSource(
            source,
            fallback: manga?.lang ?? '',
          ),
    novelId: isLocalNovel
        ? const ChimahonNovelProgressAdapter().stableLocalIdOrNull(
            progress,
            fallbackTitle: book?.name ?? '',
            fallbackAuthor: book?.author,
          )
        : null,
    sourceTitle: manga?.name ?? book?.name ?? '',
    chapterTitle: chapter.name ?? '',
    sentence: sentence,
    sourceUri: chapterUri ?? Uri.tryParse(chapter.archivePath ?? ''),
  );
}

/// The compatible layout retains native selection for long presses and drags.
/// Single taps use the same dictionary and mining context as the DOM reader.
class NovelDictionarySelection extends StatefulWidget {
  const NovelDictionarySelection({
    super.key,
    required this.chapter,
    required this.child,
    this.text,
    this.onHighlight,
    this.contextFor,
    this.chapterUri,
    this.book,
    this.onReaderTap,
    this.showLookup,
  });

  final Chapter chapter;
  final Uri? chapterUri;
  final EpubNovel? book;
  final ValueChanged<Offset>? onReaderTap;
  final Future<DictionaryPopupHandle?> Function(
    NovelWordHit hit,
    ValueChanged<int> onMatch,
    ValueChanged<bool>? onHover,
  )?
  showLookup;
  final Widget child;
  final NovelText? text;
  final ValueChanged<String>? onHighlight;
  final Future<String?> Function(String)? contextFor;

  @override
  State<NovelDictionarySelection> createState() =>
      NovelDictionarySelectionState();
}

class NovelDictionarySelectionState extends State<NovelDictionarySelection> {
  String _selectedText = '';
  Timer? _lookupDebounce;
  Offset? _lastPointerPosition;
  PointerDeviceKind _lastPointerKind = PointerDeviceKind.touch;
  String _lastAutomaticLookup = '';

  int _generation = 0;
  List<Rect> _highlight = const [];
  Offset? _pointer;
  Rect? _activeAnchor;
  Timer? _hoverTimer;
  Timer? _dismissTimer;
  bool _popupHovered = false;
  bool _hoverLookup = false;
  final _aim = DictionaryPopupAimGuard();

  @override
  void dispose() {
    _aim.dispose();
    _hoverTimer?.cancel();
    _dismissTimer?.cancel();
    _lookupDebounce?.cancel();
    super.dispose();
  }

  Future<void> _lookupAt(Offset anchor) async {
    final query = _selectedText.trim();
    if (query.isEmpty) return;

    ContextMenuController.removeAny();
    final sentence = widget.contextFor == null
        ? widget.text?.sentenceFor(query) ?? query
        : await widget.contextFor!(query);
    if (!mounted || sentence == null) return;
    await DictionaryLookupPopup.show(
      context: context,
      anchor: Rect.fromCenter(center: anchor, width: 1, height: 1),
      text: query,
      miningContext: _contextFor(sentence),
    );
  }

  MiningContext _contextFor(String sentence) => novelMiningContext(
    widget.chapter,
    sentence,
    chapterUri: widget.chapterUri,
    book: widget.book,
  );

  RenderBox get _box => context.findRenderObject()! as RenderBox;

  void _tap(TapUpDetails details) {
    final position = details.globalPosition;
    final mouse = details.kind == PointerDeviceKind.mouse;
    final lookup =
        !mouse ||
        readerLookupTriggerMatchesPointer(
          ReaderLookupTriggerState.trigger.value,
          kPrimaryButton,
          additionalLeftClick:
              ReaderLookupTriggerState.additionalLeftClick.value,
        );
    if (lookup && _scan(position)) return;
    if (!DictionaryLookupPopup.dismissActive()) {
      widget.onReaderTap?.call(position);
    }
  }

  bool _scan(Offset position, {bool hover = false}) {
    final hit = NovelWordHit.at(_box, position);
    if (hit == null) return false;
    _lookupDebounce?.cancel();
    _dismissTimer?.cancel();
    if (hit.anchor != _activeAnchor) unawaited(_present(hit, hover));
    return true;
  }

  Future<void> _present(NovelWordHit hit, bool hover) async {
    final generation = ++_generation;
    _activeAnchor = hit.anchor;
    _hoverLookup = hover;
    _popupHovered = false;
    ContextMenuController.removeAny();
    void onMatch(int length) {
      if (!mounted || generation != _generation) return;
      setState(() => _highlight = hit.highlightBoxes(_box, length));
    }

    void onHover(bool inside) {
      if (!mounted || generation != _generation) return;
      _popupHovered = inside;
      if (inside) {
        _dismissTimer?.cancel();
      } else if (_pointer == null) {
        _scheduleDismiss();
      }
    }

    final handle =
        await (widget.showLookup?.call(hit, onMatch, hover ? onHover : null) ??
            DictionaryLookupPopup.show(
              context: context,
              anchor: hit.anchor,
              text: hit.query,
              miningContext: _contextFor(hit.sentence),
              onMatchChanged: onMatch,
              onHoverChanged: hover ? onHover : null,
              dismissOnOutsideTap: !hover,
            ));
    await handle?.dismissed;
    if (!mounted || generation != _generation) return;
    _activeAnchor = null;
    _hoverLookup = false;
    if (_highlight.isNotEmpty) setState(() => _highlight = const []);
  }

  bool shiftLookup(bool active) {
    if (_pointer == null || ReaderOcrState.lookupOnHover.value) return false;
    if (active) _scan(_pointer!);
    return true;
  }

  void _scheduleDismiss() {
    _dismissTimer?.cancel();
    if (!_hoverLookup) return;
    _dismissTimer = Timer(const Duration(milliseconds: 250), () {
      if (!_popupHovered && _hoverLookup && !dictionaryPopupHoverFrozen()) {
        DictionaryLookupPopup.dismissActive();
      }
    });
  }

  void _hover(Offset position) {
    _pointer = position;
    if (!ReaderOcrState.lookupOnHover.value) {
      if (ReaderLookupTriggerState.trigger.value ==
              DictionaryLookupTrigger.shift &&
          HardwareKeyboard.instance.isShiftPressed) {
        _scan(position);
      }
      return;
    }
    _hoverTimer?.cancel();
    if (dictionaryPopupHoverFrozen() || _aim.defer(position, _hover)) return;
    _hoverTimer = Timer(const Duration(milliseconds: 45), () {
      if (!_scan(position, hover: true)) _scheduleDismiss();
    });
  }

  Future<void> _lookup(SelectableRegionState selectableRegionState) =>
      _lookupAt(selectableRegionState.contextMenuAnchors.primaryAnchor);

  void _selectionChanged(SelectedContent? selection) {
    _selectedText = selection?.plainText.trim() ?? '';
    _lookupDebounce?.cancel();
    if (_selectedText.isEmpty) {
      _lastAutomaticLookup = '';
      return;
    }
    if (!novelSelectionShouldAutoLookup(
      platform: defaultTargetPlatform,
      pointerKind: _lastPointerKind,
      selectedText: _selectedText,
    )) {
      return;
    }
    final query = _selectedText;
    if (query == _lastAutomaticLookup) return;
    _lookupDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _selectedText != query) return;
      _lastAutomaticLookup = query;
      final anchor =
          _lastPointerPosition ??
          Offset(
            MediaQuery.sizeOf(context).width / 2,
            MediaQuery.sizeOf(context).height / 2,
          );
      unawaited(_lookupAt(anchor));
    });
  }

  bool _isMiddleScan(PointerEvent event) =>
      event.kind == PointerDeviceKind.mouse &&
      event.buttons == kMiddleMouseButton &&
      ReaderLookupTriggerState.trigger.value ==
          DictionaryLookupTrigger.middleClick;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        _lastPointerPosition = event.position;
        _lastPointerKind = event.kind;
        _hoverTimer?.cancel();
        if (_isMiddleScan(event)) _scan(event.position);
      },
      onPointerMove: (event) {
        if (_isMiddleScan(event)) _scan(event.position);
      },
      child: SelectionArea(
        onSelectionChanged: _selectionChanged,
        contextMenuBuilder: (context, selectableRegionState) {
          final buttons = <ContextMenuButtonItem>[
            if (_selectedText.isNotEmpty)
              ContextMenuButtonItem(
                type: ContextMenuButtonType.lookUp,
                label: 'Dictionary',
                onPressed: () => unawaited(_lookup(selectableRegionState)),
              ),
            if (widget.onHighlight != null && _selectedText.isNotEmpty)
              ContextMenuButtonItem(
                label: 'Highlight',
                onPressed: () {
                  final selection = _selectedText;
                  ContextMenuController.removeAny();
                  widget.onHighlight!(selection);
                },
              ),
            ...selectableRegionState.contextMenuButtonItems,
          ];
          return AdaptiveTextSelectionToolbar.buttonItems(
            anchors: selectableRegionState.contextMenuAnchors,
            buttonItems: buttons,
          );
        },
        child: MouseRegion(
          onHover: (event) => _hover(event.position),
          onExit: (_) {
            _pointer = null;
            _aim.reset();
            _hoverTimer?.cancel();
            _scheduleDismiss();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: _tap,
            child: CustomPaint(
              foregroundPainter: _WordHighlight(
                _highlight,
                Theme.of(context).colorScheme.primary.withValues(alpha: .35),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _WordHighlight extends CustomPainter {
  const _WordHighlight(this.boxes, this.color);
  final List<Rect> boxes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final box in boxes) {
      canvas.drawRect(box, paint);
    }
  }

  @override
  bool shouldRepaint(_WordHighlight oldDelegate) =>
      oldDelegate.boxes != boxes || oldDelegate.color != color;

  @override
  bool? hitTest(Offset position) => false;
}
