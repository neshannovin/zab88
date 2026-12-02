import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'applog.dart';
import 'store.dart';
import 'win_native.dart';

/// Windows text-to-speech with three independent engines, tried in order:
///
///  1. **Native SAPI** inside shavix.exe (ci/windows/runner/shavix_audio.cpp):
///     runs on the platform thread (STA + message loop) and can use every
///     English voice of the PC – classic SAPI voices *and* the modern
///     OneCore voices from Settings › Speech.
///  2. **SAPI via dart:ffi** on a background isolate (only used when the
///     native module is missing, e.g. an old runner).
///  3. **Windows OneCore voices** through a hidden PowerShell process
///     (WinRT SpeechSynthesizer → WAV → SoundPlayer).
///
/// "auto" goes down this list and remembers what works.
class WinTts {
  // ------------------------------------------------------------ public API
  /// auto | native | onecore   ('sapi' from older versions = native)
  static String get engine {
    final v = Store.p.getString('win_tts') ?? 'auto';
    return v == 'sapi' ? 'native' : v;
  }

  static set engine(String v) {
    Store.p.setString('win_tts', v);
    _nativeBad = false;
    _sapiBad = false;
    _suspicious = 0;
  }

  /// Token id of the preferred voice ('' = best English voice automatically).
  static String get voiceId => Store.p.getString('win_voice') ?? '';
  static set voiceId(String v) => Store.p.setString('win_voice', v);

  static String lastInfo = '';
  static String lastEngine = '';
  static bool _nativeBad = false;
  static bool _sapiBad = false;
  static int _suspicious = 0;

  /// Speaks and completes when finished. Returns false if nothing could speak.
  static Future<bool> speak(String text, {double rate = 0.45, bool british = false}) async {
    final t = text.trim();
    if (t.isEmpty) return true;
    final my = ++_token;
    final e = engine;
    if (e != 'onecore' && !(e == 'auto' && _nativeBad)) {
      final r = await _nativeSpeak(t, rate, british, my);
      if (my != _token) return true; // interrupted by a newer call
      if (r == _SapiResult.ok) return true;
      if (r == _SapiResult.missing) {
        // old runner without the native module: SAPI through dart:ffi
        if (!_sapiBad) {
          final r2 = await _sapiSpeak(t, rate, british, my);
          if (my != _token) return true;
          if (r2 == _SapiResult.ok) return true;
          _sapiBad = true;
        }
      } else if (e == 'native') {
        return r == _SapiResult.suspicious;
      } else if (r == _SapiResult.failed) {
        _nativeBad = true;
        AppLog.w('WinTts: native SAPI unusable ($lastInfo) -> OneCore fallback');
      } else {
        // suspicious (finished instantly): retry with OneCore now, switch after 2 times
        if (++_suspicious >= 2) _nativeBad = true;
      }
    }
    return _oneCoreSpeak(t, rate, british, my);
  }

  static void stop() {
    _token++;
    unawaited(WinNative.call('ttsStop'));
    final f = _flag;
    if (f != null) f.value = -1;
    final p = _ps;
    if (p != null) {
      try {
        Process.killPid(p);
      } catch (_) {}
      _ps = null;
    }
  }

  /// English voices installed on this PC (native module only).
  static Future<List<Map<String, dynamic>>> voices() async {
    final l = await WinNative.list('ttsVoices');
    return l.where((v) => v['english'] == true).toList();
  }

  /// Plays a short sentence and returns a human readable report (for the settings page).
  static Future<String> test() async {
    final sw = Stopwatch()..start();
    final ok = await speak('Hello! This is a voice test.', rate: Store.rate, british: Store.accent == 'en-GB');
    return '${ok ? 'OK' : 'FAILED'} • $lastEngine • ${sw.elapsedMilliseconds} ms\n$lastInfo';
  }

