// Shavix Windows runner safety layer (see shavix_safety.h).
#include "shavix_safety.h"

#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <string>

namespace {

wchar_t g_dir[MAX_PATH] = L"";
bool g_dir_ready = false;

void EnsureDir() {
  if (g_dir_ready) return;
  g_dir_ready = true;
  wchar_t base[MAX_PATH] = L"";
  DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", base, MAX_PATH);
  if (n == 0 || n >= MAX_PATH) {
    n = GetTempPathW(MAX_PATH, base);
    if (n == 0 || n >= MAX_PATH) {
      g_dir[0] = 0;
      return;
    }
  }
  swprintf_s(g_dir, MAX_PATH, L"%s\\Shavix", base);
  CreateDirectoryW(g_dir, nullptr);
}

void WriteText(const wchar_t* file, const char* text, bool truncate) {
  EnsureDir();
  if (g_dir[0] == 0) return;
  std::wstring path = g_dir;
  path += L"\\";
  path += file;
  HANDLE h = CreateFileW(path.c_str(), truncate ? GENERIC_WRITE : FILE_APPEND_DATA,
                         FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                         truncate ? CREATE_ALWAYS : OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return;
  DWORD written = 0;
  if (text != nullptr && text[0] != 0) {
    WriteFile(h, text, static_cast<DWORD>(strlen(text)), &written, nullptr);
  }
  CloseHandle(h);
}

void ShowError(const char* detail) {
  wchar_t wdetail[1024] = L"";
  MultiByteToWideChar(CP_ACP, 0, detail, -1, wdetail, 1024);
  EnsureDir();
  wchar_t msg[2600];
  swprintf_s(msg, 2600,
             L"Shavix stopped unexpectedly.\n"
             L"برنامه Shavix به‌طور غیرمنتظره متوقف شد.\n\n"
             L"%s\n\n"
             L"Log folder / پوشه گزارش:\n%s\n\n"
             L"Please send a screenshot of this message together with the files in the log folder.\n"
             L"لطفاً از این پیام عکس بگیرید و همراه فایل‌های پوشه گزارش ارسال کنید.",
             wdetail, g_dir);
  MessageBoxW(nullptr, msg, L"Shavix", MB_OK | MB_ICONERROR | MB_TOPMOST);
}

LONG WINAPI OnUnhandledException(EXCEPTION_POINTERS* ep) {
  static volatile LONG once = 0;
  if (InterlockedExchange(&once, 1) != 0) return EXCEPTION_CONTINUE_SEARCH;
  DWORD code = 0;
  void* addr = nullptr;
  if (ep != nullptr && ep->ExceptionRecord != nullptr) {
    code = ep->ExceptionRecord->ExceptionCode;
    addr = ep->ExceptionRecord->ExceptionAddress;
  }
  char mod[MAX_PATH] = "?";
  HMODULE hm = nullptr;
  if (addr != nullptr &&
      GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                         static_cast<LPCSTR>(addr), &hm) &&
      hm != nullptr) {
    GetModuleFileNameA(hm, mod, MAX_PATH);
  }
  const char* base = strrchr(mod, '\\');
  base = base != nullptr ? base + 1 : mod;
  unsigned long long offset = hm != nullptr ? static_cast<unsigned long long>(
                                                  reinterpret_cast<const char*>(addr) - reinterpret_cast<const char*>(hm))
                                            : 0ULL;
  char msg[512];
  snprintf(msg, sizeof(msg), "CRASH code=0x%08lX module=%s offset=0x%llX", code, base, offset);
  ShavixLog(msg);
  ShowError(msg);
  return EXCEPTION_EXECUTE_HANDLER;
}

void OnTerminate() {
  ShavixLog("std::terminate (unhandled C++ exception)");
  ShowError("Unhandled C++ exception (std::terminate)");
  _exit(3);
}

void OnAbortSignal(int) {
  ShavixLog("abort() called");
  ShowError("abort() was called by a native component");
  _exit(3);
}

int RecordCode(DWORD code, DWORD* out) {
  *out = code;
  return EXCEPTION_EXECUTE_HANDLER;
}

// No C++ objects with destructors in this function: required for __try.
bool CallGuarded(ShavixRegisterFn fn, FlutterDesktopPluginRegistrarRef registrar, DWORD* code) {
  __try {
    fn(registrar);
    return true;
  } __except (RecordCode(GetExceptionCode(), code)) {
    return false;
  }
}

void CALLBACK ShowFallbackProc(HWND hwnd, UINT, UINT_PTR id, DWORD) {
  KillTimer(hwnd, id);
  if (!IsWindowVisible(hwnd)) {
    ShavixLog("first frame is late: showing the window anyway");
    ShowWindow(hwnd, SW_SHOWNORMAL);
  }
}

}  // namespace

