from pathlib import Path

def prepare(root):
    folder = Path(root) / 'runner'
    main = folder / 'main.cpp'
    source = main.read_text().replace('L"iranproxy"', 'L"IranProxy"')
    setup = """
  HANDLE singleton = CreateMutexW(nullptr, FALSE, L"Local\\\\IranProxyDesktop");
  if (singleton == nullptr || GetLastError() == ERROR_ALREADY_EXISTS) {
    return EXIT_SUCCESS;
  }
  // Non-inherited handle. The OS terminates child cores if the app crashes.
  HANDLE job = CreateJobObjectW(nullptr, nullptr);
  if (job != nullptr) {
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation,
                                 &limits, sizeof(limits)) ||
        !AssignProcessToJobObject(job, GetCurrentProcess())) {
      CloseHandle(job);
    }
  }
"""
    main.write_text(source.replace('  ::CoInitializeEx', setup + '  ::CoInitializeEx'))
    runner = folder / 'flutter_window.cpp'
    source = runner.read_text()
    insert = """
  if (message == WM_SIZE && wparam == SIZE_MINIMIZED && Tray(hwnd, NIM_ADD)) {
    ShowWindow(hwnd, SW_HIDE);
    return 0;
  }
  if (message == kTray && (lparam == WM_LBUTTONUP || lparam == WM_RBUTTONUP)) {
    Tray(hwnd, NIM_DELETE);
    RestoreIranProxy(hwnd);
    return 0;
  }
  if (message == WM_DESTROY) Tray(hwnd, NIM_DELETE);
  static const UINT taskbar = RegisterWindowMessageW(L"TaskbarCreated");
  if (message == taskbar && !IsWindowVisible(hwnd)) RestoreIranProxy(hwnd);
"""
    target = '  // Give Flutter'
    assert target in source
    runner.write_text(source.replace('#include "flutter_window.h"', '#include "flutter_window.h"\n#include "tray.inc"').replace(target, insert+target))
    (folder/'tray.inc').write_bytes(Path('native/tray.inc').read_bytes())
    # The plugin selects C++20, but also forces MSVC's obsolete TS implementation.
    cmake = Path(root)/'CMakeLists.txt'
    with cmake.open('a') as f:
        f.write("""
if(TARGET local_auth_windows_plugin)
  get_target_property(iran_auth_options local_auth_windows_plugin COMPILE_OPTIONS)
  list(REMOVE_ITEM iran_auth_options "/await")
  set_property(TARGET local_auth_windows_plugin PROPERTY COMPILE_OPTIONS "${iran_auth_options}")
  target_compile_features(local_auth_windows_plugin PRIVATE cxx_std_20)
  # Fix the coroutine in the generated build tree only. Keep the shared pub cache intact.
  get_target_property(iran_auth_root local_auth_windows_plugin SOURCE_DIR)
  get_target_property(iran_auth_src local_auth_windows_plugin SOURCES)
  file(READ "${iran_auth_root}/local_auth_plugin.cpp" iran_auth_cpp)
  string(REPLACE "    return consent_result;" "    co_return consent_result;" iran_auth_cpp "${iran_auth_cpp}")
  file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/iran_auth.cpp" "${iran_auth_cpp}")
  list(FILTER iran_auth_src EXCLUDE REGEX "local_auth_plugin[.]cpp$")
  list(APPEND iran_auth_src "${CMAKE_CURRENT_BINARY_DIR}/iran_auth.cpp")
  set_property(TARGET local_auth_windows_plugin PROPERTY SOURCES "${iran_auth_src}")
  target_include_directories(local_auth_windows_plugin PRIVATE "${iran_auth_root}")
endif()
""")
