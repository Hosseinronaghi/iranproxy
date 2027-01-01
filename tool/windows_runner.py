from pathlib import Path

import re


def stamp_product(rc, manifest):
    match = re.search(r'^version: (\d+\.\d+\.\d+)\+(\d+)$', manifest.read_text(), re.M)
    if not match:
        raise ValueError('Expected major.minor.patch+build')
    version = '.'.join(match.groups())
    if any(int(n) > 65535 for n in version.split('.')):
        raise ValueError('Windows version component out of range')
    text = rc.read_text(encoding='utf-8')
    for key, value in [('ProductName', 'IranProxy'), ('ProductVersion', version),
                       ('FileVersion', version)]:
        text, count = re.subn(r'VALUE "' + key + r'",[^\r\n]+',
                              lambda m: f'VALUE "{key}", "{value}" ' + r'"\0"', text)
        if count != 1:
            raise ValueError(f'Unexpected Runner.rc field {key}')
    rc.write_text(text, encoding='utf-8')


def prepare(root):
    folder = Path(root) / 'runner'
    stamp_product(folder / 'Runner.rc', Path('pubspec.yaml'))
    main = folder / 'main.cpp'
    source = main.read_text().replace('L"iranproxy"', 'L"IranProxy"')
    setup = """
  HANDLE singleton = CreateMutexW(nullptr, FALSE, L"Local\\\\IranProxyDesktop");
  if (singleton == nullptr) return EXIT_FAILURE;
  if (GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND other = FindWindowW(L"IRANPROXY_WIN32_WINDOW", L"IranProxy");
    if (other != nullptr) {
      ShowWindow(other, SW_RESTORE);
      SetForegroundWindow(other);
    }
    CloseHandle(singleton);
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
    native = folder / 'win32_window.cpp'
    native.write_text(native.read_text().replace("FLUTTER_RUNNER_WIN32_WINDOW","IRANPROXY_WIN32_WINDOW"))
    marker = '  window.SetQuitOnClose(true);'
    assert marker in source
    source = source.replace(marker, """
  HWND frame = window.GetHandle();
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (GetMonitorInfoW(MonitorFromWindow(frame, MONITOR_DEFAULTTOPRIMARY), &mi)) {
    const RECT& area = mi.rcWork;
    const int width = area.right - area.left;
    const int height = area.bottom - area.top;
    const int dpi = static_cast<int>(GetDpiForWindow(frame));
    int w = MulDiv(1190, dpi, 96);
    int h = MulDiv(800, dpi, 96);
    if (w > width) w = width;
    if (h > height) h = height;
    SetWindowPos(frame, nullptr, area.left + (width - w) / 2,
                 area.top + (height - h) / 2, w, h, SWP_NOZORDER | SWP_NOACTIVATE);
  }
  window.SetQuitOnClose(true);""")
    main.write_text(source.replace('  ::CoInitializeEx', setup + '  ::CoInitializeEx'))
    runner = folder / 'flutter_window.cpp'
    source = runner.read_text()
    insert = """
  if (message == WM_GETMINMAXINFO) {
    auto info = reinterpret_cast<MINMAXINFO*>(lparam);
    const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
    info->ptMinTrackSize.x = MulDiv(720, dpi, 96);
    info->ptMinTrackSize.y = MulDiv(480, dpi, 96);
    return 0;
  }
  if (message == WM_SHOWWINDOW && wparam != 0) Tray(hwnd, NIM_DELETE);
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
    register = '  RegisterPlugins(flutter_controller_->engine());'
    destroy = 'void FlutterWindow::OnDestroy() {'
    assert register in source and destroy in source
    source = source.replace(register, register+'\n  RegisterProxyChannel(flutter_controller_->engine()->messenger());')
    source = source.replace(destroy, destroy+'\n  RestoreLanProxy();')
    includes = '#include "flutter_window.h"\n#include "tray.inc"\n#include "windows_proxy.inc"'
    runner.write_text(source.replace('#include "flutter_window.h"', includes).replace(target,insert+target))
    for name in ['tray.inc','windows_proxy.inc']:
        (folder/name).write_bytes((Path('native')/name).read_bytes())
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
