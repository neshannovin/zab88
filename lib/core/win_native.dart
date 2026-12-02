import 'dart:async';
import 'package:flutter/services.dart';
import 'applog.dart';
import 'platform.dart';

/// Bridge to the native Windows audio module compiled into shavix.exe
/// (ci/windows/runner/shavix_audio.cpp, channel "shavix/win_audio").
///
/// It does not depend on any Flutter plugin, so speech, recording and
/// playback keep working even when a plugin DLL is blocked or broken.
class WinNative {
  static const MethodChannel _ch = MethodChannel('shavix/win_audio');
  static bool? _ok;
  static String lastError = '';

  /// True when the native module is present in this build.
  static Future<bool> available() async {
    if (!Plat.isWindows) return false;
    final ok = _ok;
    if (ok != null) return ok;
    try {
      final r = await _ch.invokeMethod<Object>('ping').timeout(const Duration(seconds: 3));
      _ok = r == 'pong';
    } catch (e) {
      _ok = false;
      lastError = '$e';
      AppLog.w('native audio module unavailable: $e');
    }
    return _ok!;
  }

  static Future<Object?> call(String method, [Map<String, Object?>? args]) async {
    if (!await available()) return null;
    try {
      return await _ch.invokeMethod<Object>(method, args);
    } catch (e) {
      lastError = '$e';
      AppLog.w('native $method: $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>> map(String method, [Map<String, Object?>? args]) async {
    final r = await call(method, args);
    if (r is Map) return r.map((k, v) => MapEntry('$k', v));
    return <String, dynamic>{};
  }

  static Future<List<Map<String, dynamic>>> list(String method, [Map<String, Object?>? args]) async {
    final r = await call(method, args);
    if (r is! List) return const [];
    return [
      for (final e in r)
        if (e is Map) e.map((k, v) => MapEntry('$k', v)),
    ];
  }

  // ------------------------------------------------------------ microphone helpers
  /// 'denied' when Windows privacy settings block the microphone, 'ok' otherwise
  /// ('unknown' if it cannot be read).
  static Future<String> micPrivacy() async {
    final m = await map('micPrivacy');
    if (m.isEmpty) return 'unknown';
    final vals = [m['machine'], m['user'], m['desktop']].map((e) => '${e ?? ''}'.toLowerCase());
    if (vals.contains('deny')) return 'denied';
    return 'ok';
  }

  static Future<int> micCount() async {
    final d = await map('devices');
    final ins = d['inputs'];
    return ins is List ? ins.length : -1;
  }

  /// Opens Settings › Privacy › Microphone.
  static Future<void> openMicSettings() => openUri('ms-settings:privacy-microphone');
  static Future<void> openSpeechSettings() => openUri('ms-settings:speech');
  static Future<void> openSoundSettings() => openUri('ms-settings:sound');
  static Future<void> openLanguageSettings() => openUri('ms-settings:regionlanguage');

  static Future<void> openUri(String uri) async {
    final r = await call('openUri', {'uri': uri});
    if (r != true) await Plat.openFolder(uri);
  }

  /// Persian explanation of why the microphone may not work (null = no problem found).
  static Future<String?> micProblem() async {
    if (!await available()) return null;
    final n = await micCount();
    if (n == 0) return 'هیچ میکروفونی به ویندوز وصل نیست (یا درایور آن نصب نیست). میکروفون یا هدست را وصل کن.';
    if (await micPrivacy() == 'denied') {
      return 'ویندوز دسترسی برنامه‌ها به میکروفون را بسته است. در Settings › Privacy & security › Microphone هر سه گزینه «Microphone access»، «Let apps access your microphone» و «Let desktop apps access your microphone» را روشن کن.';
    }
    return null;
  }
}
