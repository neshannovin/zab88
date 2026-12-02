// Shavix Windows runner safety layer.
//  * crash handler: shows the crashing module instead of a silent exit
//  * startup log in %LOCALAPPDATA%\Shavix\startup.log
//  * plugins are delay-loaded and registered one by one inside __try/__except,
//    so a blocked (Smart App Control / antivirus) or broken plugin DLL can no
//    longer stop the whole app from starting
//  * fallback that shows the window even if the first frame is late
#ifndef SHAVIX_SAFETY_H_
#define SHAVIX_SAFETY_H_

#include <windows.h>
#include <flutter/plugin_registry.h>

void ShavixInstallCrashHandlers();
void ShavixLog(const char* text);
void ShavixScheduleShowFallback(HWND hwnd);
void ShavixReportStartFailure();

typedef void (*ShavixRegisterFn)(FlutterDesktopPluginRegistrarRef);
// Returns true when the registration succeeded; failures are logged.
bool ShavixTryRegister(const char* name, ShavixRegisterFn fn, FlutterDesktopPluginRegistrarRef registrar);

// Implemented in the generated safe_plugin_registrant.cpp
void SafeRegisterPlugins(flutter::PluginRegistry* registry);

#endif  // SHAVIX_SAFETY_H_
