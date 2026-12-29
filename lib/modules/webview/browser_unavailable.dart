import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/external_browser.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:shiori/shiori.dart';

/// Bound the wait for a native browser to start, independently of page loads.
const browserStartupTimeout = Duration(seconds: 20);

class BrowserUnavailable extends StatelessWidget {
  const BrowserUnavailable({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url);
    final isWebLink =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
    final l10n = context.l10n;
    return ShioriEmptyState(
      icon: Symbols.cloud_off_rounded,
      title: l10n.update_browser_failed,
      actionLabel: isWebLink ? l10n.open_in_browser : null,
      onAction: () async {
        if (!await ExternalBrowser.open(url) && context.mounted) {
          toastError(l10n.update_browser_failed, source: 'external browser');
        }
      },
    );
  }
}
