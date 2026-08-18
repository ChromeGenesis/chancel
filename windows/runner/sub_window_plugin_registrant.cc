#include "sub_window_plugin_registrant.h"

#include <desktop_multi_window/desktop_multi_window_plugin.h>
#include <media_kit_libs_windows_video/media_kit_libs_windows_video_plugin_c_api.h>
#include <media_kit_video/media_kit_video_plugin_c_api.h>

void RegisterSubWindowPlugins(flutter::PluginRegistry* registry) {
  // Video playback in the projector window.
  MediaKitLibsWindowsVideoPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("MediaKitLibsWindowsVideoPluginCApi"));
  MediaKitVideoPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("MediaKitVideoPluginCApi"));
  // DesktopMultiWindowPlugin is NOT called here because MultiWindowManager::Create
  // registers InternalMultiWindowPluginRegisterWithRegistrar internally for subwindows.
  // window_manager is intentionally NOT registered here to protect the Win32 message chain.
}
