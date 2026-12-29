import 'package:mangayomi/services/reading_profiles.dart';
import 'package:mangayomi/services/external_video.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:app_links/app_links.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:mangayomi/modules/main_view/end_selection.dart';
import 'package:mangayomi/services/crash_native.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:archive/archive.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/eval/mihon/bridge_http_client.dart';
import 'package:mangayomi/models/custom_button.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/repositories/custom_button_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/track_repository.dart';
export 'package:mangayomi/repositories/db.dart';
export 'package:mangayomi/services/http/m_client.dart'
    show webViewEnvironment, customDns;
import 'package:mangayomi/models/track.dart' as track;
import 'package:mangayomi/modules/manga/detail/providers/track_state_providers.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/storage_usage.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/modules/more/settings/general/providers/general_state_provider.dart';
import 'package:mangayomi/modules/widgets/desktop_back_navigation_handler.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/modules/onboarding/onboarding_screen.dart';
import 'package:mangayomi/modules/onboarding/providers/onboarding_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/animation_duration_scale_provider.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/theme_mode_state_provider.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/utils/legacy_material.dart';
import 'package:mangayomi/services/library_updater.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/sync/chimahon_restore_sync_coordinator.dart';
import 'package:mangayomi/services/sync/google_drive_app_diagnostic.dart';
import 'package:mangayomi/services/sync/google_drive_chimahon_preview_runner.dart';
import 'package:mangayomi/services/sync/google_drive_platform_support.dart';
import 'package:mangayomi/services/isolate_service.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:mangayomi/services/reconcile_mihon_sources.dart';
import 'package:mangayomi/services/source_json_migration.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/mining/dictionary_update_service.dart';
import 'package:mangayomi/services/mining/anki_mobile_service.dart';
import 'package:mangayomi/services/youtube/youtube_preferences.dart';
import 'package:mangayomi/services/player_output_preferences.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:mangayomi/utils/discord_rpc.dart';
import 'package:mangayomi/services/crash_report.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/utils/client_id.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/utils/url_protocol/api.dart';
import 'package:mangayomi/utils/url_protocol/windows_protocol.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/theme_provider.dart';
import 'package:mangayomi/modules/library/providers/file_scanner.dart';
import 'package:mangayomi/utils/app_lock.dart';
import 'package:mangayomi/services/secure_screen.dart';
import 'package:mangayomi/modules/manga/download/providers/download_provider.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:mangayomi/services/background_work/background_work.dart';
import 'package:mangayomi/services/background_work/download_work.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';
import 'package:mangayomi/services/download_manager/download_gate.dart';
import 'package:mangayomi/modules/more/settings/security/providers/security_state_provider.dart';
import 'package:mangayomi/modules/more/settings/security/app_lock_screen.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/services.dart' show rootBundle, LogicalKeyboardKey;
import 'package:mangayomi/utils/window_geometry.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/subsampling_scale_image_view.dart';
import 'package:mangayomi/modules/more/settings/general/providers/memory_probe_provider.dart';
import 'package:mangayomi/modules/widgets/memory_overlay.dart';
import 'package:mangayomi/core/app_layers.dart';
import 'package:mangayomi/modules/widgets/app_ui_scale.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/app_ui_scale_state_provider.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/startup_error_hint.dart';
export 'package:mangayomi/services/discord_rpc.dart' show discordRpc;
import 'package:mangayomi/services/perf/startup_trace.dart';

bool _didMountApplication = false;
final _playerStorageReady = Completer<void>();

/// Captures a supported cold-start URI supplied directly to a desktop runner.
///
/// Linux depends on this because GTK's command-line signal can precede the
/// Dart app-links listener. Windows can also supply the initial URI in argv;
/// the link and player handlers de-duplicate native deliveries. The normal
/// stream handles links sent to a running app.
@visibleForTesting
Uri? initialDesktopAppLinkFromArguments(
  List<String> arguments, {
  required TargetPlatform platform,
}) {
  if (!supportsGoogleDriveChimahonSync(platform)) return null;
  const supportedSchemes = {'mangayomi', 'app.chimahon.google.oauth'};
  for (final argument in arguments) {
    final file = desktopVideoArgument(argument, platform);
    if (file != null) return file;
    final uri = Uri.tryParse(argument);
    if (uri != null && supportedSchemes.contains(uri.scheme.toLowerCase())) {
      return uri;
    }
  }
  return null;
}

