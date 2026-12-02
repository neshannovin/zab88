import 'dart:async';
import 'package:flutter/foundation.dart';
import 'applog.dart';
import 'store.dart';
import 'win_native.dart';

/// Offline English speech recognition on Windows through the SAPI in-process
/// recognizer of the native module (no internet, no Microsoft account and no
/// "online speech recognition" privacy switch needed).
///
/// The native side only reports events (hypothesis / recognition / sound /
/// silence / level); timing (listenFor, pauseFor) is handled here so that it
/// behaves like the speech_to_text plugin used on Android.
class WinStt {
  /// auto | sapi | winrt
  static String get engine => Store.p.getString('win_stt') ?? 'auto';
  static set engine(String v) {
    Store.p.setString('win_stt', v);
    _info = null;
  }

  static final ValueNotifier<int> level = ValueNotifier<int>(0);
  static String lastError = '';
  static String engineName = '';
  static bool get active => _active;

  static Map<String, dynamic>? _info;
  static bool _active = false;
  static bool _polling = false;
  static Timer? _timer;
  static void Function(String words, bool isFinal)? _onResult;
  static ValueNotifier<bool>? _listening;
  static String _committed = '';
  static String _hyp = '';
  static bool _sound = false;
  static DateTime _started = DateTime.now();
  static DateTime _lastAct = DateTime.now();
  static Duration _listenFor = const Duration(seconds: 20);
  static Duration _pauseFor = const Duration(seconds: 3);

  static int get _lang => Store.accent == 'en-GB' ? 0x809 : 0x409;

  /// Recognizer information: {available, name, all:[{name, lang}], mics}.
  static Future<Map<String, dynamic>> info({bool refresh = false}) async {
    if (!refresh && _info != null) return _info!;
    final m = await WinNative.map('sttInfo', {'lang': _lang});
    _info = m;
    return m;
  }

  /// True if an English SAPI recognizer is installed and the module exists.
  static Future<bool> usable() async {
    if (engine == 'winrt') return false;
    final i = await info();
    return i['available'] == true;
  }

  static String get _text {
    final c = _committed.trim();
    final h = _hyp.trim();
    if (c.isEmpty) return h;
    if (h.isEmpty) return c;
    return '$c $h';
  }

  static Future<bool> listen(
    void Function(String words, bool isFinal) onResult, {
    required ValueNotifier<bool> listening,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    await _finish(deliver: false);
    final problem = await WinNative.micProblem();
    if (problem != null) {
      lastError = problem;
      return false;
    }
    final r = await WinNative.map('sttStart', {'lang': _lang});
    if (r['ok'] != true) {
      final code = '${r['error'] ?? WinNative.lastError}';
      lastError = explain(code);
      AppLog.w('WinStt start: $code');
      return false;
    }
    engineName = '${r['engine'] ?? ''}';
    _onResult = onResult;
    _listening = listening;
    _committed = '';
    _hyp = '';
    _sound = false;
    _started = DateTime.now();
    _lastAct = _started;
    _listenFor = listenFor;
    _pauseFor = pauseFor;
    _active = true;
    listening.value = true;
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) => _tick());
    return true;
  }

  static String explain(String code) {
    if (code.startsWith('no-english-recognizer')) {
      return 'موتور تشخیص گفتار انگلیسی روی این ویندوز نصب نیست. در Settings › Time & language › Language & region زبان English (United States) را اضافه کن و در Options آن بسته «Speech recognition» را دانلود کن.';
    }
    if (code.startsWith('no-microphone')) return 'هیچ میکروفونی پیدا نشد. میکروفون یا هدست را وصل کن.';
    if (code.startsWith('microphone-input')) {
      return 'ویندوز اجازه استفاده از میکروفون را نداد. Settings › Privacy & security › Microphone را بررسی کن و میکروفون پیش‌فرض را در Settings › System › Sound انتخاب کن. ($code)';
    }
    return 'تشخیص گفتار ویندوز شروع نشد ($code).';
  }

  static Future<void> _tick() async {
    if (!_active || _polling || _finishing) return;
    _polling = true;
    try {
      await _drain();
      final now = DateTime.now();
      final heard = _text.isNotEmpty;
      if (now.difference(_started) >= _listenFor) {
        await _finish();
      } else if (heard && !_sound && now.difference(_lastAct) >= _pauseFor) {
        await _finish();
      }
    } finally {
      _polling = false;
    }
  }

  static Future<void> _drain() async {
    final r = await WinNative.map('sttPoll');
    final evs = r['events'];
    if (evs is! List) return;
    var changed = false;
    for (final e in evs) {
      if (e is! Map) continue;
      final t = e['t'];
      final text = '${e['text'] ?? ''}'.trim();
      switch (t) {
        case 'hyp':
          if (text.isNotEmpty) {
            _hyp = text;
            changed = true;
          }
          _lastAct = DateTime.now();
          break;
        case 'rec':
          if (text.isNotEmpty) _committed = '$_committed $text'.trim();
          _hyp = '';
          changed = true;
          _lastAct = DateTime.now();
          break;
        case 'false':
          _hyp = '';
          _lastAct = DateTime.now();
          break;
        case 'sound':
          _sound = true;
          _lastAct = DateTime.now();
          break;
        case 'silence':
          _sound = false;
          _lastAct = DateTime.now();
          break;
        case 'level':
          final v = e['v'];
          if (v is int) level.value = v;
          break;
      }
    }
    if (changed && _active) _onResult?.call(_text, false);
  }

  static bool _finishing = false;

  static Future<void> _finish({bool deliver = true}) async {
    if (!_active || _finishing) return;
    _finishing = true;
    _timer?.cancel();
    _timer = null;
    // Give the recognizer a moment to turn the last hypothesis into a result.
    if (deliver && _hyp.isNotEmpty) {
      for (var i = 0; i < 4 && _hyp.isNotEmpty; i++) {
        await Future.delayed(const Duration(milliseconds: 150));
        await _drain();
      }
    }
    _active = false;
    await WinNative.call('sttStop');
    level.value = 0;
    final text = _text;
    final cb = _onResult;
    _onResult = null;
    final l = _listening;
    _listening = null;
    _finishing = false;
    if (deliver && text.isNotEmpty) cb?.call(text, true);
    l?.value = false;
  }

  /// Stops listening; the text heard so far is delivered as the final result.
  static Future<void> stop() => _finish();

  /// Cancels without delivering a result.
  static Future<void> cancel() => _finish(deliver: false);
}