void ShavixLog(const char* text) {
  SYSTEMTIME t;
  GetLocalTime(&t);
  char line[1200];
  snprintf(line, sizeof(line), "[%02d:%02d:%02d.%03d] %s\r\n", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds,
           text != nullptr ? text : "");
  WriteText(L"startup.log", line, false);
}

void ShavixInstallCrashHandlers() {
  WriteText(L"startup.log", "", true);
  WriteText(L"plugins_failed.txt", "", true);
  ShavixLog("Shavix native runner started");
  SetUnhandledExceptionFilter(OnUnhandledException);
  std::set_terminate(OnTerminate);
  signal(SIGABRT, OnAbortSignal);
  _set_abort_behavior(0, _WRITE_ABORT_MSG | _CALL_REPORTFAULT);
}

void ShavixReportStartFailure() {
  wchar_t exe[MAX_PATH] = L"";
  GetModuleFileNameW(nullptr, exe, MAX_PATH);
  std::wstring dir = exe;
  size_t slash = dir.find_last_of(L"\\/");
  if (slash != std::wstring::npos) dir = dir.substr(0, slash);
  std::wstring assets = dir + L"\\data\\flutter_assets";
  std::wstring app = dir + L"\\data\\app.so";
  bool has_assets = GetFileAttributesW(assets.c_str()) != INVALID_FILE_ATTRIBUTES;
  bool has_app = GetFileAttributesW(app.c_str()) != INVALID_FILE_ATTRIBUTES;
  if (!has_assets || !has_app) {
    ShavixLog("start failure: data folder missing next to shavix.exe");
    ShowError(
        "The 'data' folder was not found next to shavix.exe.\n"
        "If you opened the portable ZIP, first extract ALL files (Right click > Extract All) and run shavix.exe from the extracted folder.");
  } else {
    ShavixLog("start failure: Flutter engine could not be created");
    ShowError(
        "The Flutter engine could not be started (graphics / antivirus / Smart App Control).\n"
        "Update the graphics driver, allow Shavix in your antivirus and try again.");
  }
}

void ShavixScheduleShowFallback(HWND hwnd) {
  ShavixLog("window created");
  if (hwnd != nullptr) SetTimer(hwnd, 0x5A11, 6000, ShowFallbackProc);
}

bool ShavixTryRegister(const char* name, ShavixRegisterFn fn, FlutterDesktopPluginRegistrarRef registrar) {
  DWORD code = 0;
  const bool ok = CallGuarded(fn, registrar, &code);
  char line[300];
  if (ok) {
    snprintf(line, sizeof(line), "plugin ok: %s", name);
    ShavixLog(line);
  } else {
    snprintf(line, sizeof(line), "%s 0x%08lX\r\n", name, code);
    WriteText(L"plugins_failed.txt", line, false);
    snprintf(line, sizeof(line), "plugin FAILED (app continues without it): %s code=0x%08lX", name, code);
    ShavixLog(line);
  }
  return ok;
}
