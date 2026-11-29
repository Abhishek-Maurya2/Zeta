#include "flutter_window.h"

#include <cmath>
#include <cstdint>
#include <dwmapi.h>
#include <mmsystem.h>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "jump_list.h"
#include "resource.h"
#include "utils.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  title_bar_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "zeta/windows_title_bar",
          &flutter::StandardMethodCodec::GetInstance());

  title_bar_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "updateTitleBar") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            HWND hwnd = GetHandle();
            if (hwnd && IsWindow(hwnd)) {
              auto dark_it = args->find(flutter::EncodableValue("isDark"));
              if (dark_it != args->end()) {
                if (const auto* val = std::get_if<bool>(&dark_it->second)) {
                  BOOL dark = *val ? TRUE : FALSE;
                  DwmSetWindowAttribute(hwnd, 20, &dark, sizeof(dark));
                }
              }

              auto color_it = args->find(flutter::EncodableValue("color"));
              if (color_it != args->end()) {
                COLORREF cref = 0;
                bool has_color = false;
                if (const auto* val = std::get_if<int32_t>(&color_it->second)) {
                  int32_t c = *val;
                  cref = RGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
                  has_color = true;
                } else if (const auto* val64 = std::get_if<int64_t>(&color_it->second)) {
                  int64_t c = *val64;
                  cref = RGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
                  has_color = true;
                }
                if (has_color) {
                  DwmSetWindowAttribute(hwnd, 35, &cref, sizeof(cref));
                }
              }

              auto text_it = args->find(flutter::EncodableValue("textColor"));
              if (text_it != args->end()) {
                COLORREF text_cref = 0;
                bool has_text = false;
                if (const auto* val = std::get_if<int32_t>(&text_it->second)) {
                  int32_t c = *val;
                  text_cref = RGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
                  has_text = true;
                } else if (const auto* val64 = std::get_if<int64_t>(&text_it->second)) {
                  int64_t c = *val64;
                  text_cref = RGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
                  has_text = true;
                }
                if (has_text) {
                  DwmSetWindowAttribute(hwnd, 36, &text_cref, sizeof(text_cref));
                }
              }
            }
          }
          result->Success();
        } else if (call.method_name() == "setFullscreen") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            auto it = args->find(flutter::EncodableValue("fullscreen"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                SetFullscreen(*val);
              }
            }
          }
          result->Success();
        } else if (call.method_name() == "setWakeLock") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            auto it = args->find(flutter::EncodableValue("enable"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                if (*val) {
                  SetThreadExecutionState(ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED);
                } else {
                  SetThreadExecutionState(ES_CONTINUOUS);
                }
              }
            }
          }
          result->Success();
        } else if (call.method_name() == "initTray") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          bool min_to_tray = true;
          if (args) {
            auto it = args->find(flutter::EncodableValue("minimizeToTray"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                min_to_tray = *val;
              }
            }
          }
          this->InitTray(min_to_tray);
          result->Success();
        } else if (call.method_name() == "showWindow") {
          this->ShowFromTray();
          result->Success();
        } else if (call.method_name() == "hideToTray") {
          this->HideToTray();
          result->Success();
        } else if (call.method_name() == "setMinimizeToTray") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args) {
            auto it = args->find(flutter::EncodableValue("enable"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                this->InitTray(*val);
              }
            }
          }
          result->Success();
        } else if (call.method_name() == "removeTray") {
          this->RemoveTray();
          result->Success();
        } else if (call.method_name() == "isWindowVisible") {
          HWND hwnd = GetHandle();
          bool visible = hwnd && IsWindowVisible(hwnd);
          result->Success(flutter::EncodableValue(visible));
        } else if (call.method_name() == "isStartupLaunchEnabled") {
          HKEY hkey = nullptr;
          bool enabled = false;
          if (RegOpenKeyExW(HKEY_CURRENT_USER,
                            L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                            0, KEY_READ, &hkey) == ERROR_SUCCESS) {
            DWORD type = 0;
            DWORD data_size = 0;
            if (RegQueryValueExW(hkey, L"Zeta", nullptr, &type, nullptr, &data_size) == ERROR_SUCCESS) {
              enabled = true;
            }
            RegCloseKey(hkey);
          }
          result->Success(flutter::EncodableValue(enabled));
        } else if (call.method_name() == "setStartupLaunchEnabled") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          bool enable = false;
          if (args) {
            auto it = args->find(flutter::EncodableValue("enabled"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                enable = *val;
              }
            }
          }

          bool success = false;
          HKEY hkey = nullptr;
          if (RegOpenKeyExW(HKEY_CURRENT_USER,
                            L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                            0, KEY_SET_VALUE, &hkey) == ERROR_SUCCESS) {
            if (enable) {
              wchar_t exe_path[MAX_PATH];
              if (GetModuleFileNameW(nullptr, exe_path, MAX_PATH) > 0) {
                std::wstring cmd = L"\"" + std::wstring(exe_path) + L"\" --background";
                DWORD bytes = static_cast<DWORD>((cmd.length() + 1) * sizeof(wchar_t));
                if (RegSetValueExW(hkey, L"Zeta", 0, REG_SZ,
                                  reinterpret_cast<const BYTE*>(cmd.c_str()),
                                  bytes) == ERROR_SUCCESS) {
                  success = true;
                }
              }
            } else {
              RegDeleteValueW(hkey, L"Zeta");
              success = true;
            }
            RegCloseKey(hkey);
          }
          result->Success(flutter::EncodableValue(success));
        } else if (call.method_name() == "resetWindowSize") {
          this->ResetWindowState();
          HWND hwnd = GetHandle();
          if (hwnd && IsWindow(hwnd)) {
            HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
            UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
            double scale = dpi / 96.0;
            int w = static_cast<int>(1280 * scale);
            int h = static_cast<int>(720 * scale);
            MONITORINFO mi = { sizeof(mi) };
            if (GetMonitorInfo(monitor, &mi)) {
              int x = mi.rcWork.left + ((mi.rcWork.right - mi.rcWork.left) - w) / 2;
              int y = mi.rcWork.top + ((mi.rcWork.bottom - mi.rcWork.top) - h) / 2;
              ShowWindow(hwnd, SW_RESTORE);
              SetWindowPos(hwnd, nullptr, x, y, w, h, SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
            }
          }
          result->Success();
        } else if (call.method_name() == "forceClose") {
          this->ForceClose();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  shortcuts_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "zeta/windows_shortcuts",
          &flutter::StandardMethodCodec::GetInstance());

  shortcuts_channel_->SetMethodCallHandler(
      [](const auto& call, auto result) {
        if (call.method_name() == "setupJumpList") {
          bool ok = jump_list::SetupTaskbarJumpList();
          result->Success(flutter::EncodableValue(ok));
        } else {
          result->NotImplemented();
        }
      });

  pomodoro_sound_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "zeta/pomodoro_sound",
          &flutter::StandardMethodCodec::GetInstance());

  pomodoro_sound_channel_->SetMethodCallHandler(
      [](const auto& call, auto result) {
        if (call.method_name() == "playCompletionChime") {
          static const std::vector<uint8_t> kChimeWav = []() {
            constexpr int kSampleRate = 44100;
            constexpr double kDurationSec = 0.45;
            constexpr int kNumSamples =
                static_cast<int>(kSampleRate * kDurationSec);
            constexpr int kDataBytes = kNumSamples * 2;
            constexpr int kChunkSize = 36 + kDataBytes;
            constexpr double kTwoPi = 6.283185307179586;

            std::vector<uint8_t> wav;
            wav.reserve(44 + kDataBytes);
            auto push32 = [&](uint32_t v) {
              wav.push_back(static_cast<uint8_t>(v & 0xFF));
              wav.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
              wav.push_back(static_cast<uint8_t>((v >> 16) & 0xFF));
              wav.push_back(static_cast<uint8_t>((v >> 24) & 0xFF));
            };
            auto push16 = [&](uint16_t v) {
              wav.push_back(static_cast<uint8_t>(v & 0xFF));
              wav.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
            };

            // RIFF header
            wav.insert(wav.end(), {'R', 'I', 'F', 'F'});
            push32(static_cast<uint32_t>(kChunkSize));
            wav.insert(wav.end(), {'W', 'A', 'V', 'E'});
            // fmt chunk
            wav.insert(wav.end(), {'f', 'm', 't', ' '});
            push32(16);
            push16(1);  // PCM
            push16(1);  // Mono
            push32(kSampleRate);
            push32(kSampleRate * 2);
            push16(2);
            push16(16);
            // data chunk
            wav.insert(wav.end(), {'d', 'a', 't', 'a'});
            push32(static_cast<uint32_t>(kDataBytes));

            for (int i = 0; i < kNumSamples; ++i) {
              double t = static_cast<double>(i) / kSampleRate;
              double sample = 0.0;
              // Note 1: C6 (1046.5 Hz)
              if (t < 0.22) {
                double env = std::min(1.0, t / 0.01) * std::exp(-t * 14.0);
                sample += 0.30 * env * std::sin(kTwoPi * 1046.50 * t);
              }
              // Note 2: E6 (1318.51 Hz)
              if (t >= 0.12) {
                double t2 = t - 0.12;
                double env = std::min(1.0, t2 / 0.01) * std::exp(-t2 * 9.0);
                sample += 0.35 * env * std::sin(kTwoPi * 1318.51 * t2);
              }
              int16_t pcm = static_cast<int16_t>(
                  std::max(-1.0, std::min(1.0, sample)) * 32767.0);
              push16(static_cast<uint16_t>(pcm));
            }
            return wav;
          }();

          PlaySoundW(reinterpret_cast<LPCWSTR>(kChimeWav.data()), nullptr,
                     SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  jump_list::SetupTaskbarJumpList();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetFullscreen(bool fullscreen) {
  HWND hwnd = GetHandle();
  if (!hwnd || !IsWindow(hwnd)) return;

  if (fullscreen && !is_fullscreen_) {
    dw_prev_style_ = GetWindowLong(hwnd, GWL_STYLE);
    dw_prev_ex_style_ = GetWindowLong(hwnd, GWL_EXSTYLE);
    GetWindowPlacement(hwnd, &wp_prev_);

    HMONITOR hmon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi = { sizeof(mi) };
    if (GetMonitorInfo(hmon, &mi)) {
      SetWindowLong(hwnd, GWL_STYLE, dw_prev_style_ & ~WS_OVERLAPPEDWINDOW);
      SetWindowPos(hwnd, HWND_TOP,
                   mi.rcMonitor.left, mi.rcMonitor.top,
                   mi.rcMonitor.right - mi.rcMonitor.left,
                   mi.rcMonitor.bottom - mi.rcMonitor.top,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
      is_fullscreen_ = true;
    }
  } else if (!fullscreen && is_fullscreen_) {
    SetWindowLong(hwnd, GWL_STYLE, dw_prev_style_);
    SetWindowLong(hwnd, GWL_EXSTYLE, dw_prev_ex_style_);
    SetWindowPlacement(hwnd, &wp_prev_);
    SetWindowPos(hwnd, NULL, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                 SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    is_fullscreen_ = false;
  }
}

void FlutterWindow::OnDestroy() {
  if (is_fullscreen_) {
    SetFullscreen(false);
  }
  SetThreadExecutionState(ES_CONTINUOUS);
  RemoveTray();
  title_bar_channel_ = nullptr;
  shortcuts_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

// ─── System Tray Implementation ─────────────────────────────────────────────

void FlutterWindow::InitTray(bool minimize_to_tray) {
  minimize_to_tray_ = minimize_to_tray;
  if (!minimize_to_tray) {
    RemoveTray();
    return;
  }

  if (tray_initialized_) {
    return;
  }

  HWND hwnd = GetHandle();
  if (!hwnd) return;

  // Create tray context menu
  tray_menu_ = CreatePopupMenu();
  AppendMenuW(tray_menu_, MF_STRING, 1, L"Show Zeta");
  AppendMenuW(tray_menu_, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(tray_menu_, MF_STRING, 2, L"Quit");

  // Initialize NOTIFYICONDATA
  ZeroMemory(&nid_, sizeof(nid_));
  nid_.cbSize = sizeof(NOTIFYICONDATA);
  nid_.hWnd = hwnd;
  nid_.uID = 1;
  nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid_.uCallbackMessage = WM_TRAY_ICON;
  nid_.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(nid_.szTip, L"Zeta");

  Shell_NotifyIconW(NIM_ADD, &nid_);
  tray_initialized_ = true;
}

bool FlutterWindow::Show() {
  if (is_hidden_to_tray_) {
    return false;
  }
  return Win32Window::Show();
}

void FlutterWindow::ShowFromTray() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  is_hidden_to_tray_ = false;
  ShowWindow(hwnd, is_maximized_ ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, is_maximized_ ? SW_SHOWMAXIMIZED : SW_RESTORE);
  }
  SetForegroundWindow(hwnd);
  if (title_bar_channel_) {
    title_bar_channel_->InvokeMethod("trayShow", nullptr);
  }
}

void FlutterWindow::HideToTray() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  SaveWindowState();
  is_hidden_to_tray_ = true;
  ShowWindow(hwnd, SW_HIDE);
  if (title_bar_channel_) {
    title_bar_channel_->InvokeMethod("trayHide", nullptr);
  }
}

void FlutterWindow::RemoveTray() {
  if (tray_initialized_) {
    Shell_NotifyIconW(NIM_DELETE, &nid_);
    tray_initialized_ = false;
  }
  if (tray_menu_) {
    DestroyMenu(tray_menu_);
    tray_menu_ = nullptr;
  }
}

void FlutterWindow::ForceClose() {
  SaveWindowState();
  RemoveTray();
  HWND hwnd = GetHandle();
  if (hwnd) {
    DestroyWindow(hwnd);
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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

    // ─── Window Close / Minimize to Tray ──────────────────────────────────
    case WM_CLOSE:
      SaveWindowState();
      if (title_bar_channel_) {
        title_bar_channel_->InvokeMethod("windowCloseRequested", nullptr);
        return 0;  // Prevent default close/destroy so Flutter can confirm or minimize
      }
      if (tray_initialized_ && minimize_to_tray_) {
        HideToTray();
        return 0;  // Prevent default close/destroy
      }
      break;

    // ─── System Tray Icon Events ──────────────────────────────────────────
    case WM_TRAY_ICON:
      if (lparam == WM_LBUTTONDBLCLK || lparam == WM_LBUTTONUP) {
        ShowFromTray();
      } else if (lparam == WM_RBUTTONUP) {
        POINT pt;
        GetCursorPos(&pt);
        SetForegroundWindow(hwnd);
        int cmd = TrackPopupMenu(tray_menu_,
                                 TPM_RETURNCMD | TPM_NONOTIFY,
                                 pt.x, pt.y, 0, hwnd, nullptr);
        if (cmd == 1) {
          ShowFromTray();
        } else if (cmd == 2) {
          // Real quit: notify Flutter side to confirm or quit
          if (title_bar_channel_) {
            title_bar_channel_->InvokeMethod(
                "trayQuitRequested",
                std::make_unique<flutter::EncodableValue>(true));
          } else {
            ForceClose();
          }
        }
      }
      return 0;

    case WM_COPYDATA: {
      auto cds = reinterpret_cast<PCOPYDATASTRUCT>(lparam);
      if (cds && cds->dwData == 0x5A455441) {  // 'ZETA'
        const wchar_t* cmd = reinterpret_cast<const wchar_t*>(cds->lpData);
        if (cmd && shortcuts_channel_) {
          std::wstring wcmd(cmd);
          std::string route;
          size_t pos = wcmd.find(L"--route=");
          if (pos != std::wstring::npos) {
            std::wstring wroute = wcmd.substr(pos + 8);
            size_t space_pos = wroute.find(L' ');
            if (space_pos != std::wstring::npos) {
              wroute = wroute.substr(0, space_pos);
            }
            route = Utf8FromUtf16(wroute.c_str());
          } else {
            route = Utf8FromUtf16(wcmd.c_str());
          }

          if (!route.empty()) {
            shortcuts_channel_->InvokeMethod(
                "onShortcut",
                std::make_unique<flutter::EncodableValue>(route));
          }
        }
        // Also bring the window to foreground when receiving commands from another instance
        ShowFromTray();
        return TRUE;
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

