// Compile against the configured, patched video_output.cc with the real GL
// queue. The fake renderer deliberately leaves the display thread stalled.
#include "video_output.cc"

#include <cassert>
#include <cstdio>
#include <future>

static int queries, frames, frees;
static bool unavailable;
static bool request_during_draw;
static VideoOutput output{};
static gint64 last_width, last_height;

extern "C" int mpv_get_property(mpv_handle*, const char*, mpv_format format,
                                void* value) {
  assert(format == MPV_FORMAT_NODE);
  ++queries;
  if (unavailable) {
    auto* result = static_cast<mpv_node*>(value);
    assert(result->format == MPV_FORMAT_NONE);
    // Even a plausible-looking map must be ignored when the query failed.
    result->format = MPV_FORMAT_NODE_MAP;
    result->u.list = nullptr;
    return MPV_ERROR_PROPERTY_UNAVAILABLE;
  }
  static char dw[] = "dw", dh[] = "dh";
  static char* keys[] = {dw, dh};
  static mpv_node values[2]{};
  static mpv_node_list list{2, values, keys};
  values[0].format = values[1].format = MPV_FORMAT_INT64;
  values[0].u.int64 = 1920;
  values[1].u.int64 = 1080;
  auto* result = static_cast<mpv_node*>(value);
  result->format = MPV_FORMAT_NODE_MAP;
  result->u.list = &list;
  return 0;
}
extern "C" void mpv_free_node_contents(mpv_node*) { ++frees; }
void texture_gl_check_and_resize(TextureGL*, gint64 w, gint64 h) {
  last_width = w;
  last_height = h;
}
gboolean texture_gl_render(TextureGL*) {
  ++frames;
  if (request_during_draw) {
    request_during_draw = false;
    video_output_notify_render(&output);
  }
  return FALSE;
}
void texture_gl_swap_buffers(TextureGL*) {}

int main() {
  GLRenderThread queue;
  output.gl_render_thread = &queue;
  output.texture_gl = reinterpret_cast<TextureGL*>(&output);
  output.render_context = reinterpret_cast<mpv_render_context*>(&output);
  std::promise<void> resume;
  queue.Post([&] { resume.get_future().wait(); });
  for (int i = 0; i < 120; ++i) video_output_notify_render(&output);
  resume.set_value();
  queue.PostAndWait([] {});
  printf("120 pending updates: %d draws, %d dimension queries\n", frames, queries);
  assert(last_width == 1920 && last_height == 1080);
  assert(frames == 1 && queries == 1);

  // An update received during rendering must still deliver the next frame.
  request_during_draw = true;
  video_output_notify_render(&output);
  queue.PostAndWait([] {});
  queue.PostAndWait([] {});
  assert(frames == 3 && queries == 3);
  video_output_set_size(&output, 960, 540);
  video_output_notify_render(&output);
  queue.PostAndWait([] {});
  assert(last_width == 960 && last_height == 540);
  assert(frames == 4 && queries == 3);
  assert(frees == queries);
  puts("PASS updates during draw and fixed viewport");
  unavailable = true;
  gint64 w = -1, h = -1;
  video_output_get_video_dimensions(&output, &w, &h);
  assert(w == 0 && h == 0 && frees == 3 && queries == 4);
  puts("PASS unavailable mpv output");
#ifdef MPV_RENDER_API_TYPE_SW
  auto* sw = VIDEO_OUTPUT(g_object_new(video_output_get_type(), nullptr));
  for (int i = 0; i < 120; ++i) video_output_notify_software(sw);
  assert(g_atomic_int_get(&sw->render_queued));
  // No frames should be rendered after the last owner releases the player.
  gpointer alive = sw;
  g_object_add_weak_pointer(G_OBJECT(sw), &alive);
  g_object_unref(sw);
  assert(!alive);
  assert(g_main_context_iteration(nullptr, FALSE));
  assert(queries == 4);
  puts("PASS close with pending software frame");
#endif
}
