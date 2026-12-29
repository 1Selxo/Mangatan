import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'generated_bindings.dart';

Future<int> start(String mcfg) async {
  final config = mcfg.toNativeUtf8();
  try {
    final result = _bindings.Start(config.cast());
    if (result.r1 != nullptr) {
      try {
        throw Exception(result.r1.cast<Utf8>().toDartString());
      } finally {
        // Older desktop bundles only export Start. Windows may use a
        // different C allocator, so let the library free its own string.
        _freeStartError?.call(result.r1);
      }
    }
    return result.r0;
  } finally {
    // The native bridge copies the config with C.GoString during Start.
    malloc.free(config);
  }
}

const String _libName = 'libmtorrentserver';

final DynamicLibrary _dylib = () {
  if (Platform.isMacOS) {
    return DynamicLibrary.open('$_libName.dylib');
  }
  if (Platform.isLinux) {
    return DynamicLibrary.open('$_libName.so');
  }
  if (Platform.isWindows) {
    return DynamicLibrary.open('$_libName.dll');
  }
  throw UnsupportedError('Unknown platform: ${Platform.operatingSystem}');
}();

final TorrentLibrary _bindings = TorrentLibrary(_dylib);

final void Function(Pointer<Char>)? _freeStartError =
    _dylib.providesSymbol('FreeStartError')
    ? _dylib.lookupFunction<
        Void Function(Pointer<Char>),
        void Function(Pointer<Char>)
      >('FreeStartError')
    : null;
