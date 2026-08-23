#ifndef DESKTOP_MULTI_WINDOW_WINDOWS_FLUTTER_WINDOW_WRAPPER_H_
#define DESKTOP_MULTI_WINDOW_WINDOWS_FLUTTER_WINDOW_WRAPPER_H_

#include <Windows.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <memory>
#include <string>

class FlutterWindowWrapper {
 public:
  FlutterWindowWrapper(const std::string& window_id,
                       HWND hwnd,
                       const std::string& window_argument = "")
      : window_id_(window_id), hwnd_(hwnd), window_argument_(window_argument) {}

  ~FlutterWindowWrapper() = default;

  std::string GetWindowId() const { return window_id_; }

  std::string GetWindowArgument() const { return window_argument_; }

  HWND GetWindowHandle() { return hwnd_; }

  void SetChannel(
      std::shared_ptr<flutter::MethodChannel<flutter::EncodableValue>>
          channel) {
    channel_ = channel;
  }

  void NotifyWindowEvent(const std::string& event,
                         const flutter::EncodableMap& data) {
    if (channel_) {
      channel_->InvokeMethod(event,
                             std::make_unique<flutter::EncodableValue>(data));
    }
  }

  void HandleWindowMethod(
      const std::string& method,
      const flutter::EncodableMap* arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    if (method == "window_show") {
      if (hwnd_) {
        ::ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
      }
      result->Success();
    } else if (method == "window_hide") {
      if (hwnd_) {
        ::ShowWindow(hwnd_, SW_HIDE);
      }
      result->Success();
    } else if (method == "window_set_bounds") {
      if (hwnd_ && arguments) {
        int x = 0, y = 0, width = 800, height = 600;
        auto it = arguments->find(flutter::EncodableValue("x"));
        if (it != arguments->end() && std::holds_alternative<int>(it->second)) {
          x = std::get<int>(it->second);
        }
        it = arguments->find(flutter::EncodableValue("y"));
        if (it != arguments->end() && std::holds_alternative<int>(it->second)) {
          y = std::get<int>(it->second);
        }
        it = arguments->find(flutter::EncodableValue("width"));
        if (it != arguments->end() && std::holds_alternative<int>(it->second)) {
          width = std::get<int>(it->second);
        }
        it = arguments->find(flutter::EncodableValue("height"));
        if (it != arguments->end() && std::holds_alternative<int>(it->second)) {
          height = std::get<int>(it->second);
        }
        ::SetWindowPos(hwnd_, nullptr, x, y, width, height,
                       SWP_NOZORDER | SWP_NOACTIVATE);
      }
      result->Success();
    } else if (method == "window_set_fullscreen") {
      if (hwnd_) {
        bool fullscreen = false;
        if (arguments) {
          auto it = arguments->find(flutter::EncodableValue("fullscreen"));
          if (it != arguments->end() &&
              std::holds_alternative<bool>(it->second)) {
            fullscreen = std::get<bool>(it->second);
          }
        }
        SetFullscreen(fullscreen);
      }
      result->Success();
    } else if (method == "window_is_fullscreen") {
      result->Success(flutter::EncodableValue(is_fullscreen_));
    } else if (method == "window_is_visible") {
      bool visible = hwnd_ != nullptr && ::IsWindowVisible(hwnd_) == TRUE;
      result->Success(flutter::EncodableValue(visible));
    } else {
      result->Error("-1", "unknown method: " + method);
    }
  }

 protected:
  void SetWindowHandle(HWND hwnd) { hwnd_ = hwnd; }

 private:
  void SetFullscreen(bool fullscreen) {
    if (fullscreen && !is_fullscreen_) {
      ::GetWindowRect(hwnd_, &saved_normal_rect_);
      saved_style_ = static_cast<LONG>(::GetWindowLongPtr(hwnd_, GWL_STYLE));
      ::SetWindowLongPtr(hwnd_, GWL_STYLE,
                         saved_style_ & ~(WS_CAPTION | WS_THICKFRAME));
      HMONITOR monitor = ::MonitorFromWindow(hwnd_, MONITOR_DEFAULTTONEAREST);
      MONITORINFO mi;
      mi.cbSize = sizeof(mi);
      if (::GetMonitorInfo(monitor, &mi)) {
        RECT r = mi.rcMonitor;
        ::SetWindowPos(hwnd_, HWND_TOP, r.left, r.top,
                       r.right - r.left, r.bottom - r.top,
                       SWP_FRAMECHANGED | SWP_NOACTIVATE);
      }
      is_fullscreen_ = true;
    } else if (!fullscreen && is_fullscreen_) {
      ::SetWindowLongPtr(hwnd_, GWL_STYLE, saved_style_);
      ::SetWindowPos(hwnd_, nullptr, saved_normal_rect_.left,
                     saved_normal_rect_.top,
                     saved_normal_rect_.right - saved_normal_rect_.left,
                     saved_normal_rect_.bottom - saved_normal_rect_.top,
                     SWP_FRAMECHANGED | SWP_NOACTIVATE);
      is_fullscreen_ = false;
    }
  }

  std::string window_id_;
  HWND hwnd_;
  std::string window_argument_;
  std::shared_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  RECT saved_normal_rect_{};
  LONG saved_style_ = 0;
  bool is_fullscreen_ = false;
};

#endif  // DESKTOP_MULTI_WINDOW_WINDOWS_FLUTTER_WINDOW_WRAPPER_H_
