import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:isar_community/isar.dart';
import 'package:m_extension_server/m_extension_server.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/extension_server_installer.dart';
import 'package:mangayomi/services/extension_server_readiness.dart';
import 'package:mangayomi/services/windows_extension_server.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_release.dart';
import 'package:mangayomi/eval/mihon/image_proxy.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:path/path.dart' as path;

@visibleForTesting
String? embeddedMihonBaseUrlFromResponse(Map<Object?, Object?>? response) {
  final port = (response?['port'] as num?)?.toInt();
  final returnedBaseUrl = response?['baseUrl'] as String?;
  final baseUrl =
      returnedBaseUrl ?? (port == null ? null : 'http://127.0.0.1:$port');
  final uri = baseUrl == null ? null : Uri.tryParse(baseUrl);
  if (port == null ||
      port <= 0 ||
      port > 65535 ||
      uri == null ||
      uri.scheme != 'http' ||
      uri.port != port ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.host != InternetAddress.loopbackIPv4.address &&
          uri.host != InternetAddress.loopbackIPv6.address &&
          uri.host != 'localhost')) {
    return null;
  }
  return 'http://127.0.0.1:$port';
}

/// A reader retry can outlive the scene that requested it. Only a resumed
/// scene may override an explicit suspension. During route restoration the
/// binding can still report inactive after the foreground callback.
@visibleForTesting
bool canStartIosMihonBridge(
  AppLifecycleState? state, {
  required bool foregroundRequest,
  required bool wasForeground,
}) => switch (state) {
  AppLifecycleState.resumed => true,
  AppLifecycleState.inactive => foregroundRequest && wasForeground,
  null => wasForeground,
  _ => false,
};

/// Extracts the feature version from a JRE release file or `java -version`.
///
/// Handles both the modern scheme (`"21.0.12"` -> 21) and the legacy `1.x`
/// scheme (`"1.8.0_452"` -> 8). Returns null when no version is present.
@visibleForTesting
int? parseJreMajorVersion(String output) {
  final match = RegExp(
    r'(?:^JAVA_VERSION=|version\s+)"(\d+)(?:\.(\d+))?',
    multiLine: true,
  ).firstMatch(output);
  if (match == null) return null;
  final first = int.tryParse(match.group(1)!);
  if (first == null) return null;
  if (first != 1) return first;
  return int.tryParse(match.group(2) ?? '');
}

class MExtensionServerPlatform {
  static const _unavailableBaseUrl = 'http://127.0.0.1:0';

  /// The server JAR's entry point is Java 21 bytecode (class file major 65)
  /// outside META-INF/versions, so an older runtime cannot load it at all.
  static const _minimumJreMajorVersion = 21;
  static const _embeddedIosChannel = MethodChannel(
    'com.selxo.mangatan.embedded_mihon',
  );
  static const _launchAttempts = 3;
  static const _embeddedIosLaunchAttempts = 2;
  static Future<void>? _pendingStart;
  static bool _checkedForUpdate = false;
  static http.Client? _installerClient;
  static final setupProgress = ValueNotifier<({int received, int total})?>(
    null,
  );

  static Future<void> _iosLifecycleTransition = Future<void>.value();
  static Process? _windowsProcess;
  static ExtensionServerReadiness? _windowsReadiness;
  static StreamSubscription<String>? _windowsStdout;
  static StreamSubscription<String>? _windowsStderr;
  static int _lifecycleGeneration = 0;
  static bool _iosAppIsForeground = true;
  static bool _iosBridgeWasRequested = false;
  // Only publish the exact loopback URL whose capabilities we verified.
  // A saved fallback URL can change while the same JVM is still running.
  static String? _verifiedIosBaseUrl;
  static bool _iosRestartOnResume = false;
  static int? _iosResumePort;
  static String? _lastIosBridgeError;
  static int? _preferredRestartPort;
  static Timer? _restartTimer;
  static final List<DateTime> _automaticRestartHistory = [];
  static String Function()? _stableReadBaseUrl;
  static void Function(String)? _stableWriteBaseUrl;
  static MExtensionServerPlatform? _stableInstance;

  late final String Function() _readBaseUrl;
  late final void Function(String) _writeBaseUrl;
  late final void Function(String) _writeRuntimeBaseUrl;
  late final void Function() _restoreSavedBaseUrl;

  MExtensionServerPlatform(WidgetRef ref, {bool persistent = false}) {
    final proxyServerState = ref.read(androidProxyServerStateProvider.notifier);
    _readBaseUrl = () => proxyServerState.currentValue;
    _writeBaseUrl = proxyServerState.set;
    _writeRuntimeBaseUrl = proxyServerState.setRuntime;
    _restoreSavedBaseUrl = proxyServerState.restoreSaved;
    if (persistent) {
      _stableReadBaseUrl = _readBaseUrl;
      _stableWriteBaseUrl = _writeBaseUrl;
      _stableInstance = this;
    }
  }

