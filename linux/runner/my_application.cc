#include "my_application.h"

#include <unistd.h>

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // Owned by the GTK window while it exists. Kept here so the Flutter theme
  // can restyle the native Linux titlebar when light/dark mode changes.
  GtkWidget* header_bar;
  GtkCssProvider* header_css;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// The native header bar is GTK chrome, not Flutter pixels: it follows the
// desktop's GTK theme, while the rest of the app follows the in-app theme. On
// a light desktop a dark app keeps a pale grey titlebar (and vice versa), and
// the window handle reads as a foreign, disabled strip. Style it from the
// same palette as the app's top bar, and restyle it when the Flutter theme
// flips gtk-application-prefer-dark-theme via window_manager.setBrightness().
static void apply_header_bar_theme(MyApplication* self) {
  if (self->header_bar == nullptr || self->header_css == nullptr) return;

  GtkSettings* settings = gtk_settings_get_default();
  gboolean dark = FALSE;
  g_object_get(settings, "gtk-application-prefer-dark-theme", &dark, nullptr);

  const char* background = dark ? "#0A0A0A" : "#FFFFFF";
  const char* border =
      dark ? "rgba(255,255,255,0.08)" : "rgba(15,23,42,0.08)";
  const char* foreground = dark ? "#F8FAFC" : "#0F172A";
  const char* hover =
      dark ? "rgba(255,255,255,0.10)" : "rgba(15,23,42,0.06)";

  g_autofree gchar* css = g_strdup_printf(
      "headerbar {"
      "  background-image: none;"
      "  background-color: %s;"
      "  border-bottom: 1px solid %s;"
      "  box-shadow: none;"
      "  color: %s;"
      "}"
      "headerbar:backdrop {"
      "  background-color: %s;"
      "  color: %s;"
      "}"
      "headerbar .title {"
      "  color: %s;"
      "  font-weight: 600;"
      "}"
      "headerbar button {"
      "  color: %s;"
      "  background-image: none;"
      "  box-shadow: none;"
      "}"
      "headerbar button:hover {"
      "  background-color: %s;"
      "}",
      background, border, foreground, background, foreground, foreground,
      foreground, hover);

  gtk_css_provider_load_from_data(self->header_css, css, -1, nullptr);
}

static void header_theme_changed(GtkSettings* settings, GParamSpec* pspec,
                                 MyApplication* self) {
  apply_header_bar_theme(self);
}

// Tries, in order: the bundled flutter asset (works from the build bundle
// and from an installed copy), then the installed hicolor theme icons.
// Keeps the titlebar, Alt-Tab and dock from falling back to a generic icon.
static void my_application_set_window_icon(GtkWindow* window) {
  g_autoptr(GError) error = nullptr;

  // 1. <exe_dir>/data/flutter_assets/assets/app_icon.png
  {
    char exe_path[4096] = {0};
    ssize_t len = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
    if (len > 0) {
      exe_path[len] = '\0';
      g_autoptr(GFile) exe_file = g_file_new_for_path(exe_path);
      g_autoptr(GFile) exe_dir = g_file_get_parent(exe_file);
      g_autoptr(GFile) icon_file = g_file_resolve_relative_path(
          exe_dir, "data/flutter_assets/assets/app_icon.png");
      g_autoptr(GFileInputStream) stream =
          g_file_read(icon_file, nullptr, nullptr);
      if (stream != nullptr) {
        g_autoptr(GdkPixbuf) pixbuf =
            gdk_pixbuf_new_from_stream(G_INPUT_STREAM(stream), nullptr, &error);
        if (pixbuf != nullptr) {
          gtk_window_set_icon(window, pixbuf);
          return;
        }
        g_clear_error(&error);
      }
    }
  }

  // 2. Installed hicolor theme (see scripts/install_linux.sh).
  const char* home = g_get_home_dir();
  g_autofree char* user_icon = g_build_filename(
      home, ".local/share/icons/hicolor/256x256/apps",
      "com.genesis.chancel.png", nullptr);
  const char* candidates[] = {
      user_icon,
      "/usr/local/share/icons/hicolor/256x256/apps/com.genesis.chancel.png",
      "/usr/share/icons/hicolor/256x256/apps/com.genesis.chancel.png",
      nullptr,
  };
  for (int i = 0; candidates[i] != nullptr; i++) {
    g_autoptr(GdkPixbuf) pixbuf =
        gdk_pixbuf_new_from_file(candidates[i], &error);
    if (pixbuf != nullptr) {
      gtk_window_set_icon(window, pixbuf);
      return;
    }
    g_clear_error(&error);
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  my_application_set_window_icon(window);

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "chancel");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
    self->header_bar = GTK_WIDGET(header_bar);

    self->header_css = gtk_css_provider_new();
    gtk_style_context_add_provider_for_screen(
        gtk_widget_get_screen(GTK_WIDGET(header_bar)),
        GTK_STYLE_PROVIDER(self->header_css),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    apply_header_bar_theme(self);
    g_signal_connect(gtk_settings_get_default(),
                     "notify::gtk-application-prefer-dark-theme",
                     G_CALLBACK(header_theme_changed), self);
  } else {
    gtk_window_set_title(window, "chancel");
  }

  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->header_css);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
