import 'package:mangayomi/modules/more/settings/appearance/theme_catalog.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:mangayomi/providers/theme_mode_state_provider.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
export 'package:mangayomi/modules/more/settings/appearance/theme_catalog.dart';
part 'flex_scheme_color_state_provider.g.dart';

/// Provides both the selected theme index and the resolved FlexSchemeColor.
///
/// Returns a tuple `(color, index)`:
/// - `color` -> the resolved FlexSchemeColor (light or dark variant),
///              depending on the current theme mode
/// - `index` -> the selected FlexSchemeColor index stored in Isar
@riverpod
class FlexSchemeColorState extends _$FlexSchemeColorState {
  @override
  (FlexSchemeColor color, int index) build() {
    final saved = settingsRepository.field(
      (s) => s.flexSchemeColorIndexProperty(),
    );
    final index = saved != null && saved >= 0 && saved < ThemeAA.schemes.length
        ? saved
        : ThemeAA.defaultIndex;
    final color = ref.read(themeModeStateProvider)
        ? ThemeAA.schemes[index].dark
        : ThemeAA.schemes[index].light;
    return (color, index);
  }

  void setTheme(FlexSchemeColor color, int index) {
    state = (color, index);
    settingsRepository.update((s) => s.flexSchemeColorIndex = index);
  }
}
