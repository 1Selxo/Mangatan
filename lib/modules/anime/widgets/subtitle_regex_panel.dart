import 'dart:async';

import 'package:mangayomi/services/subtitles/subtitle_regex_filters.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showSubtitleRegexPanel(BuildContext context, {String? sample}) =>
    showModalBottomSheet<void>(
      context: context,
      // The player's subtitle track sheet also uses the root navigator.
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.code),
                title: Text(
                  'Subtitle regex',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                trailing: CloseButton(onPressed: () => Navigator.pop(context)),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: SubtitleFilterSettingWidget(sample: sample),
                ),
              ),
            ],
          ),
        ),
      ),
    );

class SubtitleFilterSettingWidget extends StatefulWidget {
  const SubtitleFilterSettingWidget({super.key, this.sample});

  final String? sample;

  @override
  State<SubtitleFilterSettingWidget> createState() =>
      _SubtitleFilterSettingWidgetState();
}

class _SubtitleFilterSettingWidgetState
    extends State<SubtitleFilterSettingWidget> {
  @override
  void initState() {
    super.initState();
    unawaited(SubtitleRegexFilterState.initialize());
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SubtitleRegexFilterOptions>(
      valueListenable: SubtitleRegexFilterState.options,
      builder: (context, options, _) {
        final sample = widget.sample?.trim();
        final preview = applySubtitleRegexFilters(
          sample == null || sample.isEmpty
              ? '（話者） 今日はいい天気！ ♪\n[Music] Hello!'
              : sample,
          options,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                title: Text(
                  'Preview',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                subtitle: Text(
                  preview.isEmpty ? 'This cue is hidden' : preview,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(),
              CheckboxListTile(
                title: const Text('None'),
                controlAffinity: ListTileControlAffinity.leading,
                value: !options.enabled && !options.customRegexEnabled,
                onChanged: (_) => SubtitleRegexFilterState.set(
                  SubtitleRegexFilterOptions(
                    customRegexPattern: options.customRegexPattern,
                  ),
                ),
              ),
              _filter(
                'Remove speaker names',
                'Removes leading names such as “(John):”',
                options.removeSpeakerNames,
                (value) => options.copyWith(removeSpeakerNames: value),
              ),
              _filter(
                'Merge multiline subtitles',
                'Shows the current cue as one continuous line',
                options.mergeMultiline,
                (value) => options.copyWith(mergeMultiline: value),
              ),
              _filter(
                'Remove bracketed text',
                'Removes descriptions inside [square brackets]',
                options.removeBracketedText,
                (value) => options.copyWith(removeBracketedText: value),
              ),
              _filter(
                'Remove curly-braced text',
                'Removes formatting or descriptions inside {braces}',
                options.removeCurlyBracedText,
                (value) => options.copyWith(removeCurlyBracedText: value),
              ),
              _filter(
                'Remove uppercase lines',
                'Hides cues made entirely from uppercase letters',
                options.removeUppercaseLines,
                (value) => options.copyWith(removeUppercaseLines: value),
              ),
              _filter(
                'Remove music symbols',
                'Removes musical-note and karaoke marker symbols',
                options.removeMusicSymbols,
                (value) => options.copyWith(removeMusicSymbols: value),
              ),
              _filter(
                'Enable custom regex',
                'Apply your own multiline removal pattern',
                options.customRegexEnabled,
                (value) => options.copyWith(customRegexEnabled: value),
              ),
              if (options.customRegexEnabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: TextFormField(
                    initialValue: options.customRegexPattern,
                    autocorrect: false,
                    enableSuggestions: false,
                    smartDashesType: SmartDashesType.disabled,
                    smartQuotesType: SmartQuotesType.disabled,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Custom regex pattern',
                      hintText: r'^\s*NOTE:\s*',
                      helperText: 'Matching text is removed from each cue.',
                      errorText: options.invalidPattern
                          ? 'Invalid regex. This pattern is ignored.'
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (pattern) => unawaited(
                      SubtitleRegexFilterState.set(
                        SubtitleRegexFilterState.options.value.copyWith(
                          customRegexPattern: pattern,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _filter(
    String title,
    String subtitle,
    bool value,
    SubtitleRegexFilterOptions Function(bool value) update,
  ) => CheckboxListTile(
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(title),
    subtitle: Text(subtitle),
    value: value,
    onChanged: (value) {
      unawaited(SubtitleRegexFilterState.set(update(value ?? false)));
    },
  );
}
