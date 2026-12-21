import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/modules/more/about/providers/check_for_update.dart';
import 'package:mangayomi/modules/more/about/providers/download_file_screen.dart';
import 'package:mangayomi/modules/more/about/providers/get_package_info.dart';
import 'package:mangayomi/modules/more/about/providers/logs_state.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/app_log_export.dart';
import 'package:mangayomi/services/crash_report.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/utils/share.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mangayomi/services/external_browser.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final checkForUpdates = ref.watch(checkForAppUpdatesProvider);
    final enableLogs = ref.watch(logsStateProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.about)),
      body: ref
          .watch(getPackageInfoProvider)
          .when(
            data: (data) => ListView(
              padding: pageInsets(context),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: ShioriSpace.s32,
                  ),
                  child: Column(
                    spacing: ShioriSpace.s8,
                    children: [
                      Image.asset(
                        "assets/app_icons/icon-red.png",
                        fit: BoxFit.contain,
                        height: 88,
                      ),
                      Text(
                        l10n.stable_version(data.version),
                        style: context.shiori.caption,
                      ),
                    ],
                  ),
                ),
                ShioriSettingsGroup(
                  title: l10n.updates,
                  children: [
                    ShioriSwitchRow(
                      autofocus: isTv,
                      title: l10n.check_for_app_updates,
                      value: checkForUpdates,
                      onChanged: (v) =>
                          ref.read(checkForAppUpdatesProvider.notifier).set(v),
                    ),
                    ShioriSettingRow(
                      icon: Symbols.system_update_rounded,
                      title: l10n.check_for_update,
                      onTap: () => _checkNow(context),
                    ),
                  ],
                ),
                ShioriSettingsGroup(
                  title: l10n.group_diagnostics,
                  children: [
                    ShioriSettingRow(
                      icon: Symbols.bug_report_rounded,
                      title: l10n.error_reports,
                      subtitle: l10n.error_reports_subtitle,
                      trailing: ShioriBadge(CrashReports.reports.length),
                      onTap: () => context.push('/errorReports'),
                    ),
                    Builder(
                      builder: (context) => ShioriSettingRow(
                        icon: Symbols.share_rounded,
                        title: l10n.share_app_logs,
                        subtitle: l10n.share_app_logs_subtitle,
                        onTap: () => _shareLogs(context),
                      ),
                    ),
                    ShioriSwitchRow(
                      title: l10n.logs_on,
                      value: enableLogs,
                      onChanged: (value) async {
                        ref.read(logsStateProvider.notifier).set(value);
                        if (value) {
                          await AppLogger.startSaving();
                        } else {
                          await AppLogger.stopSaving();
                        }
                      },
                    ),
                  ],
                ),
                ShioriSettingsGroup(
                  children: [
                    ShioriSettingRow(
                      icon: Symbols.gavel_rounded,
                      title: l10n.open_source_licenses,
                      subtitle: l10n.open_source_licenses_subtitle,
                      onTap: () => context.push('/openSourceLicenses'),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'GitHub',
                      onPressed: () => _launchInBrowser(
                        Uri.parse('https://github.com/1Selxo/Mangatan'),
                      ),
                      icon: const FaIcon(FontAwesomeIcons.github),
                    ),
                    IconButton(
                      tooltip: 'Discord',
                      onPressed: () => _launchInBrowser(
                        Uri.parse('https://discord.gg/SqwE6b7Bb'),
                      ),
                      icon: const FaIcon(FontAwesomeIcons.discord),
                    ),
                  ],
                ),
                const SizedBox(height: ShioriSpace.s24),
              ],
            ),
            error: (error, stackTrace) => ErrorState(detail: '$error'),
            loading: () => const ShioriLoading(),
          ),
    );
  }

  Future<void> _checkNow(BuildContext context) async {
    final l10n = context.l10n;
    botToast(l10n.searching_for_updates, second: 2);
    try {
      final updateInfo = await performManualUpdateCheck();
      if (updateInfo == null) {
        botToast(l10n.no_new_updates_available, second: 2);
        return;
      }
      botToast(l10n.new_update_available, second: 2);
      await Future.delayed(const Duration(seconds: 1));
      if (context.mounted) {
        showUpdateDialog(context, updateInfo);
      }
    } catch (_) {
      botToast(l10n.no_new_updates_available, second: 2);
    }
  }

  Future<void> _shareLogs(BuildContext context) async {
    final l10n = context.l10n;
    try {
      final file = await createAppLogExport();
      if (!context.mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      final params = ShareParams(
        title: l10n.share_app_logs,
        subject: 'Mangatan – ${l10n.share_app_logs}',
        files: [XFile(file.path, mimeType: 'text/plain')],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
      await shareOrCopy(params);
    } catch (error, stack) {
      AppLogger.log(
        'Share logs failed: $error\n$stack',
        logLevel: LogLevel.error,
      );
      if (context.mounted) botToast(l10n.share_logs_failed);
    }
  }
}

Future<void> _launchInBrowser(Uri url) async {
  if (!await ExternalBrowser.open(url.toString())) {
    throw 'Could not launch $url';
  }
}
