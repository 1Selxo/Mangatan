#include "novel_reader.h"
// WebKitGTK draws the generated novel or Hoshi popup offscreen. A Flutter texture
// keeps the dictionary, toolbar and selection overlays above the page on X11
// and Wayland. Only damaged frames are copied, with no idle refresh timer.
#include <cstring>
#include <flutter_linux/flutter_linux.h>
#include <string>
#include <webkit2/webkit2.h>

namespace {
struct ReaderTexture {
  FlPixelBufferTexture parent;
  GMutex lock;
  GdkPixbuf *frame;
  GdkPixbuf *displayed;
};
struct ReaderTextureClass {
  FlPixelBufferTextureClass parent;
};
G_DEFINE_TYPE(ReaderTexture, reader_texture, fl_pixel_buffer_texture_get_type())

static void reader_texture_init(ReaderTexture *self) {
  g_mutex_init(&self->lock);
  // Impeller can request pixels before the first GTK paint.
  self->frame = gdk_pixbuf_new(GDK_COLORSPACE_RGB, TRUE, 8, 1, 1);
  gdk_pixbuf_fill(self->frame, 0);
}

static void reader_texture_class_init(ReaderTextureClass *klass) {
  G_OBJECT_CLASS(klass)->finalize = [](GObject *obj) {
    auto *self = reinterpret_cast<ReaderTexture *>(obj);
    g_clear_object(&self->displayed);
    g_clear_object(&self->frame);
    g_mutex_clear(&self->lock);
    G_OBJECT_CLASS(reader_texture_parent_class)->finalize(obj);
  };
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels =
      [](FlPixelBufferTexture *texture, const uint8_t **pixels, uint32_t *width,
         uint32_t *height, GError **) -> gboolean {
    auto *self = reinterpret_cast<ReaderTexture *>(texture);
    g_mutex_lock(&self->lock);
    // The raster thread must retain these bytes until its next callback.
    g_set_object(&self->displayed, self->frame);
    g_mutex_unlock(&self->lock);
    if (!self->displayed)
      return FALSE;
    *width = gdk_pixbuf_get_width(self->displayed);
    *height = gdk_pixbuf_get_height(self->displayed);
    *pixels = gdk_pixbuf_read_pixels(self->displayed);
    return TRUE;
  };
}

class Reader {
public:
  Reader(FlEngine *engine, const char *url, int width, int height)
      : registrar_(fl_engine_get_texture_registrar(engine)), url_(url) {
    texture_ = static_cast<ReaderTexture *>(
        g_object_new(reader_texture_get_type(), nullptr));
    fl_texture_registrar_register_texture(registrar_, FL_TEXTURE(texture_));
    const auto name = "mangatan/novel/" + std::to_string(id());
    g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
    channel_ = fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                                     name.c_str(), FL_METHOD_CODEC(codec));
    window_ = gtk_offscreen_window_new();
    gtk_widget_set_size_request(window_, width, height);
    view_ = WEBKIT_WEB_VIEW(webkit_web_view_new());
    auto *settings = webkit_web_view_get_settings(view_);
    // A hardware-accelerated WebKit layer bypasses GtkOffscreenWindow.
    webkit_settings_set_hardware_acceleration_policy(
        settings, WEBKIT_HARDWARE_ACCELERATION_POLICY_NEVER);
    webkit_settings_set_javascript_can_open_windows_automatically(settings,
                                                                  FALSE);
    auto *content = webkit_web_view_get_user_content_manager(view_);
    if (url_ == "about:blank") {
      // Only the app-generated popup needs results from the Dart host.
      g_signal_connect(content,
                       "script-message-with-reply-received::mangatanPopup",
                       G_CALLBACK(PopupMessage), this);
      webkit_user_content_manager_register_script_message_handler_with_reply(
          content, "mangatanPopup", nullptr);
    } else {
      g_signal_connect(content, "script-message-received::mangatanReader",
                       G_CALLBACK(Message), this);
      webkit_user_content_manager_register_script_message_handler(
          content, "mangatanReader");
    }
    g_signal_connect(view_, "decide-policy", G_CALLBACK(Policy), this);
    g_signal_connect(view_, "web-process-terminated", G_CALLBACK(Terminated),
                     this);
    g_signal_connect(window_, "damage-event", G_CALLBACK(Damage), this);
    gtk_container_add(GTK_CONTAINER(window_), GTK_WIDGET(view_));
    gtk_widget_show_all(window_);
    fl_method_channel_set_method_call_handler(channel_, Handle, this, nullptr);
  }

