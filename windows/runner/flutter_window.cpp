#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

// Splits a full command line (as sent by the second instance) into UTF-8
// arguments, skipping the executable path.
flutter::EncodableList ArgsFromCommandLine(const std::wstring& command_line) {
  flutter::EncodableList args;
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(command_line.c_str(), &argc);
  if (argv == nullptr) {
    return args;
  }
  for (int i = 1; i < argc; i++) {
    args.emplace_back(Utf8FromUtf16(argv[i]));
  }
  ::LocalFree(argv);
  return args;
}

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

  launch_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "zaad_console/launch",
          &flutter::StandardMethodCodec::GetInstance());
  launch_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "ready") {
          result->NotImplemented();
          return;
        }
        dart_ready_ = true;
        result->Success();
        auto pending = std::move(pending_launches_);
        pending_launches_.clear();
        for (auto& args : pending) {
          DeliverLaunch(std::move(args));
        }
      });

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
  launch_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::DeliverLaunch(flutter::EncodableList args) {
  if (!dart_ready_ || !launch_channel_) {
    pending_launches_.push_back(std::move(args));
    return;
  }
  launch_channel_->InvokeMethod(
      "openArgs", std::make_unique<flutter::EncodableValue>(std::move(args)));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data != nullptr && data->dwData == kLaunchCopyDataId &&
        data->lpData != nullptr) {
      std::wstring command_line(static_cast<const wchar_t*>(data->lpData),
                                data->cbData / sizeof(wchar_t));
      while (!command_line.empty() && command_line.back() == L'\0') {
        command_line.pop_back();
      }
      DeliverLaunch(ArgsFromCommandLine(command_line));
      return TRUE;
    }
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
