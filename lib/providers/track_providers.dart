import 'dart:convert';

import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/oauth.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/services/sync/chimahon_tracking_adapter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/repositories/track_repository.dart';
part 'track_providers.g.dart';

@riverpod
class Tracks extends _$Tracks {
  @override
  TrackPreference? build({required int? syncId}) {
    return trackRepository.getPreferenceById(syncId!);
  }

  Future<OAuth?>? _pendingRefresh;

  void setRefreshing(bool refreshing) {
    final account = state;
    if (account == null || account.refreshing == refreshing) return;
    account.refreshing = refreshing;
    trackRepository.setRefreshing(syncId!, refreshing);
  }

  void login(TrackPreference trackPreference) {
    _pendingRefresh = null;
    state = trackPreference;
    trackRepository.savePreference(trackPreference);
  }

  void logout() {
    _pendingRefresh = null;
    state = null;
    trackRepository.deletePreference(syncId!);
  }

  /// All calls for the same signed-in tracker share one refresh. Hold this
  /// notifier while awaiting it and discard a response if the account changed.
  Future<OAuth?> refreshSession(Future<OAuth?> Function() fetch) {
    final active = _pendingRefresh;
    if (active != null) return active;
    final account = state;
    if (account == null) throw StateError('Tracker is signed out');
    final lease = ref.keepAlive();
    late final Future<OAuth?> pending;
    pending =
        Future<OAuth?>.sync(() async {
          setRefreshing(true);
          final token = await fetch();
          if (!ref.mounted || !identical(state, account)) {
            throw StateError('Tracker account changed during refresh');
          }
          if (token == null) {
            logout();
            return null;
          }
          if (token.accessToken?.isNotEmpty != true) {
            throw const FormatException(
              'Tracker response omitted the access token',
            );
          }
          // Renew only the credential. The account identity and preferences are
          // already known, so no second network request is needed for the profile.
          final refreshed = TrackPreference.fromJson(account.toJson())
            ..oAuth = jsonEncode(token.toJson())
            ..refreshing = false;
          await trackRepository.savePreference(refreshed);
          if (!ref.mounted || !identical(state, account)) {
            throw StateError('Tracker account changed during refresh');
          }
          state = refreshed;
          return token;
        }).whenComplete(() {
          if (identical(_pendingRefresh, pending)) {
            _pendingRefresh = null;
            if (ref.mounted) setRefreshing(false);
          }
          lease.close();
        });
    _pendingRefresh = pending;
    return pending;
  }

  Future<void> updateTrackManga(
    Track track,
    ItemType itemType, {
    bool refreshOnly = false,
  }) => trackRepository.save(
    track
      ..syncId = syncId
      ..itemType = itemType,
    refreshOnly: refreshOnly,
  );

  Future<void> deleteTrackManga(Track track) => trackRepository.delete(
    track,
    deletionData: ChimahonTrackingDeletionMarker(
      mangaId: track.mangaId,
      syncId: track.syncId,
      modifiedAt: DateTime.now().millisecondsSinceEpoch,
    ).toJson(),
  );
}

@riverpod
class UpdateProgressAfterReadingState
    extends _$UpdateProgressAfterReadingState {
  @override
  bool build() {
    return settingsRepository.current.updateProgressAfterReading ?? true;
  }

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.updateProgressAfterReading = value);
  }
}
