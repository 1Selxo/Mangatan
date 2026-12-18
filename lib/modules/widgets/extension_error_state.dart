import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:material_ui/material_ui.dart';

/// Retain the WebView action after the notification goes away. A plugin can
/// use different hosts for its home page, listings and individual chapters.
class ExtensionErrorState extends StatelessWidget {
  const ExtensionErrorState({
    super.key,
    required this.error,
    required this.onRetry,
    this.sourceUrl,
  });

  final Object error;
  final VoidCallback onRetry;
  final String Function()? sourceUrl;

  @override
  Widget build(BuildContext context) {
    final verification = switch (error) {
      LNReaderHttpException failure => failure.verificationUrl,
      _ => null,
    };
    return ErrorState(
      detail: error.toString(),
      onRetry: onRetry,
      secondaryLabel: context.l10n.webview,
      secondaryIcon: Icons.public,
      onSecondary: verification == null && sourceUrl == null
          ? null
          : () async {
              final url = verification?.toString() ?? sourceUrl!();
              await context.push(
                '/mangawebview',
                extra: {'url': url, 'title': ''},
              );
              if (context.mounted && verification != null) onRetry();
            },
    );
  }
}
