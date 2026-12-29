import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mangayomi/utils/system_ui.dart';

void setPlayerLandscape(bool enabled) {
  SystemChrome.setPreferredOrientations([
    if (!enabled) DeviceOrientation.portraitUp,
    if (!enabled) DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
}

/// The incoming episode can already be visible when the outgoing route is
/// disposed. Only release the session's orientation and overlays on exit.
void restorePlayerSystemUi({
  required bool isDesktop,
  required bool isEpisodeReplacement,
}) {
  if (isEpisodeReplacement) return;
  if (!isDesktop) setPlayerLandscape(false);
  restoreSystemUI();
}

/// Some platform versions can accept a PiP request but never report either
/// success or failure. Restore normal background handling if it never starts.
class PictureInPictureStartup {
  Timer? _timer;

  void start({
    required Future<bool> Function() isActive,
    required VoidCallback onFailure,
  }) {
    cancel();
    late final Timer timer;
    timer = Timer(const Duration(seconds: 8), () async {
      var active = false;
      try {
        active = await isActive().timeout(const Duration(seconds: 2));
      } catch (_) {
        // A disposed or unsupported native controller has no active session.
      }
      if (_timer != timer) return;
      _timer = null;
      if (!active) onFailure();
    });
    _timer = timer;
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Cancels every player listener before releasing the native player.
///
/// `Player.dispose()` already stops playback. Starting `Player.stop()` and
/// `Player.dispose()` at the same time races media_kit's native lock and can
/// terminate desktop builds while a route is being popped.
Future<void> disposePlaybackSession({
  required Iterable<Future<void>> listenerCancellations,
  Future<void> Function()? beforeDisposePlayer,
  required Future<void> Function() disposePlayer,
}) async {
  try {
    await Future.wait(listenerCancellations);
  } finally {
    try {
      await beforeDisposePlayer?.call();
    } finally {
      await disposePlayer();
    }
  }
}

/// Removes a platform texture from Flutter's render tree and gives the raster
/// thread time to finish any frame that still refers to it.
Future<void> retirePlaybackSurface({
  required void Function() hideSurface,
  required Future<void> Function() waitForFrame,
  Duration rasterDrainDelay = const Duration(milliseconds: 100),
}) async {
  hideSurface();
  await waitForFrame();
  if (rasterDrainDelay > Duration.zero) {
    await Future<void>.delayed(rasterDrainDelay);
  }
}

/// Windows can invalidate ANGLE/D3D textures while a window is minimized or
/// the machine enters Modern Standby. Remove the video surface before that
/// texture is presented again, while keeping the player session alive.
bool shouldSuspendWindowsPlaybackSurface(AppLifecycleState state) =>
    state == AppLifecycleState.hidden ||
    state == AppLifecycleState.paused ||
    state == AppLifecycleState.detached;

bool shouldResumeWindowsPlaybackSurface(AppLifecycleState state) =>
    state == AppLifecycleState.resumed;

/// Whether disposing the outer player route should leave desktop fullscreen.
///
/// Episode changes replace the route while continuing the same playback
/// session, so the outgoing route must not undo the window mode that the next
/// episode inherits.
bool shouldExitDesktopFullscreenOnDispose({
  required bool isDesktop,
  required bool isFullscreen,
  required bool isEpisodeReplacement,
}) => isDesktop && isFullscreen && !isEpisodeReplacement;

/// Whether media_kit should expose video through a GPU-backed Flutter texture.
///
/// Flutter's Windows embedder can lose its Skia graphics context while an
/// external texture is still being painted. media_kit's GPU output then calls
/// `GrDirectContext::flush` through a null context and terminates the process.
/// The pixel-buffer output avoids that engine path while leaving media decode
/// acceleration controlled independently by `hwdec`, so Windows uses it
/// unless the user opts into the GPU output ([windowsGpuOptIn]), which mpv's
/// GLSL shaders need: the pixel buffer is rendered in software.
bool shouldUseHardwareAcceleratedVideoOutput({
  required bool userEnabled,
  required bool isWindows,
  bool windowsGpuOptIn = false,
}) => userEnabled && (!isWindows || windowsGpuOptIn);

/// Whether mpv's GLSL shaders can change the picture: they run only when mpv
/// draws on the GPU, and only with the mpv configuration that holds them.
bool playerShadersAvailable({
  required bool useMpvConfig,
  required bool gpuVideoOutput,
}) => useMpvConfig && gpuVideoOutput;

/// Whether a shader preset of the bundled mpv scripts can run on the desktop
/// player, which draws through libmpv's render API with mpv's older `gpu`
/// renderer.
///
/// That renderer does not know `//!PARAM` (only `gpu-next` does), which the
/// Luma (CfL) and Snapdragon GSR presets use. Luma's ArtCNN and NVIDIA Image
/// Scaling are compute shaders, which the OpenGL ES output on Windows and
/// macOS' OpenGL 4.1 cannot compile. A preset that fails is dropped while the
/// video plays and draws a black frame while it is paused.
bool desktopShaderPresetSupported(String command, {required bool isLinux}) =>
    switch (command) {
      'set_luma' || 'set_snapdragon' => false,
      'set_nvidia' => isLinux,
      _ => true,
    };

/// The texture size for a GPU video output: the video's own shape, scaled to
/// the physical pixels the current fit shows it at.
///
/// media_kit otherwise renders at the source resolution and Flutter scales
/// the texture, so mpv never sees the screen's size and upscaling shaders
/// (Anime4K's x2 stages run only when the output is larger than the source)
/// are skipped. Keeping the video's aspect lets Flutter's fit modes crop and
/// stretch the texture as before. [cover] sizes for the fits that fill the
/// viewport (cover, fill, fit width or height) rather than fit inside it.
({int width, int height})? scaledVideoOutputSize({
  required int videoWidth,
  required int videoHeight,
  required double logicalWidth,
  required double logicalHeight,
  required double devicePixelRatio,
  required bool cover,
}) {
  if (videoWidth <= 0 ||
      videoHeight <= 0 ||
      !logicalWidth.isFinite ||
      !logicalHeight.isFinite ||
      !devicePixelRatio.isFinite ||
      logicalWidth <= 0 ||
      logicalHeight <= 0 ||
      devicePixelRatio <= 0) {
    return null;
  }
  final viewportWidth = logicalWidth * devicePixelRatio;
  final viewportHeight = logicalHeight * devicePixelRatio;
  final scaleX = viewportWidth / videoWidth;
  final scaleY = viewportHeight / videoHeight;
  final scale = cover
      ? (scaleX > scaleY ? scaleX : scaleY)
      : (scaleX < scaleY ? scaleX : scaleY);

  int even(double pixels) {
    final rounded = pixels.ceil();
    return rounded.isEven ? rounded : rounded + 1;
  }

  return (width: even(videoWidth * scale), height: even(videoHeight * scale));
}

/// Chooses the native video texture size for the visible Linux viewport.
///
/// media_kit otherwise renders at the source video's full resolution. That is
/// needlessly expensive when a 1080p/4K stream is shown in a smaller window,
/// especially on Linux where each frame crosses mpv's and Flutter's EGL
/// contexts. Even dimensions also avoid chroma-alignment work in common YUV
/// formats.
({int width, int height})? linuxVideoOutputSize({
  required double logicalWidth,
  required double logicalHeight,
  required double devicePixelRatio,
  int videoWidth = 0,
  int videoHeight = 0,
  bool cover = false,
  bool allowUpscale = false,
  bool software = false,
}) {
  if (!logicalWidth.isFinite ||
      !logicalHeight.isFinite ||
      !devicePixelRatio.isFinite ||
      logicalWidth <= 0 ||
      logicalHeight <= 0 ||
      devicePixelRatio <= 0) {
    return null;
  }

  final width = logicalWidth * devicePixelRatio;
  final height = logicalHeight * devicePixelRatio;
  if (!width.isFinite || !height.isFinite) return null;
  final known = videoWidth > 0 && videoHeight > 0;
  final sourceWidth = known ? videoWidth.toDouble() : width;
  final sourceHeight = known ? videoHeight.toDouble() : height;
  final x = width / sourceWidth;
  final y = height / sourceHeight;
  var scale = cover ? (x > y ? x : y) : (x < y ? x : y);
  // Let Flutter scale a smaller source unless the user runs mpv shaders.
  if (!allowUpscale && scale > 1) scale = 1;
  if (software) {
    // The plugin's fixed-size software buffer clamps each axis independently.
    // Scale both axes together so a tall stream keeps its aspect ratio.
    scale = scale.clamp(0, 1920 / sourceWidth).toDouble();
    scale = scale.clamp(0, 1080 / sourceHeight).toDouble();
  }
  int even(double pixels) {
    final rounded = pixels.ceil();
    return rounded.isEven ? rounded : rounded + 1;
  }

  return (width: even(sourceWidth * scale), height: even(sourceHeight * scale));
}
