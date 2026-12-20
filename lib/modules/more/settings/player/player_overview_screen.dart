import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/utils/url_protocol/windows_protocol.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/modules/main_view/providers/tv_mode_provider.dart';
import 'package:mangayomi/modules/more/widgets/list_tile_widget.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class PlayerOverviewScreen extends StatelessWidget {
  const PlayerOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n!.player)),
      body: SingleChildScrollView(
        padding: pageInsets(context),
        child: Column(
          children: [
            // On TV, choose between the dedicated TV player and the original
            // desktop player. Not shown on phones/desktops.
            if (isTv)
              Consumer(
                builder: (context, ref, _) {
                  final useTvPlayer = ref.watch(tvPlayerStyleProvider);
                  return ShioriSwitchRow(
                    autofocus: true,
                    icon: Symbols.smart_display_rounded,
                    title: context.l10n.tv_player_beta,
                    subtitle: context.l10n.tv_player_beta_subtitle,
                    value: useTvPlayer,
                    onChanged: (v) =>
                        ref.read(tvPlayerStyleProvider.notifier).set(v),
                  );
                },
              ),
            ListTileWidget(
              title: l10n.internal_player,
              subtitle: l10n.internal_player_info,
              icon: Symbols.play_circle_rounded,
              onTap: () => context.push('/playerMode'),
            ),
            ListTileWidget(
              title: 'Default video player',
              subtitle: 'Open MP4, MKV and other videos with Mangatan',
              icon: Icons.video_file_outlined,
              onTap: () => _chooseDefaultPlayer(context),
            ),
            ListTileWidget(
              title: 'Subtitles & Jimaku',
              subtitle: 'Jimaku API key and automatic subtitle lookup',
              icon: Icons.subtitles_outlined,
              onTap: () => context.push('/playerSubtitles'),
            ),
            ListTileWidget(
              title: l10n.decoder,
              subtitle: l10n.decoder_info,
              icon: Symbols.memory_rounded,
              onTap: () => context.push('/playerDecoderScreen'),
            ),
            ListTileWidget(
              title: l10n.video_audio,
              subtitle: l10n.video_audio_info,
              icon: Symbols.audiotrack_rounded,
              onTap: () => context.push('/playerAudioScreen'),
            ),
            ListTileWidget(
              title: l10n.custom_buttons,
              subtitle: l10n.custom_buttons_info,
              icon: Symbols.terminal_rounded,
              onTap: () => context.push('/customButtonScreen'),
            ),
            ListTileWidget(
              title: l10n.advanced,
              subtitle: l10n.advanced_info,
              icon: Symbols.code_rounded,
              onTap: () => context.push('/playerAdvancedScreen'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _chooseDefaultPlayer(BuildContext context) async {
  if (Platform.isWindows) {
    try {
      WindowsProtocolHandler().registerVideoPlayer(explicit: true);
      if (await launchUrl(
        Uri.parse('ms-settings:defaultapps?registeredAppUser=Mangatan'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (error) {
      debugPrint('Could not open Windows Default apps: $error');
    }
    if (!context.mounted) return;
  }
  final instructions = switch (defaultTargetPlatform) {
    TargetPlatform.windows =>
      'Right-click a video in Explorer. Choose Properties, then Change next '
          'to Opens with. Select Mangatan. If needed, browse to mangayomi.exe.',
    TargetPlatform.macOS =>
      'Select a video in Finder and choose Get Info. Under Open with, '
          'choose Mangatan, then Change All.',
    TargetPlatform.iOS =>
      'In Files, touch and hold a video and choose Get Info. Select Mangatan '
          'under Always Open With and confirm the file type. If that option is '
          'unavailable, choose Open With for individual videos.',
    TargetPlatform.linux =>
      'Right-click a video in your file manager. In Properties or Open With, '
          'select Mangatan and choose Set as default.',
    _ =>
      'Open a video in your file manager. Choose Mangatan and select Always '
          'if offered. If a different player opens automatically, clear its '
          'defaults in Android app settings first.',
  };
  await showDialog<void>(
    context: context,
    builder: (context) => ShioriDialog(
      title: 'Default video player',
      content: Text(instructions),
      actions: [
        ShioriButton(
          label: context.l10n.ok,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}