  // ------------------------------------------------------------ native module
  static Future<_SapiResult> _nativeSpeak(String text, double rate, bool british, int my) async {
    if (!await WinNative.available()) return _SapiResult.missing;
    final res = await WinNative.map('ttsSpeak', {
      'text': text,
      'rate': ((rate - 0.45) * 20).round().clamp(-10, 10),
      'lang': british ? 0x809 : 0x409,
      'voice': voiceId,
    });
    lastEngine = 'native SAPI';
    if (res.isEmpty) {
      lastInfo = 'native call failed: ${WinNative.lastError}';
      return _SapiResult.failed;
    }
    if (res['ok'] != true) {
      lastInfo = 'native SAPI: ${res['error'] ?? res['hr']}';
      return _SapiResult.failed;
    }
    final sw = Stopwatch()..start();
    final limit = Duration(seconds: 20 + text.length ~/ 4);
    var sawBusy = false;
    while (true) {
      await Future.delayed(const Duration(milliseconds: 50));
      if (my != _token) return _SapiResult.ok; // stopped / replaced
      final b = await WinNative.map('ttsBusy');
      if (b['busy'] == true) {
        sawBusy = true;
      } else {
        break;
      }
      if (sw.elapsed > limit) {
        await WinNative.call('ttsStop');
        break;
      }
    }
    final ms = sw.elapsedMilliseconds;
    lastInfo = 'voice: ${res['voice']} • $ms ms';
    if (!sawBusy && text.length > 3) {
      lastInfo = 'native SAPI finished instantly (no audio output?) • voice: ${res['voice']}';
      return _SapiResult.suspicious;
    }
    _suspicious = 0;
    return _SapiResult.ok;
  }

  static int _token = 0;

  // ------------------------------------------------------------ SAPI (isolate)
  static SendPort? _send;
  static Pointer<Int32>? _flag;
  static final Map<int, Completer<List>> _pending = {};
  static Future<bool>? _starting;

  static Future<bool> _ensureWorker() {
    return _starting ??= () async {
      try {
        _flag = calloc<Int32>();
        final rp = ReceivePort();
        final ready = Completer<SendPort>();
        rp.listen((m) {
          if (m is SendPort) {
            if (!ready.isCompleted) ready.complete(m);
          } else if (m is List && m.isNotEmpty) {
            _pending.remove(m[0])?.complete(m);
          }
        });
        await Isolate.spawn(_sapiWorker, <Object>[rp.sendPort, _flag!.address], debugName: 'shavix-sapi');
        _send = await ready.future.timeout(const Duration(seconds: 8));
        return true;
      } catch (e) {
        lastInfo = 'SAPI worker failed: $e';
        AppLog.w(lastInfo);
        return false;
      }
    }();
  }

  static Future<_SapiResult> _sapiSpeak(String text, double rate, bool british, int my) async {
    lastEngine = 'SAPI (ffi)';
    if (!await _ensureWorker()) return _SapiResult.failed;
    final send = _send!;
    _flag!.value = my;
    final c = Completer<List>();
    _pending[my] = c;
    send.send(<Object>[my, text, ((rate - 0.45) * 20).round().clamp(-10, 10), british ? 1 : 0]);
    List res;
    try {
      res = await c.future.timeout(Duration(seconds: 15 + text.length ~/ 5));
    } catch (_) {
      _pending.remove(my);
      lastInfo = 'SAPI timeout';
      return _SapiResult.failed;
    }
    // [id, status, info, elapsedMs]  status: 0 ok, 1 interrupted, 2 failed
    final status = res[1] as int;
    lastInfo = 'SAPI: ${res[2]}';
    if (status == 2) {
      AppLog.w('WinTts $lastInfo');
      return _SapiResult.failed;
    }
    if (status == 1) return _SapiResult.ok;
    final ms = res[3] as int;
    // A real utterance takes a while; "finished" in a few ms = nothing was played.
    if (ms < 120 && text.length > 2) {
      lastInfo = 'SAPI finished in $ms ms (no audible output)';
      return _SapiResult.failed;
    }
    return _SapiResult.ok;
  }

  // ------------------------------------------------------------ OneCore (PowerShell, no console window)
  static int? _ps;

