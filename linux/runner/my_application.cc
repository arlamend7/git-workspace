#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* desktop;
  GtkStatusIcon* tray;
  GtkWidget* menu;
  gboolean hidden_in_tray;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void notification_call(FlMethodChannel*, FlMethodCall* call,
                              gpointer user_data) {
  auto* app = G_APPLICATION(user_data);
  const gchar* name = fl_method_call_get_name(call);
  if (g_str_equal(name, "requestPermission")) {
    g_autoptr(FlValue) available =
        fl_value_new_bool(g_application_get_dbus_connection(app) != nullptr);
    fl_method_call_respond_success(call, available, nullptr);
  } else if (g_str_equal(name, "fetchFailed")) {
    g_autoptr(GNotification) notification = g_notification_new("Git Workspace");
    g_notification_set_body(notification,
                            "Background Git fetch could not complete. "
                            "Check your repositories.");
    g_application_send_notification(app, "fetch-failed", notification);
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// GTK 3 supplies a legacy tray on desktops that host one. Keep ordinary
// window close behavior whenever the icon isn't actually embedded.
G_GNUC_BEGIN_IGNORE_DEPRECATIONS
static void present_workspace(MyApplication* self) {
  GList* windows = gtk_application_get_windows(GTK_APPLICATION(self));
  if (!windows) return;
  GtkWindow* window = GTK_WINDOW(windows->data);
  self->hidden_in_tray = FALSE;
  gtk_widget_show(GTK_WIDGET(window));
  gtk_window_present(window);
}

static gboolean close_workspace(GtkWidget* window, GdkEvent*, gpointer data) {
  auto* self = MY_APPLICATION(data);
  if (!self->tray || !gtk_status_icon_is_embedded(self->tray)) return FALSE;
  self->hidden_in_tray = TRUE;
  gtk_widget_hide(window);
  return TRUE;
}

static void tray_changed(GtkStatusIcon* tray, GParamSpec*, gpointer data) {
  auto* self = MY_APPLICATION(data);
  if (self->hidden_in_tray && !gtk_status_icon_is_embedded(tray))
    present_workspace(self);
}

static void tray_command(GtkMenuItem* item, gpointer data) {
  auto* self = MY_APPLICATION(data);
  auto* command = static_cast<const char*>(
      g_object_get_data(G_OBJECT(item), "command"));
  if (g_str_equal(command, "quit")) {
    g_application_quit(G_APPLICATION(self));
    return;
  }
  if (!g_str_equal(command, "refresh")) present_workspace(self);
  if (!g_str_equal(command, "open"))
    fl_method_channel_invoke_method(self->desktop, command, nullptr, nullptr,
                                    nullptr, nullptr);
}

static void popup_tray(GtkStatusIcon* tray, guint button, guint time,
                       gpointer data) {
  gtk_menu_popup(GTK_MENU(MY_APPLICATION(data)->menu), nullptr, nullptr,
                 gtk_status_icon_position_menu, tray, button, time);
}

static void setup_tray(MyApplication* self, GtkWindow* window) {
  GdkPixbuf* icon = gtk_window_get_icon(window);
  if (!icon) return;
  self->tray = gtk_status_icon_new_from_pixbuf(icon);
  gtk_status_icon_set_tooltip_text(self->tray, "Git Workspace");
  self->menu = gtk_menu_new();
  g_object_ref_sink(self->menu);
  const char* actions[][2] = {{"Open Git Workspace", "open"},
                              {"Refresh repositories", "refresh"},
                              {"Settings", "settings"},
                              {"Advanced settings", "advancedSettings"},
                              {"Quit Git Workspace", "quit"}};
  for (const auto& action : actions) {
    GtkWidget* item = gtk_menu_item_new_with_label(action[0]);
    g_object_set_data_full(G_OBJECT(item), "command", g_strdup(action[1]), g_free);
    g_signal_connect(item, "activate", G_CALLBACK(tray_command), self);
    gtk_menu_shell_append(GTK_MENU_SHELL(self->menu), item);
  }
  gtk_widget_show_all(self->menu);
  g_signal_connect_swapped(self->tray, "activate", G_CALLBACK(present_workspace), self);
  g_signal_connect(self->tray, "popup-menu", G_CALLBACK(popup_tray), self);
  g_signal_connect(self->tray, "notify::embedded", G_CALLBACK(tray_changed), self);
  g_signal_connect(window, "delete-event", G_CALLBACK(close_workspace), self);
}
G_GNUC_END_IGNORE_DEPRECATIONS

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkApplication* gtk_application = GTK_APPLICATION(application);
  GList* windows = gtk_application_get_windows(gtk_application);
  if (windows != nullptr) {
    GtkWindow* existing = GTK_WINDOW(windows->data);
    // The first-frame callback will show a window that is still starting.
    if (self->hidden_in_tray) {
      present_workspace(self);
    } else if (gtk_widget_get_visible(GTK_WIDGET(existing))) {
      gtk_window_present(existing);
    }
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(gtk_application));
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, g_get_application_name());

  // Locate the icon next to the bundled Flutter data even when launched from
  // a different working directory.
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable != nullptr) {
    g_autofree gchar* bundle = g_path_get_dirname(executable);
    g_autofree gchar* icon =
        g_build_filename(bundle, "data", "git-workspace.png", nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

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

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) notifications = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "net.devcom.gitWorkspace/notifications", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(notifications, notification_call,
                                            application, nullptr);

  self->desktop = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "net.devcom.gitWorkspace/desktop", FL_METHOD_CODEC(codec));
  setup_tray(self, window);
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
  if (self->tray) g_signal_handlers_disconnect_by_data(self->tray, self);
  g_clear_object(&self->tray);
  g_clear_object(&self->menu);
  g_clear_object(&self->desktop);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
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
  g_set_application_name("Git Workspace");

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     nullptr));
}
