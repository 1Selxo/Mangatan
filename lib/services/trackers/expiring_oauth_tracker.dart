import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/oauth.dart';
import 'package:mangayomi/providers/track_providers.dart';
import 'package:mangayomi/utils/localized_message.dart';

/// Access token handling for trackers whose OAuth tokens expire and are
/// renewed with a refresh token (MyAnimeList, Trakt).
///
/// Concurrent requests wait for one refresh. Only a rejected refresh
/// signs out the account. A transient failure can be retried later.
mixin ExpiringOAuthTracker {
  int get syncId;
  dynamic get widgetRef;

  /// Shown in the "token expired" message.
  String get trackerName;

  /// Trades [expired]'s refresh token for a new token, or null if the
  /// tracker refused it.
  @protected
  Future<OAuth?> refreshOAuth(OAuth expired);

  /// An [OAuth] from a token response, with `expires_in` turned into an
  /// absolute expiry and the client id that issued it.
  @protected
  OAuth buildExpiringOAuth(Map<String, dynamic> json, String clientId) {
    return OAuth.fromJson(json)
      ..expiresIn = DateTime.now()
          .add(Duration(seconds: json['expires_in']))
          .millisecondsSinceEpoch
      ..clientId = clientId;
  }

  @protected
  Future<String> getAccessToken() async {
    final provider = tracksProvider(syncId: syncId);
    final account = widgetRef.read(provider);
    final Tracks notifier = widgetRef.read(provider.notifier);
    final raw = account?.oAuth;
    if (raw is! String) throw StateError('Tracker is signed out');
    final current = OAuth.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    if ((current.expiresIn ?? 0) > DateTime.now().millisecondsSinceEpoch &&
        current.accessToken?.isNotEmpty == true) {
      // A previous process may have stopped during a refresh. Clear its
      // stale flag without accessing the widget after a network request.
      if (account?.refreshing == true) notifier.setRefreshing(false);
      return current.accessToken!;
    }
    final renewed = await notifier.refreshSession(() async {
      final refreshed = await refreshOAuth(current);
      if (refreshed != null) {
        refreshed.refreshToken ??= current.refreshToken;
      }
      return refreshed;
    });
    if (renewed == null) {
      botToast(
        localizedMessage((l10n) => l10n.tracker_token_expired(trackerName)),
      );
      throw Exception('Token expired');
    }
    return renewed.accessToken!;
  }
}
