#include "utils.h"

#include <flutter_windows.h>
#include <io.h>
#include <stdio.h>
#include <windows.h>
#include <shellapi.h>

#include <iostream>

void CreateAndAttachConsole() {
  if (::AllocConsole()) {
    FILE *unused;
    if (freopen_s(&unused, "CONOUT$", "w", stdout)) {
      _dup2(_fileno(stdout), 1);
    }
    if (freopen_s(&unused, "CONOUT$", "w", stderr)) {
      _dup2(_fileno(stdout), 2);
    }
    std::ios::sync_with_stdio();
    FlutterDesktopResyncOutputStreams();
  }
}

std::vector<std::string> GetCommandLineArguments() {
  // Convert the UTF-16 command line arguments to UTF-8 for the Engine to use.
  int argc;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv == nullptr) {
    return std::vector<std::string>();
  }

  std::vector<std::string> command_line_arguments;

  // Skip the first argument as it's the binary name.
  for (int i = 1; i < argc; i++) {
    command_line_arguments.push_back(Utf8FromUtf16(argv[i]));
  }

  ::LocalFree(argv);

  return command_line_arguments;
}

std::string Utf8FromUtf16(const wchar_t* utf16_string) {
  if (utf16_string == nullptr) {
    return std::string();
  }
  int target_length = ::WideCharToMultiByte(
      CP_UTF8, WC_ERR_INVALID_CHARS, utf16_string,
      -1, nullptr, 0, nullptr, nullptr);
  std::string utf8_string;
  if (target_length == 0 || target_length > utf8_string.max_size()) {
    return utf8_string;
  }
  utf8_string.resize(target_length);
  int converted_length = ::WideCharToMultiByte(
      CP_UTF8, WC_ERR_INVALID_CHARS, utf16_string,
      -1, utf8_string.data(),
      target_length, nullptr, nullptr);
  if (converted_length == 0) {
    return std::string();
  }
  // WideCharToMultiByte includes the terminator when input length is -1.
  utf8_string.pop_back();
  return utf8_string;
}

bool IsShellFilePath(const std::string& path) {
  // Explorer passes the same plain path for Open With and a default app.
  // Leave protocol activations to app_links.
  const bool drive = path.size() >= 3 && path[1] == ':' &&
                     (path[2] == '\\' || path[2] == '/');
  return drive || path.rfind("\\\\", 0) == 0;
}

bool ForwardFileToInstance(const std::string& path) {
  std::wstring self(32768, L'\0');
  const DWORD size = GetModuleFileNameW(nullptr, self.data(),
                                        static_cast<DWORD>(self.size()));
  if (!size || size >= self.size()) return false;
  HWND window = nullptr;
  while ((window = FindWindowExW(nullptr, window, L"FLUTTER_RUNNER_WIN32_WINDOW",
                                  nullptr)) != nullptr) {
    DWORD pid = 0;
    GetWindowThreadProcessId(window, &pid);
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!process) continue;
    std::wstring executable(32768, L'\0');
    DWORD length = static_cast<DWORD>(executable.size());
    const BOOL found = QueryFullProcessImageNameW(
        process, 0, executable.data(), &length);
    CloseHandle(process);
    if (!found || _wcsicmp(self.c_str(), executable.c_str()) != 0) continue;

    COPYDATASTRUCT data{};
    data.dwData = kOpenVideoMessage;
    data.cbData = static_cast<DWORD>(path.size());
    data.lpData = const_cast<char*>(path.data());
    DWORD_PTR accepted = 0;
    if (SendMessageTimeoutW(window, WM_COPYDATA, 0,
                            reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                            3000, &accepted) && accepted == TRUE) {
      if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
      SetForegroundWindow(window);
      return true;
    }
  }
  return false;
}
