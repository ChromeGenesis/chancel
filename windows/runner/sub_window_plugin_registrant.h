#ifndef SUB_WINDOW_PLUGIN_REGISTRANT_H_
#define SUB_WINDOW_PLUGIN_REGISTRANT_H_

#include <flutter/plugin_registry.h>

// Registers only the plugins needed by sub-window (projector/TV) engines.
// window_manager is intentionally excluded: it installs a Win32 SetWindowSubclass
// hook on whatever HWND it is registered to. When the sub-window is later
// destroyed, that hook is uninstalled in a way that corrupts the main window's
// Win32 input-event chain, permanently blocking mouse/keyboard input until the
// whole process is restarted.
void RegisterSubWindowPlugins(flutter::PluginRegistry* registry);

#endif  // SUB_WINDOW_PLUGIN_REGISTRANT_H_
