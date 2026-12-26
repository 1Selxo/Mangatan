import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';
import 'package:code_assets/code_assets.dart';

// Linux tests load this hook's decoder directly. Packaged builds use the
// CMake decoder. Both load libpng dynamically when its headers are available.
Future<String?> _linuxPngInclude() async {
  try {
    final result = await Process.run('pkg-config', [
      '--variable=includedir',
      'libpng',
    ]);
    final path = (result.stdout as String).trim();
    if (result.exitCode == 0 &&
        path.isNotEmpty &&
        await File('$path/png.h').exists()) {
      return path;
    }
  } on ProcessException {
    // pkg-config is optional for the hook.
  }
  return null;
}

void main(List<String> args) async {
  await build(args, (input, output) async {
    // The hook is also invoked when code assets are not being built, and
    // reading input.config.code in that case throws, which fails the whole
    // build rather than skipping the native library.
    if (!input.config.buildCodeAssets) return;

    final code = input.config.code;
    final nativeLinux =
        Platform.isLinux &&
        code.targetOS == OS.linux &&
        code.targetArchitecture == Architecture.current;
    final pngInclude = nativeLinux ? await _linuxPngInclude() : null;
    if (pngInclude != null) {
      output.dependencies.add(File('$pngInclude/png.h').uri);
    }
    final builder = CBuilder.library(
      name: 'subsampling_scale_image_view',
      assetName: 'subsampling_scale_image_view.dart',
      sources: ['lib/ffi/image_decoder.cpp'],
      includes: ['lib/ffi/'],
      defines: {if (pngInclude != null) 'HAVE_LIBPNG': null},
      libraries: [if (pngInclude != null) 'dl'],
      flags: [
        if (pngInclude != null) '-I$pngInclude',
        if (input.config.code.targetOS == OS.iOS ||
            input.config.code.targetOS == OS.macOS) ...[
          '-framework',
          'CoreFoundation',
          '-framework',
          'CoreGraphics',
          '-framework',
          'ImageIO',
        ],
      ],
    );

    await builder.run(input: input, output: output);
  });
}