void main(List<String> args) async {
  // Zone-level catch-all for anything that slips through both layers
  StartupTrace.mark('main');
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    StartupTrace.mark('bindings');
    _registerBundledLibraryLicenses();

    // Cap the decoded image cache so a large library grid can't fill the
    // default 100 MB ceiling with full-resolution covers and OOM constrained
    // mobile heaps. Mobile gets a tight 64 MB; desktop keeps 256 MB. The
    // encoded-bytes LRU in CustomExtendedNetworkImageProvider (50 MB) is a
    // separate cache and is not affected by this setting.
    PaintingBinding.instance.imageCache.maximumSizeBytes = isMobile
        ? 64 << 20
        : 256 << 20;

    // Widget-layer errors (build / layout / paint)
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details); // keep default red-screen in debug
      AppLogger.log(
        'FlutterError: ${details.exceptionAsString()}\n${details.stack}',
        logLevel: LogLevel.error,
      );
      CrashReports.record(
        source: 'FlutterError',
        error: details.exceptionAsString(),
        stack: details.stack,
      );
    };

    // Async errors that escape the Flutter framework (PlatformDispatcher)
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      AppLogger.log(
        'PlatformDispatcher error: $error\n$stack',
        logLevel: LogLevel.error,
      );
      CrashReports.record(
        source: 'PlatformDispatcher',
        error: error,
        stack: stack,
      );
      return true; // handled — prevent app termination
    };

    MediaKit.ensureInitialized();
    StartupTrace.mark('media_kit');
    await RustLib.init();
    StartupTrace.mark('rust');
    // Detect Android TV / leanback so the UI can branch on form factor.
    // No-op on other platforms. See #729.
    await initIsTv();
    if (!isMobile) {
      await windowManager.ensureInitialized();
      await WindowGeometryStore.restore();
    }
    StartupTrace.mark('window');
    if (Platform.isWindows || Platform.isLinux) {
      try {
        registerPersistentProtocolHandler("mangayomi");
      } catch (error, stackTrace) {
        // A protocol collision must not prevent Mangatan itself from opening.
        // The conflicting handler is deliberately left untouched.
        debugPrint('Could not register the mangayomi URL protocol: $error');
        AppLogger.log(
          'Could not register the desktop mangayomi URL protocol: '
          '$error\n$stackTrace',
          logLevel: LogLevel.warning,
        );
      }
    }
    final storage = StorageProvider();
    // Don't force the Android "all files access" (MANAGE_EXTERNAL_STORAGE)
    // prompt at launch. The database lives in scoped app storage, so the app
    // can start, browse and read online without it. The permission is still
    // requested lazily by `createDirectorySafely` / `initDB` the first time a
    // public path actually needs to be written (e.g. a download). See #740.
    // Caught errors are kept for everyone, unlike the verbose log behind
    // "Enable logs". Anything raised before this is held in memory and
    // written out here.
    unawaited(
      storage
          .getDefaultDirectory()
          .then((directory) async {
            await CrashReports.init(directory);
            // After CrashReports, because a native crash from the last run
            // is recorded into it.
            await NativeCrashHandler.init(directory);
          })
          .catchError((_) {}),
    );
    Object? startupError;
    try {
      isar = await storage.initDB(null, inspector: kDebugMode);
    } catch (e, st) {
      AppLogger.log('DB init failed: $e\n$st', logLevel: LogLevel.error);
      startupError = e;
    }
    StartupTrace.mark('database');
    // The background work notification's buttons reach the app through
    // this port.
    if (Platform.isAndroid) FlutterForegroundTask.initCommunicationPort();
    runApp(
      startupError != null
          ? _StartupErrorApp(error: startupError.toString())
          : ProviderScope(
              child: MyApp(
                initialAppLink: initialDesktopAppLinkFromArguments(
                  args,
                  platform: defaultTargetPlatform,
                ),
              ),
              retry: (retryCount, error) => null,
            ),
    );
    _didMountApplication = true;
    StartupTrace.mark('run_app');
    unawaited(
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then(
        (_) => StartupTrace.mark('first_frame'),
      ),
    );
    if (startupError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_postLaunchInit(storage));
      });
    }
  }, _handleUncaughtError);
}

void _registerBundledLibraryLicenses() {
  LicenseRegistry.addLicense(() async* {
    final notice = await rootBundle.loadString(
      'third_party/libarchive/COPYING',
    );
    yield LicenseEntryWithLineBreaks(const ['libarchive'], notice);
  });
}

void _handleUncaughtError(Object error, StackTrace stack) {
  debugPrint('Uncaught startup error: $error\n$stack');
  AppLogger.log(
    'runZonedGuarded error: $error\n$stack',
    logLevel: LogLevel.error,
  );
  CrashReports.record(source: 'runZonedGuarded', error: error, stack: stack);
  if (_didMountApplication) return;

  WidgetsFlutterBinding.ensureInitialized();
  runApp(_StartupErrorApp(error: error.toString()));
  _didMountApplication = true;
}

