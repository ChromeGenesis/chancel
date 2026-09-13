#include "flutter_window.h"

#include <iostream>

FlutterWindow::FlutterWindow(const std::string& id,
                             const std::string& argument,
                             GtkWidget* window)
    : id_(id), window_argument_(argument), window_(window) {}

FlutterWindow::~FlutterWindow() = default;

void FlutterWindow::SetChannel(FlMethodChannel* channel) {
  channel_ = channel;
}

void FlutterWindow::NotifyWindowEvent(const gchar* event, FlValue* data) {
  if (channel_) {
    fl_method_channel_invoke_method(channel_, event, data, nullptr, nullptr, nullptr);
  }
}

void FlutterWindow::Show() {
  if (window_) {
    gtk_widget_show(GTK_WIDGET(window_));
  }
}

void FlutterWindow::Hide() {
  if (window_) {
    gtk_widget_hide(GTK_WIDGET(window_));
  }
}

void FlutterWindow::HandleWindowMethod(const gchar* method,
                                       FlValue* arguments,
                                       FlMethodCall* method_call) {
  g_autoptr(FlMethodResponse) response = nullptr;

  if (strcmp(method, "window_show") == 0) {
    Show();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "window_hide") == 0) {
    Hide();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "window_set_bounds") == 0) {
    // Position/resize projector windows (e.g. move to HDMI at x=1366).
    // Previously unimplemented on Linux, so projection silently stayed
    // 1280x720 on the primary monitor (Windows-only in upstream).
    auto x_value = fl_value_lookup_string(arguments, "x");
    auto y_value = fl_value_lookup_string(arguments, "y");
    auto w_value = fl_value_lookup_string(arguments, "width");
    auto h_value = fl_value_lookup_string(arguments, "height");
    // Dart sends ints; accept int or double.
    auto to_int = [](FlValue* v, int fallback) -> int {
      if (v == nullptr) return fallback;
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT)
        return static_cast<int>(fl_value_get_int(v));
      if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT)
        return static_cast<int>(fl_value_get_float(v));
      return fallback;
    };
    int x = to_int(x_value, 0);
    int y = to_int(y_value, 0);
    int w = to_int(w_value, 1280);
    int h = to_int(h_value, 720);
    if (window_ && GTK_IS_WINDOW(window_)) {
      GtkWindow* win = GTK_WINDOW(window_);
      // Realize first so a just-created window accepts move/resize.
      if (!gtk_widget_get_realized(window_)) {
        gtk_widget_realize(window_);
      }
      gtk_window_move(win, x, y);
      gtk_window_resize(win, w, h);
      // Flush pending GTK/GDK requests so Mutter processes the move
      // before a subsequent fullscreen call lands it on that monitor.
      while (gtk_events_pending()) {
        gtk_main_iteration();
      }
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "window_set_fullscreen") == 0) {
    auto fs_value = fl_value_lookup_string(arguments, "fullscreen");
    bool fs = fs_value != nullptr && fl_value_get_type(fs_value) == FL_VALUE_TYPE_BOOL
                  ? fl_value_get_bool(fs_value)
                  : false;
    if (window_ && GTK_IS_WINDOW(window_)) {
      if (fs) {
        gtk_window_fullscreen(GTK_WINDOW(window_));
      } else {
        gtk_window_unfullscreen(GTK_WINDOW(window_));
      }
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "window_is_fullscreen") == 0) {
    bool fs = false;
    if (window_ && gtk_widget_get_realized(window_)) {
      GdkWindow* gdk_win = gtk_widget_get_window(window_);
      if (gdk_win) {
        GdkWindowState state = gdk_window_get_state(gdk_win);
        fs = (state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
      }
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(
        fl_value_new_bool(fs ? TRUE : FALSE)));
  } else if (strcmp(method, "window_is_visible") == 0) {
    bool visible = window_ != nullptr &&
                   gtk_widget_get_visible(window_) != FALSE &&
                   gtk_widget_get_mapped(window_) != FALSE;
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(
        fl_value_new_bool(visible ? TRUE : FALSE)));
  } else {
    g_autofree gchar* error_msg = g_strdup_printf("unknown method: %s", method);
    response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("-1", error_msg, nullptr));
  }

  fl_method_call_respond(method_call, response, nullptr);
}
