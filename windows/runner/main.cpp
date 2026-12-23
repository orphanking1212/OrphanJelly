#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shlobj.h>

#include <string>

#include "flutter_window.h"
#include "utils.h"

// Settings, downloads and the saved login live in a folder named after the
// company and product in Runner.rc. Brings along the one from before 1.0.
static void MoveOldFolder(REFKNOWNFOLDERID place) {
  PWSTR found = nullptr;
  if (SUCCEEDED(::SHGetKnownFolderPath(place, KF_FLAG_DEFAULT, nullptr,
                                       &found))) {
    const std::wstring base(found);
    const std::wstring from = base + L"\\com.orphanflix\\orphanjelly";
    const std::wstring parent = base + L"\\io.github.orphanking1212";
    const std::wstring to = parent + L"\\OrphanJelly";
    if (::GetFileAttributesW(from.c_str()) != INVALID_FILE_ATTRIBUTES &&
        ::GetFileAttributesW(to.c_str()) == INVALID_FILE_ATTRIBUTES) {
      ::CreateDirectoryW(parent.c_str(), nullptr);
      if (::MoveFileExW(from.c_str(), to.c_str(), 0)) {
        // Goes only if nothing else is in it.
        ::RemoveDirectoryW((base + L"\\com.orphanflix").c_str());
      }
    }
  }
  ::CoTaskMemFree(found);
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  MoveOldFolder(FOLDERID_RoamingAppData);
  MoveOldFolder(FOLDERID_LocalAppData);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"OrphanJelly", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
