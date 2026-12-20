#!/usr/bin/env bash
# Run after a Linux Flutter build, with the GTK, epoxy and mpv headers installed.
set -euo pipefail
linux_dir=$(cd "$(dirname "$0")/.." && pwd)
flutter="$linux_dir/flutter/ephemeral"
plugin="$flutter/.plugin_symlinks/media_kit_video/linux"
temporary=$(mktemp -d)
cleanup_video_test() {
  for file in "$temporary"/*; do
    if [[ -f "$file" ]]; then unlink "$file"; fi
  done
  rmdir "$temporary"
}
trap cleanup_video_test EXIT

patch --batch --forward --fuzz=0 -o "$temporary/video_output.cc" \
  "$plugin/video_output.cc" "$linux_dir/media-kit-linux-video.patch"
# Unused entry points reference the rest of the Linux plugin. Drop those
# sections so this test can run without a display or a Flutter application.
"${CXX:-c++}" -std=c++17 -O2 -Wall -Werror -ffunction-sections -fdata-sections \
  -Wl,--gc-sections -I"$temporary" -I"$flutter" -I"$plugin" \
  "$linux_dir/test/video_output_queue_test.cc" "$plugin/gl_render_thread.cc" \
  -L"$flutter" -Wl,-rpath,"$flutter" -lflutter_linux_gtk -lmpv \
  $(pkg-config --cflags --libs gtk+-3.0 epoxy) -o "$temporary/test"
"$temporary/test"
