import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
export 'package:mangayomi/modules/reader_common/subtitle_cues.dart';

class AnimeSubtitleListPanel extends StatefulWidget {
  const AnimeSubtitleListPanel({
    super.key,
    required this.cues,
    required this.position,
    required this.subtitleDelayMs,
    this.subtitleSpeed = 1,
    required this.onSelect,
    required this.onDismiss,
    this.onRegex,
  });

  final List<AnimeSubtitleCue> cues;
  final ValueListenable<Duration> position;
  final int subtitleDelayMs;
  final double subtitleSpeed;
  final ValueChanged<AnimeSubtitleCue> onSelect;
  final VoidCallback onDismiss;
  final VoidCallback? onRegex;

  @override
  State<AnimeSubtitleListPanel> createState() => _AnimeSubtitleListPanelState();
}

class _AnimeSubtitleListPanelState extends State<AnimeSubtitleListPanel> {
  final ItemScrollController _itemScrollController = ItemScrollController();
  final TextEditingController _searchController = TextEditingController();
  int? _lastActive;
  int _matchCursor = 0;
  bool _ignoreWhitespace = false;

  @override
  void didUpdateWidget(AnimeSubtitleListPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cues != oldWidget.cues) {
      _lastActive = null;
      if (_matchCursor > 0 && _matchCursor >= _matches.length) _matchCursor = 0;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _centerActive(int index) {
    if (_lastActive == index) return;
    _lastActive = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          index >= widget.cues.length ||
          !_itemScrollController.isAttached) {
        return;
      }
      unawaited(
        _itemScrollController.scrollTo(
          index: index,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  List<int> get _matches => findSubtitleCueMatches(
    cues: widget.cues,
    query: _searchController.text,
    ignoreWhitespace: _ignoreWhitespace,
  );

  void _searchChanged(String _) {
    setState(() => _matchCursor = 0);
    _jumpToCurrentMatch();
  }

  void _stepMatch(int delta) {
    final matches = _matches;
    if (matches.isEmpty) return;
    setState(() {
      _matchCursor = (_matchCursor + delta) % matches.length;
      if (_matchCursor < 0) _matchCursor += matches.length;
    });
    _jumpToCurrentMatch();
  }

  void _jumpToCurrentMatch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final matches = _matches;
      if (!mounted || matches.isEmpty || !_itemScrollController.isAttached) {
        return;
      }
      final cursor = _matchCursor.clamp(0, matches.length - 1);
      unawaited(
        _itemScrollController.scrollTo(
          index: matches[cursor],
          alignment: 0.35,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  void _toggleIgnoreWhitespace() {
    setState(() {
      _ignoreWhitespace = !_ignoreWhitespace;
      _matchCursor = 0;
    });
    _jumpToCurrentMatch();
  }

  Widget _buildSearchBar(BuildContext context, List<int> matches) {
    final hasQuery = _searchController.text.trim().isNotEmpty;
    final matchLabel = !hasQuery
        ? '${widget.cues.length} lines'
        : matches.isEmpty
        ? 'No matches'
        : '${_matchCursor + 1} of ${matches.length}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search subtitles',
                    hintStyle: const TextStyle(color: Colors.white54),
                    prefixIcon: const Icon(Icons.search, color: Colors.white70),
                    suffixIcon: hasQuery
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              _searchChanged('');
                            },
                            icon: const Icon(
                              Icons.clear,
                              color: Colors.white70,
                            ),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white10,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: _searchChanged,
                  onSubmitted: (_) => _stepMatch(1),
                ),
              ),
              IconButton(
                tooltip: _ignoreWhitespace
                    ? 'Whitespace is ignored'
                    : 'Ignore whitespace',
                onPressed: _toggleIgnoreWhitespace,
                icon: Icon(
                  Icons.space_bar_rounded,
                  color: _ignoreWhitespace
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white70,
                ),
              ),
            ],
          ),
          Row(
            children: [
              if (!hasQuery && widget.onRegex != null)
                TextButton.icon(
                  onPressed: widget.onRegex,
                  icon: const Icon(Icons.code),
                  label: const Text('REGEX'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                ),
              if (hasQuery) ...[
                IconButton(
                  tooltip: 'Previous match',
                  onPressed: matches.isEmpty ? null : () => _stepMatch(-1),
                  icon: const Icon(
                    Icons.keyboard_arrow_up,
                    color: Colors.white,
                  ),
                ),
                IconButton(
                  tooltip: 'Next match',
                  onPressed: matches.isEmpty ? null : () => _stepMatch(1),
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: Colors.white,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                matchLabel,
                textAlign: TextAlign.end,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCueRow({
    required BuildContext context,
    required int index,
    required int active,
    required int? focusedMatch,
  }) {
    final cue = widget.cues[index];
    final selected = index == active;
    final searchSelected = index == focusedMatch;
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => widget.onSelect(cue),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primary.withValues(alpha: 0.58)
              : searchSelected
              ? colorScheme.secondary.withValues(alpha: 0.28)
              : Colors.transparent,
          border: searchSelected
              ? Border(left: BorderSide(color: colorScheme.secondary, width: 3))
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 70,
              child: Text(
                formatSubtitleCueTimestamp(
                  subtitleCuePlaybackTime(
                    cue,
                    subtitleDelayMs: widget.subtitleDelayMs,
                    subtitleSpeed: widget.subtitleSpeed,
                  ),
                ),
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white60,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SelectableText(
                cue.text,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  height: 1.3,
                  shadows: const [Shadow(color: Colors.black, blurRadius: 8)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final focusedMatch = matches.isEmpty
        ? null
        : matches[_matchCursor.clamp(0, matches.length - 1)];
    return Positioned.fill(
      child: Material(
        color: Colors.black54,
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDismiss,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SafeArea(
                child: Container(
                  width:
                      MediaQuery.sizeOf(context).width.clamp(280, 430) * 0.92,
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.format_list_bulleted_rounded,
                          color: Colors.white,
                        ),
                        title: const Text(
                          'Subtitle list',
                          style: TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          widget.subtitleDelayMs == 0
                              ? 'Tap a line to seek'
                              : 'Tap to seek • ${widget.subtitleDelayMs > 0 ? '+' : ''}${widget.subtitleDelayMs} ms delay',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: IconButton(
                          onPressed: widget.onDismiss,
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                      ),
                      const Divider(height: 1, color: Colors.white24),
                      _buildSearchBar(context, matches),
                      const Divider(height: 1, color: Colors.white24),
                      Expanded(
                        child: ValueListenableBuilder<Duration>(
                          valueListenable: widget.position,
                          builder: (context, position, _) {
                            final active = activeSubtitleCueIndex(
                              cues: widget.cues,
                              playbackPosition: position,
                              subtitleDelayMs: widget.subtitleDelayMs,
                              subtitleSpeed: widget.subtitleSpeed,
                            );
                            if (active >= 0 && _searchController.text.isEmpty) {
                              _centerActive(active);
                            }
                            if (widget.cues.isEmpty) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                    'Subtitle lines will appear here',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white70),
                                  ),
                                ),
                              );
                            }
                            return ScrollablePositionedList.builder(
                              itemScrollController: _itemScrollController,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              itemCount: widget.cues.length,
                              itemBuilder: (context, index) => _buildCueRow(
                                context: context,
                                index: index,
                                active: active,
                                focusedMatch: focusedMatch,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