  int64_t id() const { return fl_texture_get_id(FL_TEXTURE(texture_)); }

private:
  ~Reader() {
    fl_method_channel_set_method_call_handler(channel_, nullptr, nullptr,
                                              nullptr);
    auto *content = webkit_web_view_get_user_content_manager(view_);
    g_signal_handlers_disconnect_by_data(content, this);
    g_signal_handlers_disconnect_by_data(view_, this);
    g_signal_handlers_disconnect_by_data(window_, this);
    gtk_widget_destroy(window_);
    fl_texture_registrar_unregister_texture(registrar_, FL_TEXTURE(texture_));
    g_object_unref(texture_);
    g_object_unref(channel_);
  }

  static gboolean Damage(GtkWidget *window, GdkEvent *, Reader *self) {
    auto *frame = gtk_offscreen_window_get_pixbuf(GTK_OFFSCREEN_WINDOW(window));
    if (!frame)
      return FALSE;
    if (!gdk_pixbuf_get_has_alpha(frame)) {
      auto *converted = gdk_pixbuf_add_alpha(frame, FALSE, 0, 0, 0);
      g_object_unref(frame);
      frame = converted;
    }
    auto *texture = self->texture_;
    g_mutex_lock(&texture->lock);
    g_clear_object(&texture->frame);
    texture->frame = frame;
    g_mutex_unlock(&texture->lock);
    fl_texture_registrar_mark_texture_frame_available(self->registrar_,
                                                      FL_TEXTURE(texture));
    return FALSE;
  }

  static gboolean Policy(WebKitWebView *, WebKitPolicyDecision *decision,
                         WebKitPolicyDecisionType type, Reader *self) {
    if (type == WEBKIT_POLICY_DECISION_TYPE_RESPONSE)
      return FALSE;
    if (type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION) {
      auto *action = webkit_navigation_policy_decision_get_navigation_action(
          WEBKIT_NAVIGATION_POLICY_DECISION(decision));
      auto *request = webkit_navigation_action_get_request(action);
      if (self->url_ == webkit_uri_request_get_uri(request)) {
        return FALSE;
      }
    }
    webkit_policy_decision_ignore(decision);
    return TRUE;
  }

  static void Terminated(WebKitWebView *, WebKitWebProcessTerminationReason,
                         Reader *self) {
    fl_method_channel_invoke_method(self->channel_, "failed", nullptr, nullptr,
                                    nullptr, nullptr);
  }

  static void Message(WebKitUserContentManager *,
                      WebKitJavascriptResult *result, Reader *self) {
    auto *value = webkit_javascript_result_get_js_value(result);
    if (!jsc_value_is_string(value))
      return;
    g_autofree char *json = jsc_value_to_string(value);
    g_autoptr(FlValue) message = fl_value_new_string(json);
    fl_method_channel_invoke_method(self->channel_, "message", message, nullptr,
                                    nullptr, nullptr);
  }

  // A lookup can outlive the popup. Hold only the WebKit reply and its JS
  // context until Dart answers, without retaining a pointer to the Reader.
  struct PendingReply {
    WebKitScriptMessageReply *reply;
    JSCContext *context;
  };

  static gboolean PopupMessage(WebKitUserContentManager *, JSCValue *value,
                               WebKitScriptMessageReply *reply, Reader *self) {
    if (!jsc_value_is_array(value))
      return FALSE;
    g_autofree char *json = jsc_value_to_json(value, 0);
    if (!json)
      return FALSE;
    g_autoptr(FlValue) message = fl_value_new_string(json);
    auto *pending = new PendingReply{
        webkit_script_message_reply_ref(reply),
        JSC_CONTEXT(g_object_ref(jsc_value_get_context(value)))};
    fl_method_channel_invoke_method(self->channel_, "message", message, nullptr,
                                    PopupResponse, pending);
    return TRUE;
  }

  static void PopupResponse(GObject *channel, GAsyncResult *result,
                            gpointer data) {
    auto *pending = static_cast<PendingReply *>(data);
    g_autoptr(FlMethodResponse) response =
        fl_method_channel_invoke_method_finish(FL_METHOD_CHANNEL(channel),
                                               result, nullptr);
    FlValue *value =
        response ? fl_method_response_get_result(response, nullptr) : nullptr;
    const auto *json = value && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
                           ? fl_value_get_string(value)
                           : "null";
    g_autoptr(JSCValue) answer = jsc_value_new_from_json(pending->context, json);
    if (answer)
      webkit_script_message_reply_return_value(pending->reply, answer);
    webkit_script_message_reply_unref(pending->reply);
    g_object_unref(pending->context);
    delete pending;
  }