  MExtensionServerPlatform.fromRef(Ref ref) {
    final proxyServerState = ref.read(androidProxyServerStateProvider.notifier);
    _readBaseUrl = () => proxyServerState.currentValue;
    _writeBaseUrl = proxyServerState.set;
    _writeRuntimeBaseUrl = proxyServerState.setRuntime;
    _restoreSavedBaseUrl = proxyServerState.restoreSaved;
  }

  /// The desktop server this process launched, if any. Static because the
  /// platform object can be recreated while the process keeps running.
  static String? _desktopServerStartedThisSession;

  /// Whether the configured JRE and JAR exist, so a replacement can start.
  Future<bool> _hasConfiguredDesktopServer() async {
    final settings = isar.settings.getSync(227);
    return await _isFile(settings?.jrePath ?? '') &&
        await _isFile(settings?.extensionServerPath ?? '');
  }

  Future<bool> check() async {
    return _checkHealth(_baseUrl);
  }

  String get baseUrl => _baseUrl;

  bool get hasBridgeAddress => _baseUrl != _unavailableBaseUrl;

  Future<http.Response> _probe(
    String baseUrl,
    String route,
    Duration timeout,
  ) async {
    // On Windows a connection to the closed port from a previous session
    // can otherwise consume the whole request timeout before Java launches.
    // Limit only TCP establishment on loopback. A live server still has the
    // full response timeout, and remote bridges retain their network policy.
    final client = Platform.isWindows && _isLoopbackServer(baseUrl)
        ? IOClient(
            HttpClient()..connectionTimeout = const Duration(milliseconds: 250),
          )
        : http.Client();
    try {
      return await PerfMetrics.network(
        () => client.get(Uri.parse('$baseUrl$route')).timeout(timeout),
      );
    } finally {
      // A Future timeout alone leaves the underlying socket open.
      client.close();
    }
  }

  Future<bool> _checkHealth(String baseUrl) async {
    if (baseUrl == _unavailableBaseUrl) return false;
    try {
      final res = await _probe(baseUrl, '/', const Duration(seconds: 2));
      if (res.statusCode != 200) return false;
      if (!isDesktop || !_isLoopbackServer(baseUrl)) return true;
      // An unrelated web app may have taken the saved port or the default
      // 8080. Only a recognized bridge may be adopted or asked to stop.
      return res.body.trim() == 'mextensionserver Server Running' ||
          await _supportsMangatanMihonBridge(baseUrl);
    } catch (_) {
      return false;
    }
  }

  Future<void> startServer({
    int? preferredPort,
    bool foregroundRequest = false,
    ({Directory root, ExtensionServerRelease release})? install,
  }) {
    if (Platform.isIOS) {
      _iosBridgeWasRequested = true;
      if (!canStartIosMihonBridge(
        WidgetsBinding.instance.lifecycleState,
        foregroundRequest: foregroundRequest,
        wasForeground: _iosAppIsForeground,
      )) {
        _iosRestartOnResume = true;
        return Future<void>.value();
      }
      _iosAppIsForeground = true;
    }

    final pending = _pendingStart;
    final replacing = isDesktop && install != null;
    if (pending != null && !replacing) return pending;

    // Reserve the whole stop-and-install operation. A source opening while
    // the old JVM shuts down must join the explicit update, not race it.
    final stopping = replacing ? stopServer(switchToLocal: true) : null;
    final generation = _lifecycleGeneration;
    final requestedPort = preferredPort ?? _preferredRestartPort;
    _preferredRestartPort = null;
    late final Future<void> operation;
    Future<void> start() async {
      if (stopping != null) {
        await stopping;
        if (_isCancelled(generation)) return;
      }
      return Platform.isIOS
          ? _startEmbeddedIosBridge(generation, requestedPort)
          : _startServer(generation, requestedPort, install);
    }

    operation = start().whenComplete(() {
      if (identical(_pendingStart, operation)) {
        _pendingStart = null;
        setupProgress.value = null;
      }
    });
    _pendingStart = operation;
    return operation;
  }