class _StartupErrorApp extends StatelessWidget {
  final String error;
  const _StartupErrorApp({required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Symbols.error_outline_rounded,
                  fill: 1,
                  size: 64,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Failed to start Mangatan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (startupErrorHint(error) case final hint?) ...[
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(hint, textAlign: TextAlign.center),
                  ),
                ],
                const SizedBox(height: 8),
                SelectableText(
                  error,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tracker library cache moved from Hive to Isar. Remove the box Hive
/// left behind, in the directory `Hive.initFlutter` used to open it.
Future<void> _deleteLegacyHiveCache() async {
  try {
    final docs = await StorageProvider().getDocumentsDirectory();
    final dir = Platform.isAndroid
        ? docs.path
        : p.join(
            docs.path,
            isApple ? "databases" : p.join("Mangayomi", "databases"),
          );
    for (final name in ["tracker_library.hive", "tracker_library.lock"]) {
      final file = File(p.join(dir, name));
      if (await file.exists()) await file.delete();
    }
  } catch (error, stackTrace) {
    recordError(error, stack: stackTrace, source: 'main');
  }
}

Future<void> _postLaunchInit(StorageProvider storage) async {
  // These services spawn five isolates in total, and the extension workers
  // each open the database. Warming them before runApp can consume the iOS
  // launch-watchdog window without presenting a frame.
  StartupTrace.mark('post_launch');
  if (Platform.isWindows && kReleaseMode) {
    try {
      WindowsProtocolHandler().registerVideoPlayer();
    } catch (error) {
      debugPrint('Could not register Mangatan as a video player: $error');
    }
  }
  unawaited(getIsolateService.start());
  unawaited(ffiImageDecoder.start());
  await AppLogger.init();
  // Backfills clientId on rows saved before that field existed. Runs on every
  // launch rather than gating on a version check - once caught up it's just
  // six empty indexed lookups, so there's no real cost to checking again.
  unawaited(backfillMissingClientIds());
  if (isApple || Platform.isAndroid) {
    await Hive.initFlutter(isApple ? "databases" : "");
    if (Platform.isMacOS) {
      final documentsDirectory = await getApplicationDocumentsDirectory();
      MiningPreferences.configureStorageDirectory(
        p.join(documentsDirectory.path, 'databases'),
      );
    }
  } else {
    final databaseDirectory = await storage.getDatabaseDirectory();
    Hive.init(databaseDirectory!.path);
    MiningPreferences.configureStorageDirectory(databaseDirectory.path);
  }
  // The tracker library cache moved to Isar; its old Hive files go.
  unawaited(_deleteLegacyHiveCache());
  await ReadingProfile.initialize();
  _playerStorageReady.complete();
  YouTubePreferences.markStorageReady();
  unawaited(PlayerOutputPreferences.load());
  unawaited(DictionaryUpdateService.instance.runAutomaticIfDue());
  if (isDesktop && !kDebugMode) {
    discordRpc = DiscordRPC(applicationId: "1395040506677039157");
    await discordRpc?.initialize();
  }
  await storage.deleteBtDirectory();
  await webviewServer();
  // Deferred until after runApp() creates the window: on Windows,
  // WebViewEnvironment.create() needs COM initialized on a thread with an
  // active message pump, which doesn't exist yet during main()'s pre-launch
  // setup. Running it here (post-first-frame territory) avoids the
  // "CoInitialize has not been called" PlatformException.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    try {
      final availableVersion = await WebViewEnvironment.getAvailableVersion();
      if (availableVersion != null) {
        final document = await storage.getDocumentsDirectory();
        webViewEnvironment = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: p.join(document.path, 'flutter_inappwebview'),
          ),
        );
      }
    } catch (error) {
      // A locked WebView2 data folder must not skip the remaining startup
      // work. The reader can still show Flutter dictionary results.
      AppLogger.log(
        'Could not initialize WebView2: $error',
        logLevel: LogLevel.warning,
      );
    }
  }
  StartupTrace.mark('post_launch_done');
  // Once per database, away from the launch: it reads every source.
  unawaited(
    Future<void>.delayed(const Duration(seconds: 15), () async {
      final directory = await storage.getDatabaseDirectory();
      if (directory != null) await migrateSourceJsonToAscii(isar, directory);
    }).catchError((Object error, StackTrace stack) {
      recordError(error, stack: stack, source: 'source_json_migration');
    }),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key, this.initialAppLink});

  final Uri? initialAppLink;

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp>
    with
        WidgetsBindingObserver,
        WindowListener,
        SingleTickerProviderStateMixin {
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  late final StreamSubscription<String> _extensionToastSubscription;
  GoogleDriveDebugDiagnosticHandler? _googleDriveDiagnosticHandler;
  Uri? lastUri;
  Uri? _pendingVideo;
  bool _openingVideo = false;
  late final AnimationController _disabledProgressController;
  late final MExtensionServerPlatform _mExtensionServer;

  @override
  void initState() {
    super.initState();
    _disabledProgressController = AnimationController(vsync: this, value: 0.5);
    _mExtensionServer = MExtensionServerPlatform(ref, persistent: true);
    _extensionToastSubscription = mihonExtensionToasts.listen(
      (message) => botToast(message, second: 4),
    );
    WidgetsBinding.instance.addObserver(this);
    if (!isMobile) windowManager.addListener(this);
    if (Platform.isLinux) {
      // Keep GTK and the Flutter engine alive until onWindowClose has saved
      // geometry and stopped the JVM. Otherwise GTK destroys the view while
      // the window manager plugin is still reading its bounds.
      unawaited(windowManager.setPreventClose(true));
    }
    initializeDateFormatting();
    ref.listenManual(
      secureScreenOnProvider,
      (_, secure) => SecureScreen.apply(secure),
      fireImmediately: true,
    );
    _initBackgroundWork();
    customDns = ref.read(customDnsStateProvider);
    if (kDebugMode && supportsGoogleDriveChimahonSyncOnCurrentPlatform) {
      final previewRunner = GoogleDriveChimahonPreviewRunner.forDatabase(isar);
      _googleDriveDiagnosticHandler = GoogleDriveDebugDiagnosticHandler(
        syncPreview: (referenceBackupBytes) =>
            ChimahonRestoreSyncCoordinator.shared.duringReadOnlyPreview(
              () async => (await previewRunner.run(
                referenceBackupBytes: referenceBackupBytes,
              )).toSafeJson(),
            ),
      );
    }
    unawaited(_checkTrackerRefresh());
    _initDeepLinks();
    _setupMpvConfig();
    unawaited(ref.read(scanLocalLibraryProvider.future));

    // Defer the scheduled library refresh while launch is still busy.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        unawaited(_autoUpdateLibrary());
        unawaited(autoSyncIfDue(ref));
      });
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // OpenJDK Mobile initialization is intentionally lazy on iOS. Starting
      // a full embedded VM during the first frame can terminate the app before
      // Flutter has finished restoring its UI. Mihon operations call
      // prepareMihonBridge and start it when it is actually needed.
      if (!Platform.isIOS) {
        if (isDesktop) {
          unawaited(_startBridgeAndRefreshFactorySources());
        } else {
          unawaited(_mExtensionServer.startServer());
        }
      }
      if (ref.read(clearChapterCacheOnAppLaunchStateProvider)) {
        // Watch before calling clearcache to keep it alive, so that _getTotalDiskSpace completes safely
        ref.watch(totalChapterCacheSizeStateProvider);
        ref
            .read(totalChapterCacheSizeStateProvider.notifier)
            .clearCache(showToast: false);
      }
    });
  }

  Future<void> _startBridgeAndRefreshFactorySources() async {
    try {
      await _mExtensionServer.startServer();
      // The refresh rewrites sources and their preferences for tens of
      // seconds. Holding the sync lock makes a Chimahon download-only wait for
      // it, instead of failing because local data changed after its preview.
      await ChimahonRestoreSyncCoordinator.shared.duringSync(() async {
        // A failed setup leaves no address. Otherwise every factory group
        // would retry the same installation while holding the sync lock.
        if (!mounted || !_mExtensionServer.hasBridgeAddress) return;
        await ref.read(refreshInstalledMihonFactorySourcesProvider.future);
      });
    } on Object catch (error) {
      AppLogger.log(
        'Mihon source refresh failed (${error.runtimeType}).',
        logLevel: LogLevel.warning,
      );
    }
  }

  /// When the app last left the screen, for the lock delay.
  DateTime? _backgroundedAt;

  /// Whether the app is off screen or on its way, on iOS, where a secure
  /// screen is covered so the app switcher's preview shows nothing.
  bool _obscured = false;

  /// The scheduled library refresh, when due; starts the download queue when
  /// it queued new chapters.
  Future<void> _autoUpdateLibrary() async {
    final result = await autoUpdateLibraryIfDue(ref);
    if (!mounted || (result?.queued ?? 0) == 0) return;
    ref.invalidate(processDownloadsProvider());
    ref.read(processDownloadsProvider());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (Platform.isIOS) {
      if (state == AppLifecycleState.inactive) {
        // iOS can leave OpenJDK's blocking accept call spinning after device
        // sleep. Stop the loopback listener before suspension; loaded Mihon
        // extension instances remain cached in the embedded JVM.
        unawaited(_mExtensionServer.suspendEmbeddedIosBridge());
      } else if (state == AppLifecycleState.resumed) {
        unawaited(_mExtensionServer.resumeEmbeddedIosBridge());
      }
    }
    // iOS takes the app switcher's preview as the app goes inactive.
    if (Platform.isIOS) {
      final obscured = state != AppLifecycleState.resumed;
      if (obscured != _obscured) setState(() => _obscured = obscured);
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (Platform.isLinux) {
        return;
      }
      // Lock the app when going to background (if lock is enabled), or note
      // when it left for a lock delay to count from.
      _backgroundedAt ??= DateTime.now();
      final lockEnabled = ref.read(appLockEnabledStateProvider);
      if (lockEnabled && ref.read(appLockDelayStateProvider) == 0) {
        ref.read(appUnlockedStateProvider.notifier).lock();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (ref.read(appLockEnabledStateProvider) &&
          shouldLockOnResume(
            delayMinutes: ref.read(appLockDelayStateProvider),
            backgroundedAt: _backgroundedAt,
            now: DateTime.now(),
          )) {
        ref.read(appUnlockedStateProvider.notifier).lock();
      }
      _backgroundedAt = null;
      // Launch is the other trigger for the scheduled refresh, so without this
      // a session that stays open for days - a desktop one, typically - would
      // never run one. The interval check makes this a no-op the rest of the
      // time.
      unawaited(_autoUpdateLibrary());
      unawaited(autoSyncIfDue(ref));
    }
  }

  @override
  Widget build(BuildContext context) {
    final animationDurationScale = isMobile
        ? defaultAnimationDurationScale
        : ref.watch(animationDurationScaleProvider);
    if (!isMobile) {
      final dilation = animationTimeDilation(animationDurationScale);
      if (timeDilation != dilation) timeDilation = dilation;
    }

    final followSystem = ref.watch(followSystemThemeStateProvider);
    final forcedDark = ref.watch(themeModeStateProvider);
    final themeMode = followSystem
        ? ThemeMode.system
        : (forcedDark ? ThemeMode.dark : ThemeMode.light);
    final locale = ref.watch(l10nLocaleStateProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      theme: ref.watch(lightThemeProvider),
      darkTheme: ref.watch(darkThemeProvider),
      themeMode: themeMode,
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        Widget content = child ?? const SizedBox.shrink();
        // First launch of a fresh install: the app has no sources of its own,
        // so say so before dropping the user into an empty Browse. Gating here
        // rather than in the router keeps the TV shortcuts, the UI scale and
        // the toast host below wrapping it exactly as they wrap everything else.
        // Fading rather than swapping. The first run used to vanish in a
        // single frame onto whatever the router had underneath it, which is
        // also the frame the browse branch is still building in, so the end of
        // the flow was the roughest part of it.
        final onboarding = !ref.watch(onboardingCompletedStateProvider);
        content = AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          // The app fades up over most of the window while the first run
          // holds, then leaves. Crossing them evenly showed both at half
          // strength through the middle, which reads as a flicker.
          switchInCurve: const Interval(0.35, 1, curve: Curves.easeOut),
          switchOutCurve: const Interval(0, 0.5, curve: Curves.easeIn),
          child: onboarding
              ? const OnboardingScreen()
              : KeyedSubtree(key: const ValueKey('app'), child: content),
        );
        // The theme's ground behind every page: a page transition fades the
        // page it leaves, and the window's black showed through on a light
        // theme.
        content = ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: content,
        );
        // On TV, a single-line text field consumes Up/Down for the text cursor,
        // trapping focus so the remote can't reach the surrounding buttons (a
        // dialog's Cancel/Add, etc.). Remap Up/Down to move focus app-wide: a
        // no-op everywhere except inside a text field, where it frees the field.
        if (isTv) {
          content = Shortcuts(
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.arrowDown):
                  DirectionalFocusIntent(TraversalDirection.down),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  DirectionalFocusIntent(TraversalDirection.up),
            },
            child: content,
          );
        }
        // Normalize the TV UI to a fixed reference width so it looks consistent
        // across TVs regardless of the density the device reports. No-op off-TV.
        final scaledChild = AppUiScale(
          scale: ref.watch(appUiScaleStateProvider),
          child: content,
        );
        // bot_toast draws its toasts on the old built-in Material library,
        // as do a few other packages under it.
        final base = LegacyMaterialBridge(
          child: BotToastInit()(context, scaledChild),
        );
        content = !isMobile
            ? DesktopBackNavigationHandler(
                canGoBack: router.canPop,
                onBack: router.pop,
                dismissTransientUi: () =>
                    DictionaryLookupPopup.dismissActive() || endSelection(ref),
                child: base,
              )
            : base;

        final locked =
            !Platform.isLinux &&
            ref.watch(appLockEnabledStateProvider) &&
            !ref.watch(appUnlockedStateProvider);
        if (!locked && !onboarding && _pendingVideo != null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _openPendingVideo(),
          );
        }
        content = AppLayers(
          app: content,
          covers: [
            if (locked) const AppLockScreen(key: ValueKey(AppLockScreen)),
            // Above the lock screen, because a measurement is not worth
            // taking if navigating away ends it.
            if (ref.watch(memoryOverlayVisibleProvider))
              MemoryOverlay(
                key: const ValueKey(MemoryOverlay),
                probe: ref.read(memoryProbeProvider),
                onClose: () =>
                    ref.read(memoryOverlayVisibleProvider.notifier).set(false),
              ),
            // Over everything, so the app switcher shows none of it.
            if (_obscured && ref.watch(secureScreenOnProvider))
              ColoredBox(
                key: const ValueKey('secure screen cover'),
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
          ],
        );

        if (!isMobile &&
            animationDurationScale == minimumAnimationDurationScale) {
          content = ProgressIndicatorTheme(
            data: Theme.of(context).progressIndicatorTheme
                .copyWith(controller: _disabledProgressController),
            child: content,
          );
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: content,
          );
        }

        return content;
      },
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      routeInformationProvider: router.routeInformationProvider,
      title: 'Mangatan',
      scrollBehavior: AllowScrollBehavior(),
    );
  }

  /// The notification shown while the app works in the background, and
  /// what its buttons do.
  void _initBackgroundWork() {
    DownloadWork.instance.start();
    FlutterForegroundTask.addTaskDataCallback(BackgroundWork.handleAction);
    BackgroundWork.onAction = (action) {
      switch (action) {
        case 'stop_library_update':
          ref.read(libraryUpdateProvider.notifier).requestCancel();
        case 'cancel_downloads':
          for (final id in scheduledDownloads.value) {
            chapterRepository.findByIdSync(id)?.cancelDownloads(id);
          }
      }
    };
  }

  @override
  void dispose() {
    if (!isMobile) timeDilation = defaultAnimationDurationScale;
    _disabledProgressController.dispose();
    DownloadWork.instance.dispose();
    FlutterForegroundTask.removeTaskDataCallback(BackgroundWork.handleAction);
    WidgetsBinding.instance.removeObserver(this);
    if (!isMobile) {
      windowManager.removeListener(this);
      unawaited(WindowGeometryStore.save());
    }
    unawaited(_mExtensionServer.stopServer());
    if (Platform.isWindows) videoFileChannel.setMethodCallHandler(null);
    _linkSubscription?.cancel();
    _extensionToastSubscription.cancel();
    _googleDriveDiagnosticHandler?.close();
    discordRpc?.destroy();
    stopwebviewServer();
    AppLogger.dispose();
    super.dispose();
  }

  // Linux emits `resize`/`move` at each step of a resize or move; Windows and
  // macOS emit `resized`/`moved` once it settles. Handle both, or the geometry
  // is never saved on Linux and the window size is not remembered.
  @override
  void onWindowResize() => WindowGeometryStore.scheduleSave();

  @override
  void onWindowResized() => WindowGeometryStore.scheduleSave();

  @override
  void onWindowMove() => WindowGeometryStore.scheduleSave();

  @override
  void onWindowMoved() => WindowGeometryStore.scheduleSave();

  bool _closingLinuxWindow = false;

  @override
  Future<void> onWindowClose() async {
    if (!Platform.isLinux) return WindowGeometryStore.save();
    if (_closingLinuxWindow) return;
    _closingLinuxWindow = true;
    try {
      await Future.wait([
        WindowGeometryStore.save(),
        _stopExtensionServerForExit(),
      ]).timeout(const Duration(seconds: 3));
    } finally {
      // Avoid the media-kit/libepoxy teardown issue. A missing platform
      // reply must not leave a window that can never be closed.
      exit(0);
    }
  }

  /// Quitting a desktop app does not dispose this widget, so [dispose] never
  /// stops the extension server. The JVM would outlive the app and be reused
  /// by the next launch, which on macOS also loses Local Network access.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await _stopExtensionServerForExit();
    return AppExitResponse.exit;
  }

  Future<void> _stopExtensionServerForExit() async {
    if (!isDesktop) return;
    try {
      await _mExtensionServer.stopServer().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  void _initDeepLinks() {
    if (Platform.isWindows) {
      videoFileChannel.setMethodCallHandler((call) async {
        if (call.method != 'open' || call.arguments is! String) return;
        final file = desktopVideoArgument(
          call.arguments as String,
          TargetPlatform.windows,
        );
        if (file != null) await _handleDeepLink(file);
      });
    }
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleDeepLink);
    final initialAppLink = widget.initialAppLink;
    if (initialAppLink != null) {
      unawaited(_handleDeepLink(initialAppLink));
    }
  }

  bool get _videoBlocked =>
      !ref.read(onboardingCompletedStateProvider) ||
      (!Platform.isLinux &&
          ref.read(appLockEnabledStateProvider) &&
          !ref.read(appUnlockedStateProvider));

  Future<void> _openPendingVideo() async {
    if (!mounted || _openingVideo || _pendingVideo == null || _videoBlocked) {
      return;
    }
    _openingVideo = true;
    try {
      // The first player reads Hive preferences. On cold start these are
      // opened after the first frame, separately from the library database.
      await _playerStorageReady.future;
      if (!mounted || _videoBlocked) return;
      final uri = _pendingVideo!;
      _pendingVideo = null;
      final video = await ExternalVideo.open(
        uri,
        platform: defaultTargetPlatform,
      );
      if (video == null) return;
      // Preserve the acquired grant if another source reported this same file
      // while the platform was checking it.
      if (_pendingVideo == uri) _pendingVideo = null;
      if (!mounted || _pendingVideo != null || _videoBlocked) {
        _pendingVideo ??= uri;
        await video.close();
        return;
      }
      showExternalVideo(ref.read(routerProvider), video);
    } catch (_) {
      if (mounted) {
        botToast('Could not open this video. Check file access and try again.');
      }
    } finally {
      _openingVideo = false;
      if (mounted && _pendingVideo != null && !_videoBlocked) {
        unawaited(_openPendingVideo());
      }
    }
  }

  Future<void> _handleDeepLink(Uri uri) async {
    if (uri.scheme == 'file' || uri.scheme == 'content') {
      if (!isVideoDocument(uri, defaultTargetPlatform) || !mounted) return;
      _pendingVideo = uri;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingVideo());
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    if (uri == lastUri) return; // Debouncing Deep Links
    lastUri = uri;
    final ankiMobileCallback = AnkiMobileCallbackCoordinator.instance.handle(
      uri,
    );
    if (ankiMobileCallback != null) {
      if (ankiMobileCallback == AnkiMobileCallbackKind.added) {
        botToast('Added to AnkiMobile', second: 3);
      }
      return;
    }
    final googleDriveDiagnosticHandler = _googleDriveDiagnosticHandler;
    if (googleDriveDiagnosticHandler != null &&
        await googleDriveDiagnosticHandler.handle(uri)) {
      // AppLinks exposes a broadcast stream. Returning here only stops normal
      // app routing; it cannot consume the callback from an active OAuth
      // listener subscribed to the same URI event.
      return;
    }
    switch (uri.host) {
      case "add-repo":
        final repoName = uri.queryParameters["repo_name"];
        final repoUrl = uri.queryParameters["repo_url"];
        final mangaRepoUrls = uri.queryParametersAll["manga_url"];
        final animeRepoUrls = uri.queryParametersAll["anime_url"];
        final novelRepoUrls = uri.queryParametersAll["novel_url"];
        final context = navigatorKey.currentContext;
        if (context == null || !context.mounted) return;
        final l10n = context.l10n;
        // repo_name and repo_url are only labels the link chooses for
        // itself; the *_url lists are what actually gets installed. Show
        // those, or a link can borrow a trusted repo's name for its own.
        final sourcesToAdd = [
          for (final url in mangaRepoUrls ?? const <String>[])
            (l10n.manga, url),
          for (final url in animeRepoUrls ?? const <String>[])
            (l10n.anime, url),
          for (final url in novelRepoUrls ?? const <String>[])
            (l10n.novel, url),
        ];
        if (sourcesToAdd.isEmpty) return;
        showDialog(
          context: navigatorKey.currentContext!,
          builder: (BuildContext context) {
            return ShioriDialog(
              title: l10n.add_repo,
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.label_value(l10n.name, repoName ?? l10n.unknown)),
                    const SizedBox(height: 8),
                    Text(l10n.label_value(l10n.url, repoUrl ?? l10n.unknown)),
                    const SizedBox(height: 16),
                    Text(l10n.add_repo_sources_to_add),
                    const SizedBox(height: 4),
                    for (final (type, url) in sourcesToAdd)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: SelectableText(l10n.label_value(type, url)),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.add_repo_warning,
                      style: TextStyle(
                        color: context.shiori.color.error.foreground,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                ShioriButton.quiet(
                  label: l10n.cancel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                ShioriButton(
                  label: l10n.add,
                  onPressed: () async {
                    if (context.mounted) Navigator.of(context).pop();

                    final validUrls = await _checkValidUrls([
                      ...mangaRepoUrls ?? [],
                      ...animeRepoUrls ?? [],
                      ...novelRepoUrls ?? [],
                    ]);

                    if (!validUrls) {
                      botToast(l10n.unsupported_repo);
                      return;
                    }

                    Future<void> addRepos(
                      ItemType type,
                      List<String>? urls,
                    ) async {
                      if (urls == null) return;
                      final current = ref.read(
                        extensionsRepoStateProvider(type),
                      );
                      final existingUrls = current
                          .map((r) => r.jsonUrl?.trim().toLowerCase())
                          .whereType<String>()
                          .toSet();
                      final newRepos = urls
                          .where((e) {
                            final clean = e.trim().toLowerCase();
                            return !existingUrls.contains(clean) &&
                                !existingUrls.contains('$clean/') &&
                                !existingUrls.contains(
                                  clean.endsWith('/')
                                      ? clean.substring(0, clean.length - 1)
                                      : clean,
                                );
                          })
                          .map(
                            (e) => Repo(
                              name: repoName,
                              jsonUrl: e,
                              website: repoUrl,
                            ),
                          )
                          .toList();
                      if (newRepos.isEmpty) return;
                      final updated = [...current, ...newRepos];
                      await ref
                          .read(extensionsRepoStateProvider(type).notifier)
                          .set(updated);
                    }

                    await Future.wait([
                      addRepos(ItemType.manga, mangaRepoUrls),
                      addRepos(ItemType.anime, animeRepoUrls),
                      addRepos(ItemType.novel, novelRepoUrls),
                    ]);
                    botToast(l10n.repo_added);
                  },
                ),
              ],
            );
          },
        );
        break;
      case "add-button":
        final buttonDataRaw = uri.queryParametersAll["button"];
        final context = navigatorKey.currentContext;
        if (context == null || !context.mounted || buttonDataRaw == null) {
          return;
        }
        final l10n = context.l10n;
        for (final buttonRaw in buttonDataRaw) {
          final Object? buttonData;
          try {
            buttonData = jsonDecode(utf8.decode(base64.decode(buttonRaw)));
          } catch (_) {
            continue;
          }
          if (buttonData is Map<String, dynamic>) {
            final customButton = CustomButton.fromJson(buttonData);
            // The button's code becomes an mpv Lua script, which can touch
            // the filesystem and spawn processes. Show every line of it
            // before it is saved, not just the title the link picked.
            final codeSections = [
              (l10n.custom_buttons_js_code, customButton.codePress),
              (l10n.custom_buttons_js_code_long, customButton.codeLongPress),
              (l10n.custom_buttons_startup, customButton.codeStartup),
            ].where((s) => s.$2?.trim().isNotEmpty ?? false);
            await showDialog(
              context: navigatorKey.currentContext!,
              builder: (BuildContext context) {
                return ShioriDialog(
                  title: l10n.custom_buttons_add,
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.label_value(
                            l10n.name,
                            customButton.title ?? l10n.unknown,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.custom_buttons_add_warning,
                          style: TextStyle(
                            color: context.shiori.color.error.foreground,
                          ),
                        ),
                        for (final (label, code) in codeSections) ...[
                          const SizedBox(height: 16),
                          Text(label),
                          const SizedBox(height: 4),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            color: context.shiori.color.ink2,
                            child: SelectableText(
                              code!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    ShioriButton.quiet(
                      label: l10n.cancel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    ShioriButton(
                      label: l10n.add,
                      onPressed: () async {
                        if (context.mounted) Navigator.of(context).pop();
                        final pos = await customButtonRepository.count();
                        await customButtonRepository.save(
                          customButton
                            ..pos = pos
                            ..isFavourite = false
                            ..id = null,
                        );
                        botToast(l10n.custom_buttons_added);
                      },
                    ),
                  ],
                );
              },
            );
          }
        }
        break;
      default:
    }
  }

  Future<bool> _checkValidUrls(List<String> urls) async {
    final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
    for (final url in urls) {
      try {
        final req = await http.get(Uri.parse(url));
        final sourceList = (jsonDecode(req.body) as List).map(
          (e) => Source.fromJson(e),
        );
        if (sourceList.firstOrNull?.name == null) {
          return false;
        }
      } catch (err, stackTrace) {
        recordError(err, stack: stackTrace, source: 'main');
        return false;
      }
    }
    return true;
  }

  Future<void> _setupMpvConfig() async {
    try {
      if (isar.settings.getSync(227)?.useMpvConfig != true) return;
      final provider = StorageProvider();
      final dir = await provider.getMpvDirectory(allowPermissionPrompt: false);
      if (dir == null) return;
      final mpvFile = File(p.join(dir.path, 'mpv.conf'));
      final inputFile = File(p.join(dir.path, 'input.conf'));
      final filesMissing =
          !(await mpvFile.exists()) && !(await inputFile.exists());
      if (filesMissing) {
        final bytes = await rootBundle.load("assets/mangayomi_mpv.zip");
        final archive = ZipDecoder().decodeBytes(bytes.buffer.asUint8List());
        final shadersDir = Directory(p.join(dir.path, 'shaders'));
        final scriptsDir = Directory(p.join(dir.path, 'scripts'));
        await Future.wait([
          shadersDir.create(recursive: true),
          scriptsDir.create(recursive: true),
        ]);

        final List<Future> writes = [];
        for (final file in archive.files) {
          final name = file.name;
          if (name == "mpv.conf") {
            writes.add(mpvFile.writeAsBytes(file.content));
          } else if (name == "input.conf") {
            writes.add(inputFile.writeAsBytes(file.content));
          } else if (name.startsWith("shaders/") && name.endsWith(".glsl")) {
            final shaderFile = File(p.join(shadersDir.path, p.basename(name)));
            writes.add(shaderFile.writeAsBytes(file.content));
          } else if (name.startsWith("scripts/") &&
              (name.endsWith(".js") || name.endsWith(".lua"))) {
            final scriptFile = File(p.join(scriptsDir.path, p.basename(name)));
            writes.add(scriptFile.writeAsBytes(file.content));
          }
        }
        await Future.wait(writes);
      }
    } catch (e) {
      // Best-effort: on Android the mpv config dir is in shared storage, which
      // may not be writable until the all-files permission is granted (now
      // requested lazily, not forced at launch). Skip setup rather than throw;
      // it's retried on a later launch once the directory is writable. See #740.
      if (kDebugMode) debugPrint('mpv config setup skipped: $e');
    }
  }

  Future<void> _checkTrackerRefresh() async {
    final prefs = await trackRepository.getAllPreferencesWithSyncId();
    if (!mounted) return;
    for (final pref in prefs) {
      final temp = track.Track(
        syncId: pref.syncId,
        status: track.TrackStatus.completed,
      );
      ref
          .read(
            trackStateProvider(
              track: temp,
              itemType: null,
              widgetRef: ref,
            ).notifier,
          )
          .checkRefresh();
    }
  }
}

class AllowScrollBehavior extends MaterialScrollBehavior {
  // This allows the scrollable widgets to be scrolled with touch, mouse, stylus,
  // inverted stylus, trackpad, and unknown pointer devices.
  // This is useful for accessibility purposes, such as when using VoiceAccess,
  // which sends pointer events with unknown type when scrolling scrollables.
  // This is also useful for desktop platforms, where touch, stylus, and trackpad
  // interactions are common, and we want to ensure a consistent scrolling experience
  // across all devices.
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.unknown,
  };
}
