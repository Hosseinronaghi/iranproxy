#include <shellapi.h>
#include "resource.h"
#pragma comment(lib, "shell32.lib")

namespace {
constexpr UINT kTray = WM_APP + 101;
bool Tray(HWND hwnd, DWORD operation) {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = hwnd;
  data.uID = 1;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTray;
  data.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(data.szTip, L"IranProxy");
  return Shell_NotifyIconW(operation, &data) != FALSE;
}
void RestoreIranProxy(HWND hwnd) {
  ShowWindow(hwnd, SW_RESTORE);
  SetForegroundWindow(hwnd);
}
}