  /// Starts the iOS listener for a user-visible operation after any queued
  /// inactive/resumed transition has settled.
  ///
  /// Extension installs can be tapped immediately after iOS returns the app
  /// to active. Starting outside this queue lets the older suspend transition
  /// pause the newly started listener. A second round covers another lifecycle
  /// notification arriving while the first round is completing.
  Future<void> startForegroundServer({int? preferredPort}) async {
    if (!Platform.isIOS) {
      await startServer(preferredPort: preferredPort);
      return;
    }

    for (var round = 0; round < 2; round++) {
      final lifecycleTransition = _iosLifecycleTransition;
      try {
        await lifecycleTransition;
      } catch (_) {}
      await startServer(preferredPort: preferredPort, foregroundRequest: true);
      if (_verifiedIosBaseUrl == _baseUrl &&
          identical(lifecycleTransition, _iosLifecycleTransition)) {
        _iosRestartOnResume = false;
        return;
      }
      if (round == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }
  }

  Future<void> _startEmbeddedIosBridge(
    int generation,
    int? preferredPort,
  ) async {
    var restartPort = preferredPort;
    Object? lastLaunchError;
    try {
      final runningBaseUrl = _baseUrl;
      if (_isLoopbackServer(runningBaseUrl) &&
          await _supportsMangatanMihonBridge(runningBaseUrl)) {
        if (_isCancelled(generation) || !_iosAppIsForeground) return;
        _verifiedIosBaseUrl = runningBaseUrl;
        _lastIosBridgeError = null;
        return;
      }
      _verifiedIosBaseUrl = null;

      final runningUri = Uri.tryParse(runningBaseUrl);
      if (_isLoopbackServer(runningBaseUrl) &&
          runningUri != null &&
          runningUri.port > 0) {
        restartPort ??= runningUri.port;
      }

      // iOS can leave the Java listener thread alive but its socket unusable
      // after device sleep. Native status alone therefore is insufficient:
      // when HTTP health failed, stop the stale listener before restarting it.
      if (await _isEmbeddedIosBridgeRunning()) {
        await _pauseEmbeddedIosBridge();
      }

      for (var attempt = 1; attempt <= _embeddedIosLaunchAttempts; attempt++) {
        if (_isCancelled(generation) || !_iosAppIsForeground) return;
        try {
          final response = await _embeddedIosChannel
              .invokeMapMethod<String, Object?>('start', <String, Object?>{
                'port': attempt == 1 ? restartPort ?? 0 : 0,
              });
          if (_isCancelled(generation)) {
            await _pauseEmbeddedIosBridge();
            return;
          }

          final baseUrl = embeddedMihonBaseUrlFromResponse(response);
          if (baseUrl != null &&
              await _waitForMangatanMihonBridge(
                baseUrl,
                generation,
                deadline: const Duration(seconds: 8),
              )) {
            if (_isCancelled(generation) || !_iosAppIsForeground) return;
            _writeRuntimeBaseUrl(baseUrl);
            _verifiedIosBaseUrl = baseUrl;
            _lastIosBridgeError = null;
            _log('Embedded iPhone Mihon bridge is ready at $baseUrl.');
            return;
          }
          throw StateError('The embedded iOS bridge did not become ready.');
        } catch (error, stackTrace) {
          lastLaunchError = error;
          _log(
            'Embedded iPhone Mihon bridge launch failed on attempt $attempt '
            'of $_embeddedIosLaunchAttempts: $error\n$stackTrace',
            level: LogLevel.warning,
          );
          await _pauseEmbeddedIosBridge();
          if (_isCancelled(generation)) return;
        }
      }

      throw StateError(
        'The embedded iOS bridge did not become ready after '
        '$_embeddedIosLaunchAttempts attempts. Last error: '
        '${lastLaunchError ?? 'unknown startup failure'}',
      );
    } catch (error, stackTrace) {
      _verifiedIosBaseUrl = null;
      _lastIosBridgeError = error.toString();
      _restoreSavedBaseUrl();
      if (_isLoopbackServer(_baseUrl)) {
        // A saved desktop loopback URL points back at the iPhone on iOS and
        // can never reach the user's computer. Do not hide an embedded-runtime
        // failure behind a misleading connection-refused error for that URL.
        _writeRuntimeBaseUrl(_unavailableBaseUrl);
      }
      _log(
        'Embedded iPhone Mihon bridge startup failed; a usable saved external '
        'bridge will be used when available: $error\n$stackTrace',
        level: LogLevel.error,
      );
    }
  }

  Future<bool> _isEmbeddedIosBridgeRunning() async {
    try {
      return await _embeddedIosChannel
              .invokeMethod<bool>('status')
              .timeout(const Duration(seconds: 2)) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> suspendEmbeddedIosBridge() {
    if (!Platform.isIOS) return Future<void>.value();
    _iosAppIsForeground = false;
    _verifiedIosBaseUrl = null;
    if (!_iosBridgeWasRequested) return Future<void>.value();
    _iosRestartOnResume = true;

    return _queueIosLifecycleTransition(() async {
      final currentUri = Uri.tryParse(_baseUrl);
      if (_isLoopbackServer(_baseUrl) &&
          currentUri != null &&
          currentUri.port > 0) {
        _iosResumePort = currentUri.port;
      }
      _lifecycleGeneration++;
      _preferredRestartPort = null;
      _restartTimer?.cancel();
      _restartTimer = null;
      final pending = _pendingStart;
      if (pending != null) {
        try {
          await pending;
        } catch (_) {}
      }
      await _pauseEmbeddedIosBridge();
      _restoreSavedBaseUrl();
      _log('Embedded iPhone Mihon bridge paused for app suspension.');
    });
  }

  Future<void> resumeEmbeddedIosBridge() {
    if (!Platform.isIOS) return Future<void>.value();
    _iosAppIsForeground = true;
    if (!_iosRestartOnResume) return Future<void>.value();

    return _queueIosLifecycleTransition(() async {
      if (!_iosAppIsForeground || !_iosRestartOnResume) return;
      final resumePort = _iosResumePort;
      _iosResumePort = null;
      await startServer(preferredPort: resumePort);
      _iosRestartOnResume =
          !_iosAppIsForeground || _verifiedIosBaseUrl != _baseUrl;
    });
  }

  Future<void> _queueIosLifecycleTransition(
    Future<void> Function() transition,
  ) {
    final queued = _iosLifecycleTransition.then((_) => transition()).catchError(
      (Object error, StackTrace stackTrace) {
        _log(
          'Embedded iPhone Mihon bridge lifecycle transition failed: '
          '$error\n$stackTrace',
          level: LogLevel.error,
        );
      },
    );
    _iosLifecycleTransition = queued;
    return queued;
  }

  Future<void> _startServer(
    int generation,
    int? preferredPort,
    ({Directory root, ExtensionServerRelease release})? install,
  ) async {
    try {
      final currentBaseUrl = _baseUrl;
      // Every source request comes through here, including the factory
      // refresh at launch. One capabilities response already proves health.
      if (isDesktop &&
          currentBaseUrl == _desktopServerStartedThisSession &&
          await _supportsMangatanMihonBridge(currentBaseUrl)) {
        return;
      }
      var isRunning = await _checkHealth(currentBaseUrl);
      if (_isCancelled(generation)) return;
      if (isDesktop &&
          isRunning &&
          _isLoopbackServer(currentBaseUrl) &&
          ((currentBaseUrl != _desktopServerStartedThisSession &&
                  await _hasConfiguredDesktopServer()) ||
              !await _supportsMangatanMihonBridge(currentBaseUrl))) {
        // A server left running by an earlier app session keeps that
        // session's JAR and, on macOS, its Local Network permission, which
        // dies with the old app and then blocks every LAN source. Replace it.
        await _stopDesktopServer(currentBaseUrl);
        isRunning = false;
      }
      if (_isCancelled(generation)) return;
      if (isRunning) return;

      // Preserve an external bridge configuration even if it is temporarily offline.
      if (isDesktop && install == null && !_isLoopbackServer(currentBaseUrl)) {
        return;
      }
      _setBaseUrl(_unavailableBaseUrl);
      final settings = isar.settings.getSync(227);
      var java = settings?.jrePath ?? '';
      var jar = settings?.extensionServerPath ?? '';
      if (!isDesktop) {
        await _tryLaunch(generation, preferredPort, java, jar);
        return;
      }

      var installed = await _isFile(java) && await _isFile(jar);
      if (!installed && install == null) {
        final system = await findSystemExtensionServer();
        if (system != null) {
          java = system.jrePath;
          jar = system.jarPath;
          installed = true;
          _persistResolvedServerPaths(java, jar);
        }
      }
      if (_isCancelled(generation)) return;
      final asset = extensionServerAssetNameForCurrentPlatform();
      Directory? root;
      if (asset != null &&
          (install != null || !_checkedForUpdate || !installed)) {
        try {
          final directory =
              install?.root ??
              await StorageProvider().getExtensionServerDirectory(
                installedJar: jar,
              );
          if (install != null || canAutoUpdateServer(directory, java, jar)) {
            root = directory;
          }
        } catch (error) {
          _log(
            'Extension server directory unavailable: $error',
            level: LogLevel.warning,
          );
        }
      }

      if (root != null && asset != null && !_isCancelled(generation)) {
        _checkedForUpdate = true;
        final installedJar = installed ? jar : '';
        SystemExtensionServerPaths? candidate;
        if (install == null) {
          // A verified bundle can also repair a missing local runtime while
          // offline. Explicit updates always use the requested release.
          candidate = await ExtensionServerInstaller.takeStagedUpdate(
            root,
            asset: asset,
            java: java,
            jar: jar,
          );
          if (_isCancelled(generation)) {
            if (candidate != null) {
              await ExtensionServerInstaller.discard(root, candidate.jarPath);
            }
            return;
          }
          if (installed && candidate == null) {
            final ready = await _tryLaunch(
              generation,
              preferredPort,
              java,
              jar,
            );
            if (_isCancelled(generation)) return;
            if (ready) {
              unawaited(
                _prepareServer(
                  generation,
                  root,
                  asset,
                  installedJar: jar,
                  stageForNextLaunch: true,
                ),
              );
              return;
            }
            // A newer release can still repair this session. Don't retry
            // the same broken runtime or download a downgrade.
            installed = false;
          }
        }
        // First installation, explicit updates and repairs run immediately.
        candidate ??= await _prepareServer(
          generation,
          root,
          asset,
          installedJar: installedJar,
          release: install?.release,
        );
        if (candidate != null) {
          if (!_isCancelled(generation) &&
              await _tryLaunch(
                generation,
                preferredPort,
                candidate.jrePath,
                candidate.jarPath,
              )) {
            _persistResolvedServerPaths(candidate.jrePath, candidate.jarPath);
            // The new server has passed its handshake and the paths are
            // persisted. Removing a whole old JRE on a synced Windows drive
            // must not block source requests waiting on the shared launch.
            unawaited(ExtensionServerInstaller.discard(root, jar));
            return;
          }
          await ExtensionServerInstaller.discard(root, candidate.jarPath);
        }
      }

      // A failed release, an interrupted connection or a bad JRE must leave
      // the last known working pair available for this session.
      if (installed && !_isCancelled(generation)) {
        await _tryLaunch(generation, preferredPort, java, jar);
      }
    } catch (error, stackTrace) {
      _setBaseUrl(_unavailableBaseUrl);
      _log(
        'Mihon bridge startup failed: $error\n$stackTrace',
        level: LogLevel.error,
      );
    }
  }

  Future<SystemExtensionServerPaths?> _prepareServer(
    int generation,
    Directory root,
    String asset, {
    required String installedJar,
    ExtensionServerRelease? release,
    bool stageForNextLaunch = false,
  }) async {
    final client = _installerClient = http.Client();
    try {
      if (!stageForNextLaunch) setupProgress.value = (received: 0, total: 0);
      return await ExtensionServerInstaller(client).prepare(
        root,
        asset: asset,
        release: release,
        stageForNextLaunch: stageForNextLaunch,
        installedVersion: resolveInstalledExtensionServerVersion(installedJar),
        onProgress: (received, total) {
          if (stageForNextLaunch || _isCancelled(generation)) return;
          final previous = setupProgress.value?.received ?? 0;
          if (received == total || received - previous >= 256 * 1024) {
            setupProgress.value = (received: received, total: total);
          }
        },
      );
    } catch (error) {
      if (!_isCancelled(generation)) {
        _log('Extension server setup failed: $error', level: LogLevel.warning);
      }
      return null;
    } finally {
      client.close();
      // A manual update can supersede a background download.
      if (identical(_installerClient, client)) {
        _installerClient = null;
      }
    }
  }

  Future<bool> _tryLaunch(
    int generation,
    int? preferredPort,
    String jrePath,
    String serverJarPath,
  ) async {
    if (Platform.isLinux) {
      final incompatibility = await _describeJreIncompatibility(jrePath);
      if (incompatibility != null) {
        _log(incompatibility, level: LogLevel.error);
        return false;
      }
    }

    for (var attempt = 1; attempt <= _launchAttempts; attempt++) {
      if (_isCancelled(generation)) return false;
      final port = attempt == 1 && preferredPort != null
          ? preferredPort
          : await _allocatePort();
      final baseUrl = 'http://127.0.0.1:$port';
      try {
        final watch = Stopwatch()..start();
        await _launchServer(port, jrePath, serverJarPath);
        final spawnMs = watch.elapsedMilliseconds;
        final isReady =
            !isDesktop ||
            await _waitForMangatanMihonBridge(baseUrl, generation);
        if (_isCancelled(generation)) {
          await _discardLaunch(baseUrl);
          return false;
        }
        if (isReady) {
          _desktopServerStartedThisSession = baseUrl;
          _setBaseUrl(baseUrl);
          _log(
            'Mihon bridge is ready at $baseUrl '
            '(launch=${spawnMs}ms, ready=${watch.elapsedMilliseconds}ms).',
          );
          return true;
        }
        _log(
          'Mihon bridge did not become ready at $baseUrl '
          '(attempt $attempt of $_launchAttempts).',
          level: LogLevel.warning,
        );
      } catch (error, stackTrace) {
        _log(
          'Mihon bridge launch failed on attempt $attempt of '
          '$_launchAttempts: $error\n$stackTrace',
          level: LogLevel.error,
        );
      }
      await _discardLaunch(baseUrl);
      if (_isCancelled(generation)) return false;
    }

    return false;
  }

  /// Closing the app must leave a user-supplied proxy address in Settings.
  /// Clear it only for an explicit switch back to a local installation.
  Future<void> stopServer({bool switchToLocal = false}) async {
    _lifecycleGeneration++;
    _installerClient?.close();
    _preferredRestartPort = null;
    _restartTimer?.cancel();
    _restartTimer = null;
    final pending = _pendingStart;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
    }
    if (Platform.isIOS) {
      _verifiedIosBaseUrl = null;
      await _stopEmbeddedIosBridge();
      _restoreSavedBaseUrl();
      return;
    }
    final baseUrl = _baseUrl;
    if (isDesktop &&
        baseUrl != _unavailableBaseUrl &&
        baseUrl == _desktopServerStartedThisSession &&
        _isLoopbackServer(baseUrl)) {
      try {
        await _probe(baseUrl, '/stop', const Duration(seconds: 2));
      } catch (_) {}
    }
    try {
      if (Platform.isWindows) {
        await _stopWindowsProcess();
      }
      await MExtensionServer().stopServer();
    } catch (_) {}
    _desktopServerStartedThisSession = null;
    if (!isDesktop || switchToLocal || _isLoopbackServer(_baseUrl)) {
      _setBaseUrl(_unavailableBaseUrl);
    }
  }

  Future<void> _stopEmbeddedIosBridge() async {
    try {
      await _embeddedIosChannel.invokeMethod<void>('stop');
    } catch (error, stackTrace) {
      _log(
        'Embedded iPhone Mihon bridge stop failed: $error\n$stackTrace',
        level: LogLevel.warning,
      );
    }
  }

  Future<void> _pauseEmbeddedIosBridge() async {
    _verifiedIosBaseUrl = null;
    try {
      await _embeddedIosChannel.invokeMethod<void>('pause');
    } catch (error, stackTrace) {
      _log(
        'Embedded iPhone Mihon bridge pause failed: $error\n$stackTrace',
        level: LogLevel.warning,
      );
    }
  }

  bool _isCancelled(int generation) => generation != _lifecycleGeneration;

  String get _baseUrl {
    for (final read in [_stableReadBaseUrl, _readBaseUrl]) {
      try {
        final value = read?.call();
        if (value != null) return value;
      } catch (_) {}
    }
    return isar.settings
            .where()
            .idEqualTo(227)
            .androidProxyServerProperty()
            .findFirstSync() ??
        _unavailableBaseUrl;
  }

  void _setBaseUrl(String value) {
    if (_baseUrl == value) return;
    for (final write in [_stableWriteBaseUrl, _writeBaseUrl]) {
      try {
        if (write == null) continue;
        write(value);
        return;
      } catch (_) {}
    }
    final settings = isar.settings.getSync(227);
    if (settings == null) return;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings
          ..androidProxyServer = value
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<bool> _isFile(String filePath) async {
    return filePath.isNotEmpty && await File(filePath).exists();
  }

  void _persistResolvedServerPaths(String jrePath, String serverJarPath) {
    final settings = isar.settings.getSync(227);
    if (settings == null) return;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings
          ..jrePath = jrePath
          ..extensionServerPath = serverJarPath
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Returns an actionable error when [jrePath] is too old to run the server
  /// JAR, or null when it looks usable (including when the version can't be
  /// determined — never block a launch on a failed probe).
  ///
  /// On Linux the plugin redirects the JVM's stdout and stderr to /dev/null,
  /// so an UnsupportedClassVersionError would otherwise surface only as
  /// three silent 20-second readiness timeouts.
  Future<String?> _describeJreIncompatibility(String jrePath) async {
    final version = await _readJreMajorVersion(jrePath);
    if (version == null || version >= _minimumJreMajorVersion) return null;
    return 'The Mihon bridge was not started because "$jrePath" is Java '
        '$version, but the extension server requires Java '
        '$_minimumJreMajorVersion or newer. Install a supported runtime (on '
        'Arch Linux: pacman -S jre$_minimumJreMajorVersion-openjdk) or use '
        'Settings > Browse > Extension server to download the bundled runtime.';
  }

  Future<int?> _readJreMajorVersion(String jrePath) async {
    // Both the bundled runtime and standard JDKs ship this file. Follow
    // distro symlinks so we don't start a second JVM just to ask its version.
    try {
      final executable = File(await File(jrePath).resolveSymbolicLinks());
      if (path.basename(executable.parent.path) == 'bin') {
        final release = File(
          path.join(executable.parent.parent.path, 'release'),
        );
        final version = parseJreMajorVersion(await release.readAsString());
        if (version != null) return version;
      }
    } on FileSystemException {
      // Wrappers and custom runtimes may not have a release file.
    } on FormatException {
      // Fall back to asking the executable.
    }
    try {
      final result = await Process.run(jrePath, [
        '-version',
      ]).timeout(const Duration(seconds: 10));
      // `java -version` writes to stderr for historical reasons; older builds
      // and some wrappers use stdout, so scan both.
      return parseJreMajorVersion('${result.stderr}\n${result.stdout}');
    } catch (_) {
      return null;
    }
  }

  Future<int> _allocatePort() async {
    final socket = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close(force: true);
    return port;
  }

  Future<void> _launchServer(
    int port,
    String jrePath,
    String serverJarPath,
  ) async {
    if (Platform.isWindows) {
      await _startWindowsProcess(port, jrePath, serverJarPath);
    } else if (isDesktop) {
      await MExtensionServer().startServer(
        port,
        jvmPath: jrePath,
        serverJarPath: serverJarPath,
      );
    } else {
      await MExtensionServer().startServer(port);
    }
  }

  Future<void> _startWindowsProcess(
    int port,
    String jrePath,
    String serverJarPath,
  ) async {
    await _stopWindowsProcess();

    final process = await startWindowsExtensionServer(
      java: jrePath,
      jar: serverJarPath,
      port: port,
    );
    _windowsProcess = process;
    final readiness = _windowsReadiness = ExtensionServerReadiness(port);
    final generation = _lifecycleGeneration;
    _windowsStdout = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
          readiness.onOutput(line);
          _log('[Mihon bridge stdout] $line');
        });
    _windowsStderr = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) =>
              _log('[Mihon bridge stderr] $line', level: LogLevel.warning),
        );
    unawaited(
      process.exitCode.then((exitCode) {
        readiness.onExit();
        if (identical(_windowsProcess, process)) {
          _windowsProcess = null;
          _log(
            'Mihon bridge process exited with code $exitCode.',
            level: exitCode == 0 ? LogLevel.info : LogLevel.error,
          );
          try {
            if (_baseUrl == 'http://127.0.0.1:$port') {
              _setBaseUrl(_unavailableBaseUrl);
            }
          } catch (_) {
            return;
          }
          final now = DateTime.now();
          _automaticRestartHistory.removeWhere(
            (restart) => now.difference(restart) > const Duration(minutes: 1),
          );
          if (!_isCancelled(generation) &&
              _pendingStart == null &&
              _automaticRestartHistory.length < 2) {
            _automaticRestartHistory.add(now);
            _preferredRestartPort = port;
            _restartTimer?.cancel();
            _restartTimer = Timer(const Duration(milliseconds: 500), () {
              _restartTimer = null;
              unawaited(startServer());
            });
          }
        }
      }),
    );
  }

