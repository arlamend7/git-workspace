#include "flutter_window.h"

#include <shellapi.h>

#include <cwchar>
#include <optional>

#include <flutter/standard_method_codec.h>

#include "resource.h"

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 11;
constexpr UINT kTrayId = 1;
enum TrayCommand { kOpen = 1, kRefresh, kSettings, kAdvancedSettings, kQuit };
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  desktop_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(),
      "net.devcom.gitWorkspace/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  notifications_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "net.devcom.gitWorkspace/notifications",
          &flutter::StandardMethodCodec::GetInstance());
  notifications_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "requestPermission") {
          result->Success(flutter::EncodableValue(tray_active_));
        } else if (call.method_name() == "fetchFailed") {
          NOTIFYICONDATAW icon{};
          icon.cbSize = sizeof(icon);
          icon.hWnd = tray_window_;
          icon.uID = kTrayId;
          icon.uFlags = NIF_INFO;
          icon.dwInfoFlags = NIIF_WARNING | NIIF_RESPECT_QUIET_TIME;
          wcscpy_s(icon.szInfoTitle, L"Git Workspace");
          wcscpy_s(icon.szInfo, L"Background Git fetch could not complete. "
                                L"Check your repositories.");
          if (tray_active_ && Shell_NotifyIconW(NIM_MODIFY, &icon)) {
            result->Success();
          } else {
            result->Error("unavailable", "Windows notifications unavailable.");
          }
        } else {
          result->NotImplemented();
        }
      });
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  AddTrayIcon(GetHandle());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  notifications_channel_.reset();
  desktop_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::AddTrayIcon(HWND window) {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = window;
  tray_window_ = window;
  icon.uID = kTrayId;
  icon.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  icon.uCallbackMessage = kTrayMessage;
  icon.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon.szTip, _countof(icon.szTip), L"Git Workspace");
  tray_active_ = Shell_NotifyIconW(NIM_ADD, &icon) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_active_) return;
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = tray_window_;
  icon.uID = kTrayId;
  Shell_NotifyIconW(NIM_DELETE, &icon);
  tray_active_ = false;
}

void FlutterWindow::RestoreWindow(HWND window) {
  ShowWindow(window, SW_RESTORE);
  SetForegroundWindow(window);
}

void FlutterWindow::ShowTrayMenu(HWND window) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kOpen, L"Open Git Workspace");
  AppendMenuW(menu, MF_STRING, kRefresh, L"Refresh repositories");
  AppendMenuW(menu, MF_STRING, kSettings, L"Settings");
  AppendMenuW(menu, MF_STRING, kAdvancedSettings, L"Advanced settings");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, L"Quit Git Workspace");
  POINT point{};
  GetCursorPos(&point);
  SetForegroundWindow(window);
  const auto command = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
      point.x, point.y, 0, window, nullptr);
  DestroyMenu(menu);
  PostMessageW(window, WM_NULL, 0, 0);
  switch (command) {
    case kOpen:
      RestoreWindow(window);
      break;
    case kSettings:
      RestoreWindow(window);
      if (desktop_channel_) desktop_channel_->InvokeMethod("settings", nullptr);
      break;
    case kAdvancedSettings:
      RestoreWindow(window);
      if (desktop_channel_) desktop_channel_->InvokeMethod("advancedSettings", nullptr);
      break;
    case kRefresh:
      if (desktop_channel_) desktop_channel_->InvokeMethod("refresh", nullptr);
      break;
    case kQuit:
      RemoveTrayIcon();
      PostMessageW(window, WM_CLOSE, 0, 0);
      break;
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (taskbar_created_ && message == taskbar_created_) {
    AddTrayIcon(hwnd);
    if (!tray_active_ && !IsWindowVisible(hwnd)) RestoreWindow(hwnd);
    return 0;
  }
  if (message == kReopenMessage) {
    RestoreWindow(hwnd);
    return 0;
  }
  if (message == kTrayMessage) {
    if (lparam == WM_LBUTTONUP) RestoreWindow(hwnd);
    if (lparam == WM_RBUTTONUP) ShowTrayMenu(hwnd);
    return 0;
  }
  if (message == WM_CLOSE && tray_active_) {
    ShowWindow(hwnd, SW_HIDE);
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