  static const _psScript = r'''
$ErrorActionPreference = 'Stop'
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
  $s = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
  $all = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
  $v = $all | Where-Object { $_.Language -eq $env:SHX_LANG } | Select-Object -First 1
  if (-not $v) { $v = $all | Where-Object { $_.Language -like 'en*' } | Select-Object -First 1 }
  if ($v) { $s.Voice = $v }
  $s.Options.SpeakingRate = [double]$env:SHX_RATE
  $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  $task = $asTask.MakeGenericMethod([Windows.Media.SpeechSynthesis.SpeechSynthesisStream]).Invoke($null, @($s.SynthesizeTextToStreamAsync($env:SHX_TEXT)))
  $null = $task.Wait(20000)
  $stream = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($task.Result)
  $ms = New-Object System.IO.MemoryStream
  $stream.CopyTo($ms)
  $ms.Position = 0
  $p = New-Object System.Media.SoundPlayer($ms)
  $p.PlaySync()
  Set-Content -Path $env:SHX_DONE -Value ('ok ' + $(if ($v) { $v.DisplayName } else { 'default' }))
} catch {
  Set-Content -Path $env:SHX_DONE -Value ('error ' + $_.Exception.Message)
}
''';

  /// PowerShell -EncodedCommand expects base64 of UTF-16LE text (no quoting problems).
  static final String _encoded = base64Encode([
    for (final u in _psScript.codeUnits) ...[u & 0xFF, u >> 8],
  ]);

  static Future<bool> _oneCoreSpeak(String text, double rate, bool british, int my) async {
    lastEngine = 'OneCore (PowerShell)';
    final dir = Directory.systemTemp.path;
    final done = File('$dir${Platform.pathSeparator}shavix_tts_$my.txt');
    try {
      if (await done.exists()) await done.delete();
      // DETACHED_PROCESS: PowerShell gets no console at all, so no window flashes.
      final p = await Process.start(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-EncodedCommand', _encoded],
        environment: {
          'SHX_TEXT': text,
          'SHX_LANG': british ? 'en-GB' : 'en-US',
          'SHX_RATE': (rate / 0.45).clamp(0.5, 2.0).toStringAsFixed(2),
          'SHX_DONE': done.path,
        },
        mode: ProcessStartMode.detached,
      );
      _ps = p.pid;
      final deadline = DateTime.now().add(Duration(seconds: 25 + text.length ~/ 5));
      while (DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(milliseconds: 120));
        if (my != _token) return true; // stopped (process already killed)
        if (await done.exists()) {
          var r = (await done.readAsString()).trim();
          if (r.isEmpty) {
            await Future.delayed(const Duration(milliseconds: 150));
            r = (await done.readAsString()).trim();
          }
          lastInfo = 'OneCore: $r';
          try {
            await done.delete();
          } catch (_) {}
          if (r.startsWith('error')) AppLog.w('WinTts $lastInfo');
          return r.startsWith('ok');
        }
      }
      lastInfo = 'OneCore timeout';
      return false;
    } catch (e) {
      lastInfo = 'OneCore failed: $e';
      AppLog.w(lastInfo);
      return false;
    } finally {
      if (my == _token) _ps = null;
    }
  }
}

enum _SapiResult { ok, failed, suspicious, missing }

// =====================================================================
//  SAPI worker isolate. Every COM call happens synchronously inside one
//  message handler, in a multi-threaded apartment.
//  ISpVoice vtable (sapi.h): IUnknown 0-2, ISpNotifySource 3-9,
//  ISpEventSource 10-12, SetOutput 13 … Speak 20, SetRate 28, WaitUntilDone 32.
// =====================================================================
Pointer<Void> _wVoice = nullptr;
String _wInit = '';

Pointer<Uint8> _guid(int d1, int d2, int d3, List<int> d4) {
  final p = calloc<Uint8>(16);
  p.cast<Uint32>().value = d1;
  final w = (p + 4).cast<Uint16>();
  w[0] = d2;
  w[1] = d3;
  for (var i = 0; i < 8; i++) {
    p[8 + i] = d4[i];
  }
  return p;
}

Pointer<Void> _vfn(int index) => _wVoice.cast<Pointer<Pointer<Void>>>().value[index];

String _hex(int hr) => '0x${(hr & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0')}';

