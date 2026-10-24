#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr wchar_t kSingleInstanceMutexName[] =
    L"Local\\ZaadConsole.SingleInstance";
constexpr wchar_t kWindowTitle[] = L"Zaad Console";

// Hands this process's command line to the running instance and brings its
// window to the front. Returns false if no running window answered (e.g. it is
// still starting up or shutting down), in which case this process starts
// normally.
bool ForwardToRunningInstance() {
  HWND existing = nullptr;
  for (int attempt = 0; attempt < 30 && existing == nullptr; attempt++) {
    existing = ::FindWindowW(kWindowClassName, nullptr);
    if (existing == nullptr) {
      ::Sleep(100);
    }
  }
  if (existing == nullptr) {
    return false;
  }

  const wchar_t* command_line = ::GetCommandLineW();
  COPYDATASTRUCT data{};
  data.dwData = kLaunchCopyDataId;
  data.cbData =
      static_cast<DWORD>((wcslen(command_line) + 1) * sizeof(wchar_t));
  data.lpData = const_cast<wchar_t*>(command_line);
  DWORD_PTR reply = 0;
  if (!::SendMessageTimeoutW(existing, WM_COPYDATA, 0,
                             reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                             3000, &reply)) {
    return false;
  }

  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  }
  ::SetForegroundWindow(existing);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutexName);
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS &&
      ForwardToRunningInstance()) {
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
