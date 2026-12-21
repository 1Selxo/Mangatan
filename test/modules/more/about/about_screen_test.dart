import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/modules/more/about/about_screen.dart';
import 'package:mangayomi/modules/more/about/providers/check_for_update.dart';
import 'package:mangayomi/modules/more/about/providers/logs_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shiori/shiori.dart';

void main() {
  for (final saveLogs in [false, true]) {
    testWidgets('Stable and Share logs with saving set to $saveLogs', (
      tester,
    ) async {
      PackageInfo.setMockInitialValues(
        appName: 'Mangatan',
        packageName: 'mangatan',
        version: '1.2.3',
        buildNumber: '45',
        buildSignature: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkForAppUpdatesProvider.overrideWithValue(false),
            logsStateProvider.overrideWithValue(saveLogs),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AboutScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Stable (1.2.3)'), findsOneWidget);
      final share = find.widgetWithText(ShioriSettingRow, 'Share logs');
      await tester.ensureVisible(share);
      expect(tester.widget<ShioriSettingRow>(share).onTap, isNotNull);
      final toggle = find.widgetWithText(
        ShioriSwitchRow,
        'Save logs across restarts',
      );
      expect(tester.widget<ShioriSwitchRow>(toggle).value, saveLogs);
    });
  }
}