bool _wEnsure() {
  final ole = DynamicLibrary.open('ole32.dll');
  final coInit = ole.lookupFunction<Int32 Function(Pointer<Void>, Uint32), int Function(Pointer<Void>, int)>('CoInitializeEx');
  coInit(nullptr, 0x0); // COINIT_MULTITHREADED (S_FALSE when already initialised on this thread)
  if (_wVoice != nullptr) return true;
  final coCreate = ole.lookupFunction<
      Int32 Function(Pointer<Uint8>, Pointer<Void>, Uint32, Pointer<Uint8>, Pointer<Pointer<Void>>),
      int Function(Pointer<Uint8>, Pointer<Void>, int, Pointer<Uint8>, Pointer<Pointer<Void>>)>('CoCreateInstance');
  // CLSID_SpVoice {96749377-3391-11D2-9EE3-00C04F797396}
  final clsid = _guid(0x96749377, 0x3391, 0x11D2, [0x9E, 0xE3, 0x00, 0xC0, 0x4F, 0x79, 0x73, 0x96]);
  // IID_ISpVoice {6C44DF74-72B9-4992-A1EC-EF996E0422D4}
  final iid = _guid(0x6C44DF74, 0x72B9, 0x4992, [0xA1, 0xEC, 0xEF, 0x99, 0x6E, 0x04, 0x22, 0xD4]);
  final out = calloc<Pointer<Void>>();
  final hr = coCreate(clsid, nullptr, 0x1 /* CLSCTX_INPROC_SERVER */, iid, out);
  if (hr == 0) _wVoice = out.value;
  calloc.free(clsid);
  calloc.free(iid);
  calloc.free(out);
  _wInit = 'CoCreateInstance=${_hex(hr)}';
  return _wVoice != nullptr;
}

int _wSpeak(Pointer<Utf16> text, int flags) => _vfn(20)
    .cast<NativeFunction<Int32 Function(Pointer<Void>, Pointer<Utf16>, Uint32, Pointer<Uint32>)>>()
    .asFunction<int Function(Pointer<Void>, Pointer<Utf16>, int, Pointer<Uint32>)>()(_wVoice, text, flags, nullptr);

int _wSetRate(int r) => _vfn(28).cast<NativeFunction<Int32 Function(Pointer<Void>, Int32)>>().asFunction<int Function(Pointer<Void>, int)>()(_wVoice, r);

int _wWait(int ms) => _vfn(32).cast<NativeFunction<Int32 Function(Pointer<Void>, Uint32)>>().asFunction<int Function(Pointer<Void>, int)>()(_wVoice, ms);

String _xml(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

@pragma('vm:entry-point')
void _sapiWorker(List<Object> args) {
  final main = args[0] as SendPort;
  final flag = Pointer<Int32>.fromAddress(args[1] as int);
  final port = ReceivePort();
  main.send(port.sendPort);
  port.listen((dynamic m) {
    final msg = m as List;
    final id = msg[0] as int;
    final sw = Stopwatch()..start();
    Pointer<Utf16> buf = nullptr;
    try {
      if (!_wEnsure()) {
        main.send(<Object>[id, 2, 'no SpVoice ($_wInit)', 0]);
        return;
      }
      if (flag.value != id) {
        main.send(<Object>[id, 1, 'skipped', 0]);
        return;
      }
      const async = 1, purge = 2, xml = 8;
      _wSetRate(msg[2] as int);
      final lang = (msg[3] as int) == 1 ? '809' : '409';
      buf = '<voice optional="Language=$lang">${_xml(msg[1] as String)}</voice>'.toNativeUtf16(allocator: calloc);
      var hr = _wSpeak(buf, async | purge | xml);
      if (hr < 0) {
        calloc.free(buf);
        buf = (msg[1] as String).toNativeUtf16(allocator: calloc);
        hr = _wSpeak(buf, async | purge);
      }
      if (hr < 0) {
        main.send(<Object>[id, 2, 'Speak=${_hex(hr)} ($_wInit)', sw.elapsedMilliseconds]);
        return;
      }
      final limit = 15000 + (msg[1] as String).length * 200;
      var interrupted = false;
      while (true) {
        final w = _wWait(50);
        if (w == 0) break; // S_OK: finished
        if (w < 0) {
          main.send(<Object>[id, 2, 'WaitUntilDone=${_hex(w)}', sw.elapsedMilliseconds]);
          return;
        }
        if (flag.value != id) {
          _wSpeak(nullptr, async | purge);
          interrupted = true;
          break;
        }
        if (sw.elapsedMilliseconds > limit) break;
      }
      main.send(<Object>[id, interrupted ? 1 : 0, 'ok ($_wInit)', sw.elapsedMilliseconds]);
    } catch (e) {
      main.send(<Object>[id, 2, 'exception $e', sw.elapsedMilliseconds]);
    } finally {
      if (buf != nullptr) calloc.free(buf);
    }
  });
}
