import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'applog.dart';
import 'platform.dart';
import 'store.dart';
import 'win_native.dart';
import 'win_stt.dart';
import 'win_tts.dart';

/// Text-to-speech + speech recognition wrapper.
///  • Android: flutter_tts + speech_to_text (Google engines)
///  • Windows: native SAPI module in shavix.exe for speech output and offline
///    speech recognition; speech_to_text (WinRT) and OneCore voices as fallbacks
/// Nothing native is touched at start-up: everything initialises on first use.
class Voice {
  static FlutterTts? _tts;
  static final SpeechToText stt = SpeechToText();
  static bool _ttsReady = false;
  static bool _sttReady = false;
  static bool _sttTried = false;
  static final ValueNotifier<bool> listening = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);
  static String lastError = '';
  static List<String> _locales = const [];

  /// Word-progress callback used by the read-along (karaoke) reader (Android).
  static void Function(int start, int end)? onProgress;

  /// Kept for compatibility: start-up no longer initialises any engine.
  static Future<void> init() async {}

  static Future<FlutterTts?> _engine() async {
    if (Plat.isWindows) return null;
    if (_ttsReady) return _tts;
    _ttsReady = true;
    try {
      final t = FlutterTts();
      _tts = t;
      await t.awaitSpeakCompletion(true);
      await t.setLanguage(Store.accent);
      await t.setSpeechRate(Store.rate);
      await t.setPitch(1.0);
      t.setStartHandler(() => speaking.value = true);
      t.setCompletionHandler(() => speaking.value = false);
      t.setCancelHandler(() => speaking.value = false);
      t.setErrorHandler((dynamic _) => speaking.value = false);
      t.setProgressHandler((String text, int start, int end, String word) {
        final f = onProgress;
        if (f != null) f(start, end);
      });
    } catch (e) {
      AppLog.w('tts init: $e');
    }
    return _tts;
  }

  static Future<void> say(String text, {double? rate}) async {
    final r = rate ?? Store.rate;
    if (Plat.isWindows) {
      speaking.value = true;
      try {
        await WinTts.speak(text, rate: r, british: Store.accent == 'en-GB');
      } catch (e) {
        AppLog.w('say(win): $e');
      }
      speaking.value = false;
      return;
    }
    try {
      final t = await _engine();
      if (t == null) return;
      await t.stop();
      await t.setLanguage(Store.accent);
      await t.setSpeechRate(r);
      await t.speak(text);
    } catch (e) {
      AppLog.w('say: $e');
    }
  }

  static Future<void> stop() async {
    if (Plat.isWindows) {
      WinTts.stop();
      speaking.value = false;
      return;
    }
    try {
      await _tts?.stop();
    } catch (_) {}
    speaking.value = false;
  }

  /// Lets the WinRT recogniser be initialised again (after changing settings).
  static void resetStt() {
    _sttTried = false;
    _sttReady = false;
  }

  static Future<bool> ensureStt() async {
    if (_sttReady) return true;
    if (_sttTried && Plat.isWindows) return false;
    _sttTried = true;
    if (Plat.isWindows && AppLog.pluginFailed('SpeechToTextWindows')) {
      lastError = 'speech plugin unavailable';
      return false;
    }
    try {
      _sttReady = await stt
          .initialize(
            onError: (e) {
              lastError = e.errorMsg;
              listening.value = false;
            },
            onStatus: (s) {
              listening.value = s == 'listening';
            },
          )
          .timeout(const Duration(seconds: 8), onTimeout: () => false);
      if (_sttReady) {
        try {
          _locales = (await stt.locales()).map((l) => l.localeId).toList();
        } catch (_) {}
      }
    } catch (e) {
      lastError = e.toString();
      AppLog.w('stt init: $e');
      _sttReady = false;
    }
    return _sttReady;
  }

  /// Picks the best installed English locale (format differs per platform: en_US / en-US).
  static String _localeId() {
    final want = Store.accent == 'en-GB' ? 'en_gb' : 'en_us';
    String norm(String s) => s.replaceAll('-', '_').toLowerCase();
    for (final l in _locales) {
      if (norm(l) == want) return l;
    }
    for (final l in _locales) {
      if (norm(l).startsWith('en')) return l;
    }
    if (Plat.isWindows) return Store.accent;
    return Store.accent == 'en-GB' ? 'en_GB' : 'en_US';
  }

  /// Which recognizer was used last on Windows ('sapi' / 'winrt').
  static String winEngine = '';

  /// Listen to English speech. [onResult] receives partial and final text.
  static Future<bool> listen(void Function(String words, bool isFinal) onResult,
      {Duration listenFor = const Duration(seconds: 20), Duration pauseFor = const Duration(seconds: 3)}) async {
    if (Plat.isWindows) {
      await stop();
      if (WinStt.active) await WinStt.cancel();
      final eng = WinStt.engine;
      if (eng != 'winrt' && await WinStt.usable()) {
        final ok = await WinStt.listen(onResult, listening: listening, listenFor: listenFor, pauseFor: pauseFor);
        if (ok) {
          winEngine = 'sapi';
          return true;
        }
        lastError = WinStt.lastError;
        if (eng == 'sapi') return false;
      } else if (eng == 'sapi') {
        lastError = WinStt.lastError.isNotEmpty ? WinStt.lastError : 'موتور تشخیص گفتار انگلیسی ویندوز پیدا نشد.';
        return false;
      }
      // WinRT recogniser of the speech_to_text plugin (needs "Online speech recognition").
      final problem = await WinNative.micProblem();
      if (problem != null) {
        lastError = problem;
        return false;
      }
      winEngine = 'winrt';
    }
    final ok = await ensureStt();
    if (!ok) {
      if (Plat.isWindows) {
        final info = await WinStt.info();
        lastError = info['available'] == true
            ? 'تشخیص گفتار ویندوز شروع نشد. از «من › تنظیمات صدا › عیب‌یابی صدا و میکروفون» وضعیت را بررسی کن.'
            : WinStt.explain('no-english-recognizer');
      }
      return false;
    }
    await stop();
    try {
      await stt.listen(
        onResult: (SpeechRecognitionResult r) => onResult(r.recognizedWords, r.finalResult),
        listenFor: listenFor,
        pauseFor: pauseFor,
        localeId: _localeId(),
      );
      listening.value = true;
      return true;
    } catch (e) {
      lastError = e.toString();
      AppLog.w('stt listen: $e');
      return false;
    }
  }

  /// Message shown when listening could not start (Windows: the exact reason).
  static String sttFailText(String fallback) => Plat.isWindows && lastError.isNotEmpty ? lastError : fallback;

  static Future<void> stopListening() async {
    if (WinStt.active) {
      await WinStt.stop();
      listening.value = false;
      return;
    }
    try {
      await stt.stop();
    } catch (_) {}
    listening.value = false;
  }
}