  Future<void> _stopWindowsProcess() async {
    final process = _windowsProcess;
    _windowsReadiness?.onExit();
    _windowsReadiness = null;
    _windowsProcess = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }
    await _windowsStdout?.cancel();
    await _windowsStderr?.cancel();
    _windowsStdout = null;
    _windowsStderr = null;
  }

  bool _isLoopbackServer(String baseUrl) {
    final host = Uri.tryParse(baseUrl)?.host;
    return host == InternetAddress.loopbackIPv4.address ||
        host == InternetAddress.loopbackIPv6.address ||
        host == 'localhost';
  }

  Future<bool> _supportsMangatanMihonBridge(
    String baseUrl, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    if (baseUrl == _unavailableBaseUrl) return false;
    try {
      final response = await _probe(baseUrl, '/capabilities', timeout);
      if (response.statusCode != 200) return false;
      final capabilities = jsonDecode(response.body) as Map<String, dynamic>;
      return (capabilities['mangatanMihonBridge'] as num?)?.toInt() == 1 &&
          capabilities['sourceFactory'] == true &&
          capabilities['preferenceCallbacks'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _supportsYouTubeResolver(
    String baseUrl, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    try {
      final response = await _probe(baseUrl, '/capabilities', timeout);
      if (response.statusCode != 200) return false;
      final capabilities = jsonDecode(response.body) as Map<String, dynamic>;
      return capabilities['youtubeResolver'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _waitForMangatanMihonBridge(
    String baseUrl,
    int generation, {
    Duration deadline = const Duration(seconds: 20),
  }) async {
    // A portable JRE can be cold and antivirus/OneDrive scanning can delay the
    // first class load substantially on Windows.
    final readiness =
        _windowsReadiness ?? ExtensionServerReadiness(Uri.parse(baseUrl).port);
    return readiness.wait(
      probe: () => _supportsMangatanMihonBridge(
        baseUrl,
        timeout: const Duration(milliseconds: 500),
      ),
      cancelled: () =>
          _isCancelled(generation) ||
          (Platform.isWindows && _windowsProcess == null),
      deadline: deadline,
    );
  }

  Future<void> _discardLaunch(String baseUrl) async {
    // A failed Windows launch owns only its child process. The port may
    // still be closed (or belong to another application). Do not wait for
    // /stop and health timeouts on each failed attempt.
    if (Platform.isWindows) return _stopWindowsProcess();
    return _stopDesktopServer(baseUrl);
  }

  Future<void> _stopDesktopServer(String baseUrl) async {
    try {
      await _probe(baseUrl, '/stop', const Duration(seconds: 2));
    } catch (_) {}
    try {
      await MExtensionServer().stopServer();
    } catch (_) {}
    if (Platform.isWindows) {
      await _stopWindowsProcess();
    }
    await waitForExtensionServerShutdown(
      isRunning: () => _checkHealth(baseUrl),
    );
  }

  void _log(String message, {LogLevel level = LogLevel.info}) {
    AppLogger.log(message, logLevel: level);
    if (kDebugMode) debugPrint(message);
  }
}

Future<String?> prepareYouTubeResolverBridge() async {
  if (!isDesktop && !Platform.isIOS) return null;
  final server = MExtensionServerPlatform._stableInstance;
  if (server == null) return null;

  await server.startForegroundServer();
  final baseUrl = server.baseUrl;
  if (baseUrl == MExtensionServerPlatform._unavailableBaseUrl ||
      !server._isLoopbackServer(baseUrl) ||
      !await server._supportsYouTubeResolver(baseUrl)) {
    return null;
  }
  return baseUrl;
}

/// Restarts the embedded listener before a reader retries a transient Mihon
/// image URL. Image tokens live in the retained JVM, so only the loopback
/// origin needs to be updated if iOS could not reclaim the previous port.
Future<String> prepareActiveIosMihonProxyUrl(String url) async {
  if (!Platform.isIOS || !isLoopbackMihonImageProxyUrl(url)) return url;

  // Wake the bridge before the first restored reader request. Concurrent
  // pages await the same pending launch; later healthy requests take this
  // synchronous fast path and avoid per-image capability probes.
  final active = MExtensionServerPlatform._verifiedIosBaseUrl;
  if (active != null &&
      !MExtensionServerPlatform._iosRestartOnResume &&
      MExtensionServerPlatform._pendingStart == null &&
      active == MExtensionServerPlatform._stableInstance?.baseUrl) {
    // A resumed listener can have a new port. Reuse its retained tokens
    // without first waiting for a request to the old listener to fail.
    return resolveMihonImageUrl(active, url);
  }
  return resolveActiveIosMihonProxyUrl(url);
}

Future<String> resolveActiveIosMihonProxyUrl(String url) async {
  if (!Platform.isIOS || !isLoopbackMihonImageProxyUrl(url)) return url;

  final server = MExtensionServerPlatform._stableInstance;
  final proxyUri = Uri.tryParse(url);
  if (server == null || proxyUri == null) return url;

  await server.startForegroundServer(
    preferredPort: proxyUri.hasPort && proxyUri.port > 0 ? proxyUri.port : null,
  );
  final baseUrl = server.baseUrl;
  if (baseUrl != MExtensionServerPlatform._verifiedIosBaseUrl) {
    return url;
  }
  return resolveMihonImageUrl(baseUrl, url);
}

Future<String> prepareMihonBridge(Ref ref, Source? source) async {
  final server = MExtensionServerPlatform.fromRef(ref);
  if ((isDesktop || Platform.isIOS) &&
      source?.sourceCodeLanguage == SourceCodeLanguage.mihon) {
    await server.startForegroundServer();
    // The shared foreground start has just verified /capabilities. Reuse
    // that result across concurrent callers instead of probing once per
    // source. Non-Mihon operations never need to contact this listener.
    final baseUrl = server.baseUrl;
    if (baseUrl == MExtensionServerPlatform._unavailableBaseUrl ||
        (Platform.isIOS &&
            server._isLoopbackServer(baseUrl) &&
            MExtensionServerPlatform._verifiedIosBaseUrl != baseUrl)) {
      throw MihonBridgeUnavailableException(
        Platform.isIOS ? MExtensionServerPlatform._lastIosBridgeError : null,
      );
    }
    return baseUrl;
  }
  return server.baseUrl;
}

class MihonBridgeUnavailableException implements Exception {
  const MihonBridgeUnavailableException([this.detail]);

  final String? detail;

  @override
  String toString() {
    if (!Platform.isIOS) {
      return 'The Mihon bridge could not be started. Check the configured JRE '
          'and extension-server JAR, then try again.';
    }
    final reason = detail?.trim();
    return 'The on-device Mihon bridge could not be restarted.'
        '${reason == null || reason.isEmpty ? '' : ' $reason'}';
  }
}
