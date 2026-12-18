import '../model/filter.dart';

/// LNReader keeps named controls and their values together. Preserve the
/// plugin's key in type, since translated labels need not be unique.
FilterList lnReaderFilters(Map<String, dynamic> definitions) {
  final filters = <dynamic>[];
  for (final MapEntry(key: key, value: spec) in definitions.entries) {
    if (spec is! Map) continue;
    final label = spec['label']?.toString() ?? '';
    final name = label.isEmpty ? key : label;
    final value = spec['value'];
    final options = [
      for (final entry
          in (spec['options'] as List? ?? const []).whereType<Map>())
        SelectFilterOption(
          (entry['label'] ?? entry['value']).toString(),
          entry['value'].toString(),
          'SelectOption',
        ),
    ];
    switch (spec['type']) {
      case 'Picker':
        if (options.isEmpty) continue;
        final index = options.indexWhere((o) => o.value == value.toString());
        filters.add(
          SelectFilter(
            key,
            name,
            index < 0 ? 0 : index,
            options,
            'SelectFilter',
          ),
        );
      case 'MultiText':
        filters.add(
          TextFilter(
            key,
            name,
            'TextFilter',
            state: value is List ? value.join(', ') : value?.toString() ?? '',
          ),
        );
      case 'Text':
        filters.add(
          TextFilter(key, name, 'TextFilter', state: value?.toString() ?? ''),
        );
      case 'Switch':
        filters.add(
          CheckBoxFilter(key, name, key, 'CheckBox', state: value == true),
        );
      case 'CheckboxGroup':
      case 'Checkbox':
      case 'XCheckbox':
        bool selected(dynamic list, String id) =>
            list is List && list.any((v) => v.toString() == id);
        final isTriState = spec['type'] == 'XCheckbox';
        final states = value is Map ? value : const {};
        filters.add(
          GroupFilter(key, name, [
            for (final option in options)
              if (isTriState)
                TriStateFilter(
                  key,
                  option.name,
                  option.value,
                  'TriState',
                  state: selected(states['include'], option.value)
                      ? 1
                      : selected(states['exclude'], option.value)
                      ? 2
                      : 0,
                )
              else
                CheckBoxFilter(
                  key,
                  option.name,
                  option.value,
                  'CheckBox',
                  state: selected(value, option.value),
                ),
          ], 'GroupFilter'),
        );
    }
  }
  return FilterList(filters);
}

Map<String, dynamic> lnReaderFilterValues(List<dynamic> filters) {
  final values = <String, dynamic>{};
  for (final filter in filters) {
    switch (filter) {
      case SelectFilter(:final type?, :final state, values: final options)
          when state >= 0 && state < options.length:
        final selected = options[state];
        if (selected is SelectFilterOption) {
          values[type] = selected.value;
        }
      case TextFilter(:final type?, :final state):
        values[type] = state;
      case CheckBoxFilter(:final type?, :final state):
        values[type] = state;
      case GroupFilter(:final type?, :final state) when state.isNotEmpty:
        if (state.first is TriStateFilter) {
          final options = state.whereType<TriStateFilter>();
          values[type] = {
            'include': [
              for (final o in options)
                if (o.state == 1) o.value,
            ],
            'exclude': [
              for (final o in options)
                if (o.state == 2) o.value,
            ],
          };
        } else {
          values[type] = [
            for (final o in state.whereType<CheckBoxFilter>())
              if (o.state) o.value,
          ];
        }
    }
  }
  return values;
}