  static void Evaluated(GObject *view, GAsyncResult *result, gpointer data) {
    g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
    g_autoptr(JSCValue) value = webkit_web_view_evaluate_javascript_finish(
        WEBKIT_WEB_VIEW(view), result, nullptr);
    g_autofree char *json = value ? jsc_value_to_json(value, 0) : nullptr;
    g_autoptr(FlValue) response = fl_value_new_string(json ? json : "null");
    fl_method_call_respond_success(call, response, nullptr);
  }

  void Pointer(FlValue *args) {
    const auto kind = fl_value_get_int(fl_value_get_list_value(args, 0));
    const auto x = fl_value_get_float(fl_value_get_list_value(args, 1));
    const auto y = fl_value_get_float(fl_value_get_list_value(args, 2));
    const auto button = fl_value_get_int(fl_value_get_list_value(args, 3));
    auto *widget = GTK_WIDGET(view_);
    auto *window = gtk_widget_get_window(widget);
    if (!window)
      return;
    auto *event = gdk_event_new(kind == 0   ? GDK_MOTION_NOTIFY
                                : kind == 1 ? GDK_BUTTON_PRESS
                                            : GDK_BUTTON_RELEASE);
    event->any.window = GDK_WINDOW(g_object_ref(window));
    event->any.send_event = TRUE;
    auto *seat = gdk_display_get_default_seat(gtk_widget_get_display(widget));
    gdk_event_set_device(event, gdk_seat_get_pointer(seat));
    const guint32 time = g_get_monotonic_time() / 1000;
    const auto mask = button == 1   ? GDK_BUTTON1_MASK
                      : button == 2 ? GDK_BUTTON2_MASK
                                    : 0;
    if (kind == 0) {
      event->motion.time = time;
      event->motion.x = event->motion.x_root = x;
      event->motion.y = event->motion.y_root = y;
      event->motion.state = mask;
    } else {
      event->button.time = time;
      event->button.x = event->button.x_root = x;
      event->button.y = event->button.y_root = y;
      event->button.button = button;
      event->button.state = kind == 1 ? 0 : mask;
    }
    gtk_widget_event(widget, event);
    gdk_event_free(event);
  }

  static void Handle(FlMethodChannel *, FlMethodCall *call, gpointer data) {
    auto *self = static_cast<Reader *>(data);
    const auto *method = fl_method_call_get_name(call);
    auto *args = fl_method_call_get_args(call);
    if (!strcmp(method, "load")) {
      if (self->url_ == "about:blank" &&
          fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
        webkit_web_view_load_html(self->view_, fl_value_get_string(args),
                                  nullptr);
      } else {
        webkit_web_view_load_uri(self->view_, self->url_.c_str());
      }
    } else if (!strcmp(method, "eval")) {
      webkit_web_view_evaluate_javascript(
          self->view_, fl_value_get_string(args), -1, nullptr, nullptr, nullptr,
          Evaluated, g_object_ref(call));
      return;
    } else if (!strcmp(method, "resize")) {
      const auto width = fl_value_get_int(fl_value_get_list_value(args, 0));
      const auto height = fl_value_get_int(fl_value_get_list_value(args, 1));
      gtk_widget_set_size_request(self->window_, width, height);
      gtk_window_resize(GTK_WINDOW(self->window_), width, height);
    } else if (!strcmp(method, "pointer")) {
      self->Pointer(args);
    } else if (!strcmp(method, "dispose")) {
      delete self;
    } else {
      fl_method_call_respond_not_implemented(call, nullptr);
      return;
    }
    fl_method_call_respond_success(call, nullptr, nullptr);
  }

  FlTextureRegistrar *registrar_;
  std::string url_;
  FlMethodChannel *channel_;
  ReaderTexture *texture_;
  GtkWidget *window_;
  WebKitWebView *view_;
};
} // namespace

void register_novel_reader(FlView *view) {
  auto *engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel =
      fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                            "mangatan/novel", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel,
      [](FlMethodChannel *, FlMethodCall *call, gpointer data) {
        auto *args = fl_method_call_get_args(call);
        const auto *url = fl_value_get_string(fl_value_get_list_value(args, 0));
        if (strcmp(url, "about:blank") &&
            !g_str_has_prefix(url, "http://127.0.0.1:")) {
          fl_method_call_respond_error(call, "origin",
                                       "Expected the local book server",
                                       nullptr, nullptr);
          return;
        }
        auto *reader =
            new Reader(FL_ENGINE(data), url,
                       fl_value_get_int(fl_value_get_list_value(args, 1)),
                       fl_value_get_int(fl_value_get_list_value(args, 2)));
        g_autoptr(FlValue) id = fl_value_new_int(reader->id());
        fl_method_call_respond_success(call, id, nullptr);
      },
      engine, nullptr);
}
