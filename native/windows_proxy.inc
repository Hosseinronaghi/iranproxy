#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <wininet.h>
#include <optional>
#include <string>
#pragma comment(lib, "wininet.lib")

namespace {
// Keep the user's existing proxy and auto-detection settings in memory. The
// runner owns this change so a terminated child core cannot strand the proxy.
struct LanProxy {
  DWORD flags{};
  std::wstring address;
  std::wstring bypass;
  std::wstring pac;
};
std::optional<LanProxy> savedProxy;
constexpr wchar_t kIranProxyAddress[] = L"127.0.0.1:2080";

bool ReadLanProxy(LanProxy& value) {
  INTERNET_PER_CONN_OPTIONW items[4]{};
  items[0].dwOption = INTERNET_PER_CONN_FLAGS_UI;
  items[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
  items[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
  items[3].dwOption = INTERNET_PER_CONN_AUTOCONFIG_URL;
  INTERNET_PER_CONN_OPTION_LISTW list{};
  list.dwSize = sizeof(list);
  list.dwOptionCount = 4;
  list.pOptions = items;
  DWORD size = sizeof(list);
  const BOOL ok = InternetQueryOptionW(
      nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION, &list, &size);
  if (ok) {
    value.flags = items[0].Value.dwValue;
    if (items[1].Value.pszValue) value.address = items[1].Value.pszValue;
    if (items[2].Value.pszValue) value.bypass = items[2].Value.pszValue;
    if (items[3].Value.pszValue) value.pac = items[3].Value.pszValue;
  }
  for (int i = 1; i < 4; ++i) {
    if (items[i].Value.pszValue) GlobalFree(items[i].Value.pszValue);
  }
  return ok != FALSE;
}

bool WriteLanProxy(LanProxy value) {
  INTERNET_PER_CONN_OPTIONW items[4]{};
  items[0].dwOption = INTERNET_PER_CONN_FLAGS;
  items[0].Value.dwValue = value.flags;
  items[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
  items[1].Value.pszValue = value.address.data();
  items[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
  items[2].Value.pszValue = value.bypass.data();
  items[3].dwOption = INTERNET_PER_CONN_AUTOCONFIG_URL;
  items[3].Value.pszValue = value.pac.data();
  INTERNET_PER_CONN_OPTION_LISTW list{};
  list.dwSize = sizeof(list);
  list.dwOptionCount = 4;
  list.pOptions = items;
  if (!InternetSetOptionW(nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION,
                          &list, sizeof(list))) return false;
  InternetSetOptionW(nullptr, INTERNET_OPTION_SETTINGS_CHANGED, nullptr, 0);
  InternetSetOptionW(nullptr, INTERNET_OPTION_REFRESH, nullptr, 0);
  return true;
}

bool RestoreLanProxy() {
  if (!savedProxy) return true;
  LanProxy current;
  if (!ReadLanProxy(current)) return false;
  // Respect later changes from the user or another application.
  if ((current.flags & PROXY_TYPE_PROXY) != 0 &&
      current.address == kIranProxyAddress && current.bypass.empty() &&
      current.pac.empty() &&
      (current.flags & (PROXY_TYPE_AUTO_DETECT | PROXY_TYPE_AUTO_PROXY_URL)) == 0 &&
      !WriteLanProxy(*savedProxy)) return false;
  savedProxy.reset();
  return true;
}

bool StartLanProxy() {
  if (!RestoreLanProxy()) return false;
  LanProxy previous;
  if (!ReadLanProxy(previous)) return false;
  savedProxy = previous;
  LanProxy next;
  next.flags = PROXY_TYPE_DIRECT | PROXY_TYPE_PROXY;
  next.address = kIranProxyAddress;
  if (WriteLanProxy(next)) return true;
  RestoreLanProxy();
  return false;
}

void RegisterProxyChannel(flutter::BinaryMessenger* messenger) {
  flutter::MethodChannel<flutter::EncodableValue> channel(
      messenger, "org.iranproxy/system", &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() != "enable" && call.method_name() != "restore") {
      result->NotImplemented();
      return;
    }
    const bool success = call.method_name() == "enable" ? StartLanProxy() : RestoreLanProxy();
    if (success) result->Success();
    else result->Error("system_proxy", "Unable to update Windows proxy");
  });
}
}
