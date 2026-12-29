import 'dart:async';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/modules/more/settings/general/providers/general_state_provider.dart';
import 'package:mangayomi/modules/webview/browser_unavailable.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/external_browser.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/utils/share.dart';

class MangaWebView extends ConsumerStatefulWidget {
  final String url;
  final String title;
  const MangaWebView({super.key, required this.url, required this.title});

  @override
  ConsumerState<MangaWebView> createState() => _MangaWebViewState();
}

class _MangaWebViewState extends ConsumerState<MangaWebView> {
  MyInAppBrowser? browser;
  double _progress = 0;
  final _linux = defaultTargetPlatform == TargetPlatform.linux;
  final _windows = defaultTargetPlatform == TargetPlatform.windows;
  bool _initialized = false;
  Timer? _startupTimer;
  bool _openFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    if (_linux || _windows) {
      unawaited(_runWebViewDesktop());
    }
  }

  @override
  void dispose() {
    // Always stop the cookie poll, even if the route is popped externally
    // (e.g. router/back) without going through _popWebviewRoute — otherwise the
    // periodic timer keeps hitting a closed WebView and pins this State.
    _startupTimer?.cancel();
    _cookieTimer?.cancel();
    if (_linux) {
      _closeDesktopWebview();
    } else {
      _closeBrowser();
    }
    super.dispose();
  }

  bool _browserClosed = false;

  /// Closes and disposes the Windows in-app browser at most once. It can be
  /// asked to close from three places for one teardown (the in-app close
  /// button, the native window's own close via onExit, and dispose()) —
  /// disposing twice crashes with "used after being disposed".
  void _closeBrowser() {
    if (_browserClosed) return;
    _browserClosed = true;
    if (_webViewController != null) unawaited(_closeWindowsWindow());
    // If native creation is still pending, let its callback close the window.
    // Destroying the browser while WebView2 is attaching can race that callback.
  }

  Future<void> _closeWindowsWindow() async {
    final window = browser;
    if (window == null || !window.isOpened()) return;
    try {
      // The Windows plugin disposes its controller before delivering onExit.
      await window.close();
    } catch (error, stack) {
      if (window.isOpened()) window.dispose();
      recordError(error, stack: stack, source: 'webview close');
    }
  }

  Webview? _desktopWebview;
  Timer? _cookieTimer;
  bool _webviewClosed = false;
  bool _routePopped = false;

  /// Closes the native desktop WebView window at most once. On Linux the close
  /// can be triggered from three places for a single teardown (the in-app
  /// button, the `onClose` callback after the user closes the window, and
  /// `dispose()`). Closing more than once removes the WebView's FlView and then
  /// the GTK embedder paints the now-invalid view on the next frame → SIGSEGV.
  /// Guarding it keeps the app from aggravating that. See #752.
  void _closeDesktopWebview() {
    if (_webviewClosed) return;
    _webviewClosed = true;
    final view = _desktopWebview;
    if (view != null) unawaited(_closeWindow(view));
  }

  Future<void> _closeWindow(Webview view) async {
    try {
      await view.close();
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'webview close');
    }
  }

  /// Pops this route at most once and stops the cookie poll.
  void _popWebviewRoute() {
    if (_routePopped) return;
    _routePopped = true;
    _startupTimer?.cancel();
    _cookieTimer?.cancel();
    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _runWebViewDesktop() async {
    _startupTimer = Timer(browserStartupTimeout, () {
      _showOpenFailure(TimeoutException('Browser creation timed out'));
    });
    try {
      await _openDesktop();
    } catch (error, stack) {
      _showOpenFailure(error, stack);
      if (_linux) {
        _closeDesktopWebview();
      } else if (!_browserClosed || browser?.isOpened() == true) {
        _browserClosed = true;
        browser?.dispose();
      }
    }
  }

  void _showOpenFailure(Object error, [StackTrace? stack]) {
    _startupTimer?.cancel();
    if (!mounted || _routePopped || _openFailed) return;
    recordError(error, stack: stack, source: 'webview startup');
    setState(() => _openFailed = true);
  }

  void _browserReady() {
    _startupTimer?.cancel();
    if (_openFailed) setState(() => _openFailed = false);
  }

  Future<void> _openDesktop() async {
    if (_linux) {
      // Like Windows, the controls live in this screen rather than in the
      // webview window, so the native title bar only shows the title and host.
      // Opened as a child of this window and centred on it, so size it to
      // cover the area below the toolbar.
      final size = MediaQuery.sizeOf(context);
      final view = await WebviewWindow.create(
        configuration: CreateConfiguration(
          title: widget.title,
          brightness: Brightness.dark,
          titleBar: const TitleBarOptions(
            showNavigation: false,
            showReload: false,
          ),
          windowWidth: (size.width - 64).round(),
          windowHeight: (size.height - 180).round(),
        ),
      );
      if (!mounted || _routePopped || _webviewClosed) {
        await _closeWindow(view);
        return;
      }
      _desktopWebview = view;
      unawaited(
        view.onClose.then((_) {
          if (_webviewClosed) return;
          _webviewClosed = true;
          _popWebviewRoute();
        }),
      );
      final navigation = view.navigationState;
      navigation.addListener(() {
        if (!mounted || _routePopped || _webviewClosed) return;
        final state = navigation.value;
        setState(() {
          _progress = state.isLoading ? 0 : 1;
          _canGoback = state.canGoBack;
          _canGoForward = state.canGoForward;
          if (state.title?.isNotEmpty == true) _title = state.title!;
        });
      });
      await view.launch(widget.url);
      if (!mounted || _routePopped || _webviewClosed) return;
      _browserReady();

      var polling = false;
      _cookieTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
        if (polling) return;
        polling = true;
        try {
          // The native cookie query is scoped to the current main frame,
          // which can change during a login redirect.
          final url = await view.evaluateJavaScript("location.href") as String?;
          if (!mounted || _routePopped || _webviewClosed) return;
          if (url != null && url != 'about:blank' && url != _url) {
            setState(() => _url = url);
          }
          final location = MClient.sourceCookieLocation(widget.url, url);
          if (location == null) return;
          final cookieList = await view.getAllCookies();
          if (!mounted || _routePopped || _webviewClosed) return;
          final ua =
              await view.evaluateJavaScript("navigator.userAgent") as String? ??
              "";
          final cookie = cookieList
              .where((e) {
                final domain = e.domain.toLowerCase().replaceFirst(
                  RegExp(r'^\.'),
                  '',
                );
                return domain.isNotEmpty &&
                    (!e.secure || location.scheme == 'https') &&
                    (location.host == domain ||
                        location.host.endsWith('.$domain'));
              })
              .map((e) => "${e.name}=${e.value}")
              .join(";");
          if (!mounted ||
              _routePopped ||
              _webviewClosed ||
              _url != url ||
              cookie.isEmpty) {
            return;
          }
          await MClient.setCookie(
            location.toString(),
            ua,
            null,
            cookie: cookie,
          );
        } catch (e, stackTrace) {
          if (!_webviewClosed) {
            recordError(e, stack: stackTrace, source: 'webview cookie poll');
          }
        } finally {
          polling = false;
        }
      });
    } else {
      final ua = ref.read(userAgentStateProvider);
      browser = MyInAppBrowser(
        controller: (controller) {
          if (_browserClosed || _routePopped || !mounted) {
            unawaited(_closeWindowsWindow());
            return;
          }
          _webViewController = controller;
          _browserReady();
        },
        onProgress: (progress) {
          if (!mounted || _browserClosed || _routePopped) return;
          if (_progress == progress / 100) return;
          setState(() => _progress = progress / 100);
          // WebView2 can emit many progress ticks per page. Avoid four
          // platform round trips per tick and out-of-order state updates.
          if (progress == 100) unawaited(_refreshNavigation(++_navigation));
        },
        onExitCallback: () {
          if (_browserClosed) return;
          _browserClosed = true;
          if (_webViewController == null) {
            // WebView2 also emits onExit when native initialization fails.
            _showOpenFailure(StateError('Browser exited before creation'));
            return;
          }
          _popWebviewRoute();
        },
      );
      await browser!.openUrlRequest(
        urlRequest: URLRequest(url: WebUri(widget.url)),
        settings: InAppBrowserClassSettings(
          browserSettings: InAppBrowserSettings(
            presentationStyle: ModalPresentationStyle.POPOVER,
          ),
          webViewSettings: InAppWebViewSettings(
            isInspectable: kDebugMode,
            useShouldOverrideUrlLoading: true,
            userAgent: ua == defaultUserAgent ? null : ua,
          ),
        ),
      );
    }
  }

  int _navigation = 0;

  Future<void> _refreshNavigation(int navigation) async {
    final controller = _webViewController;
    if (controller == null) return;
    try {
      final (back, forward, title, url) = await (
        controller.canGoBack(),
        controller.canGoForward(),
        controller.getTitle(),
        controller.getUrl(),
      ).wait;
      if (!mounted ||
          _browserClosed ||
          _routePopped ||
          _progress < 1 ||
          navigation != _navigation) {
        return;
      }
      setState(() {
        if (url != null) _url = url.toString();
        _title = title ?? widget.title;
        _canGoback = back;
        _canGoForward = forward;
      });
    } catch (error, stack) {
      if (!_browserClosed) {
        recordError(error, stack: stack, source: 'webview navigation');
      }
    }
  }

  InAppWebViewController? _webViewController;
  late String _url = widget.url;
  late String _title = widget.title;
  bool _canGoback = false;
  bool _canGoForward = false;
  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context);
    return Material(
      child: SafeArea(
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) {
              _routePopped = true;
              _cookieTimer?.cancel();
              _startupTimer?.cancel();
              return;
            }
            final canGoback = await _webViewController?.canGoBack();
            if (canGoback ?? false) {
              _webViewController?.goBack();
            } else if (context.mounted) {
              context.pop();
            }
          },
          child: Column(
            children: [
              SizedBox(
                height: AppBar().preferredSize.height,
                child: Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        dense: true,
                        subtitle: Text(
                          _url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.shiori.caption,
                        ),
                        title: Text(
                          _title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.shiori.text.row.copyWith(
                            color: context.shiori.color.fg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        leading: IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .closeButtonTooltip,
                          onPressed: () {
                            if (_linux) {
                              _closeDesktopWebview();
                            } else if (_windows) {
                              _closeBrowser();
                            }
                            _popWebviewRoute();
                          },
                          icon: const Icon(Symbols.close_rounded, fill: 1),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      icon: Icon(
                        Symbols.arrow_back_rounded,
                        fill: 1,
                        color: _canGoback
                            ? null
                            : context.shiori.color.fg.withValues(
                                alpha: Alphas.disabled,
                              ),
                      ),
                      onPressed: _canGoback
                          ? () {
                              if (_linux) {
                                _desktopWebview?.back();
                              } else {
                                _webViewController?.goBack();
                              }
                            }
                          : null,
                    ),
                    IconButton(
                      tooltip: context.l10n.go_forward,
                      icon: Icon(
                        Symbols.arrow_forward_rounded,
                        fill: 1,
                        color: _canGoForward
                            ? null
                            : context.shiori.color.fg.withValues(
                                alpha: Alphas.disabled,
                              ),
                      ),
                      onPressed: _canGoForward
                          ? () {
                              if (_linux) {
                                _desktopWebview?.forward();
                              } else {
                                _webViewController?.goForward();
                              }
                            }
                          : null,
                    ),
                    ShioriMenuButton(
                      tooltip: MaterialLocalizations.of(context)
                          .moreButtonTooltip,
                      items: [
                        ShioriMenuItem(
                          label: l10n!.refresh,
                          icon: Symbols.refresh_rounded,
                          onSelected: () => _linux
                              ? _desktopWebview?.reload()
                              : _webViewController?.reload(),
                        ),
                        ShioriMenuItem(
                          label: l10n.share,
                          icon: Symbols.share_rounded,
                          onSelected: () {
                            final box =
                                context.findRenderObject() as RenderBox?;
                            shareOrCopy(
                              ShareParams(
                                text: _url,
                                sharePositionOrigin:
                                    box!.localToGlobal(Offset.zero) & box.size,
                              ),
                            );
                          },
                        ),
                        ShioriMenuItem(
                          label: l10n.open_in_browser,
                          icon: Symbols.open_in_browser_rounded,
                          onSelected: () => _linux || _windows
                              ? ExternalBrowser.open(_url)
                              : InAppBrowser.openWithSystemBrowser(
                                  url: WebUri(_url),
                                ),
                        ),
                        null,
                        ShioriMenuItem(
                          label: l10n.clear_cookie,
                          icon: Symbols.cookie_rounded,
                          destructive: true,
                          onSelected: () {
                            if (_linux) {
                              WebviewWindow.clearAll();
                            } else {
                              CookieManager.instance().deleteAllCookies();
                            }
                            MClient.deleteAllCookies(_url);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              !_openFailed && _progress < 1.0
                  // The Linux webview only says whether it is loading.
                  ? ShioriProgressBar(
                      value: _linux ? null : _progress,
                      height: 2,
                    )
                  : Container(),
              if (_openFailed) Expanded(child: BrowserUnavailable(url: _url)),
              if (!_linux && !_windows)
                Expanded(
                  // Android's WebView drives its own d-pad focus once it
                  // has focus, but nothing here ever gave it any, so on a
                  // TV the remote could not reach into the page at all.
                  // That matters most for a Cloudflare challenge, which
                  // is the whole reason this screen exists. Autofocus it
                  // on TV so the keys land in the page rather than the
                  // toolbar.
                  child: Focus(
                    autofocus: isTv,
                    child: InAppWebView(
                      webViewEnvironment: webViewEnvironment,
                      onWebViewCreated: (controller) async {
                        _webViewController = controller;
                      },
                      onLoadStart: (controller, url) async {
                        if (!mounted || url == null) return;
                        setState(() {
                          _url = url.toString();
                        });
                      },
                      shouldOverrideUrlLoading:
                          (controller, navigationAction) async {
                            final uri = navigationAction.request.url;
                            if (uri == null) {
                              return NavigationActionPolicy.CANCEL;
                            }
                            if (![
                              "http",
                              "https",
                              "file",
                              "chrome",
                              "data",
                              "javascript",
                              "about",
                            ].contains(uri.scheme)) {
                              if (await canLaunchUrl(uri)) {
                                await launchUrl(uri);
                                return NavigationActionPolicy.CANCEL;
                              }
                            }
                            return NavigationActionPolicy.ALLOW;
                          },
                      onLoadStop: (controller, url) async {
                        if (mounted && url != null) {
                          setState(() {
                            _url = url.toString();
                          });
                        }
                      },
                      onProgressChanged: (controller, progress) async {
                        if (mounted) {
                          setState(() {
                            _progress = progress / 100;
                          });
                        }
                      },
                      onUpdateVisitedHistory:
                          (controller, url, isReload) async {
                            if (!mounted || url == null) return;
                            final ua =
                                await controller.evaluateJavascript(
                                  source: "navigator.userAgent",
                                ) ??
                                "";
                            await MClient.setCookie(
                              url.toString(),
                              ua,
                              controller,
                            );
                            final canGoback = await controller.canGoBack();
                            final canGoForward = await controller
                                .canGoForward();
                            final title = await controller.getTitle();
                            if (mounted) {
                              setState(() {
                                _url = url.toString();
                                _title = title ?? widget.title;
                                _canGoback = canGoback;
                                _canGoForward = canGoForward;
                              });
                            }
                          },
                      initialUrlRequest: URLRequest(url: WebUri(widget.url)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyInAppBrowser extends InAppBrowser {
  final void Function(InAppWebViewController) controller;
  final void Function(int) onProgress;
  final void Function() onExitCallback;
  MyInAppBrowser({
    required this.controller,
    required this.onProgress,
    required this.onExitCallback,
  }) : super(webViewEnvironment: webViewEnvironment);

  @override
  void onBrowserCreated() {
    final view = webViewController;
    if (view != null) controller(view);
  }

  @override
  void onProgressChanged(progress) {
    onProgress.call(progress);
  }

  @override
  void onExit() {
    onExitCallback.call();
  }

  @override
  void onLoadStop(url) async {
    final view = webViewController;
    if (view == null || url == null) return;
    try {
      final ua =
          await view.evaluateJavascript(source: "navigator.userAgent") ?? "";
      if (isOpened()) await MClient.setCookie(url.toString(), ua, view);
    } catch (error, stack) {
      if (isOpened()) {
        recordError(error, stack: stack, source: 'webview cookies');
      }
    }
  }

  @override
  Future<NavigationActionPolicy> shouldOverrideUrlLoading(
    navigationAction,
  ) async {
    final uri = navigationAction.request.url;
    if (uri == null) return NavigationActionPolicy.CANCEL;
    if (![
      "http",
      "https",
      "file",
      "chrome",
      "data",
      "javascript",
      "about",
    ].contains(uri.scheme)) {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return NavigationActionPolicy.CANCEL;
      }
    }
    return NavigationActionPolicy.ALLOW;
  }
}
