import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/providers/l10n_providers.dart';

class NovelChapterSearch extends StatefulWidget {
  const NovelChapterSearch({
    super.key,
    required this.text,
    required this.initial,
  });
  final NovelText text;
  final String initial;

  @override
  State<NovelChapterSearch> createState() => _NovelChapterSearchState();
}

class _NovelChapterSearchState extends State<NovelChapterSearch> {
  late final _query = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  late List<NovelTextRange> _results = widget.text.find(widget.initial);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(NovelTextRange? match) =>
      Navigator.pop(context, (query: _query.text, match: match));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: context.l10n.search,
                prefixIcon: const Icon(Icons.search),
                suffixText: _query.text.trim().isEmpty
                    ? null
                    : '${_results.length}',
                suffixIcon: IconButton(
                  tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _query.clear();
                    _pick(null);
                  },
                ),
              ),
              onChanged: (value) =>
                  setState(() => _results = widget.text.find(value)),
              onSubmitted: (_) {
                if (_results.isNotEmpty) _pick(_results.first);
              },
            ),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final hit = _results[index];
                  final text = widget.text.paragraphs[hit.paragraph];
                  final prefix = text
                      .substring(0, hit.start)
                      .characters
                      .takeLast(32);
                  final suffix = text.substring(hit.end).characters.take(55);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${index + 1}'),
                    title: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: prefix.toString()),
                          TextSpan(
                            text: text.substring(hit.start, hit.end),
                            style: TextStyle(
                              backgroundColor:
                                  theme.colorScheme.primaryContainer,
                              color: theme.colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextSpan(text: suffix.toString()),
                        ],
                      ),
                    ),
                    onTap: () => _pick(hit),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
