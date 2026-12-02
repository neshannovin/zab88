import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'applog.dart';
import 'platform.dart';
import 'store.dart';
import 'win_native.dart';

/// Voice notes: record (AAC, small size for sending) and play back base64 audio.
///
/// Windows: recording uses the `record` plugin (Media Foundation AAC) when it
/// works and automatically falls back to the native recorder of shavix.exe
/// (waveIn → 16 kHz G.711 µ-law WAV, playable on Android and Windows).
/// Playback falls back from audioplayers to native MCI playback.
class VoiceNotes {
  static final AudioRecorder _rec = AudioRecorder();
  static final AudioPlayer player = AudioPlayer();
  static final ValueNotifier<String?> playing = ValueNotifier<String?>(null);
  static bool _init = false;
  static String lastError = '';

  /// Windows: true while the native recorder (not the plugin) is recording.
  static bool _nativeRec = false;
  /// Windows: the plugin failed once -> use the native recorder from now on.
  static bool get _winPluginBad => Store.winRecNative;
  static Timer? _nativePlayPoll;

  /// Windows' AAC encoder needs >= 96 kbps, so notes are kept a bit shorter there.
  static int get maxSeconds => Plat.isWindows ? 60 : 90;
  static final Map<int, int> _durCache = {};

  static void _ensure() {
    if (_init) return;
    _init = true;
    player.onPlayerComplete.listen((_) => playing.value = null);
  }

  static Future<bool> start() async {
    lastError = '';
    if (Plat.isWindows) {
      final problem = await WinNative.micProblem();
      if (problem != null) {
        lastError = problem;
        return false;
      }
      if (_winPluginBad && await WinNative.available()) return await _startNative();
    }
    try {
      if (!await _rec.hasPermission()) {
        lastError = 'اجازه دسترسی به میکروفون داده نشد.';
        if (Plat.isWindows) return await _startNative();
        return false;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}shx_rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
      // Media Foundation (Windows) only accepts 44.1/48 kHz and 96..192 kbps for AAC-LC.
      final cfg = Plat.isWindows
          ? const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 96000, sampleRate: 44100, numChannels: 1)
          : const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 24000, sampleRate: 16000, numChannels: 1);
      if (Plat.isWindows && !await _rec.isEncoderSupported(AudioEncoder.aacLc)) {
        Store.winRecNative = true;
        return await _startNative();
      }
      await _rec.start(cfg, path: path);
      _nativeRec = false;
      return true;
    } catch (e) {
      debugPrint('record error: $e');
      AppLog.w('record plugin start: $e');
      if (Plat.isWindows) {
        Store.winRecNative = true;
        return await _startNative();
      }
      lastError = '$e';
      return false;
    }
  }

  static Future<bool> _startNative() async {
    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}shx_rec_${DateTime.now().millisecondsSinceEpoch}.wav';
      final r = await WinNative.map('recStart', {'path': path, 'rate': 16000, 'format': 'mulaw'});
      if (r['ok'] == true) {
        _nativeRec = true;
        return true;
      }
      final err = '${r['error'] ?? WinNative.lastError}';
      lastError = err == 'no-microphone' ? 'هیچ میکروفونی پیدا نشد. میکروفون یا هدست را وصل کن.' : 'ضبط صدا شروع نشد ($err).';
      AppLog.w('native recorder: $err');
      return false;
    } catch (e) {
      lastError = '$e';
      return false;
    }
  }

  /// Stops recording and returns the base64 audio (or null).
  static Future<String?> stop() async {
    if (_nativeRec) {
      _nativeRec = false;
      final r = await WinNative.map('recStop');
      final path = r['path'];
      if (path is! String || path.isEmpty) return null;
      return _readNote(path, minBytes: 1200);
    }
    try {
      final path = await _rec.stop();
      if (path == null) return null;
      final b64 = await _readNote(path, minBytes: 600);
      if (b64 == null && Plat.isWindows) {
        // The Media Foundation encoder produced nothing: use the native recorder next time.
        Store.winRecNative = true;
        AppLog.w('record plugin produced an empty file -> native recorder from now on');
        lastError = 'ضبط با موتور قبلی ناموفق بود؛ موتور ضبط ویندوز جایگزین شد. لطفاً یک بار دیگر ضبط کن.';
      }
      return b64;
    } catch (e) {
      debugPrint('stop error: $e');
      if (Plat.isWindows) Store.winRecNative = true;
      return null;
    }
  }

  static Future<String?> _readNote(String path, {required int minBytes}) async {
    final f = File(path);
    if (!await f.exists()) return null;
    final bytes = await f.readAsBytes();
    if (bytes.length < minBytes) return null;
    return base64Encode(bytes);
  }

  static Future<void> cancel() async {
    if (_nativeRec) {
      _nativeRec = false;
      await WinNative.call('recStop');
      return;
    }
    try {
      await _rec.stop();
    } catch (_) {}
  }

  static bool _isWav(List<int> b) => b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46;

  /// Plays base64 audio; [key] identifies the note (for the playing indicator / cache).
  static Future<void> play(String b64, String key) async {
    try {
      _ensure();
      if (playing.value == key) {
        await stopPlay();
        return;
      }
      final bytes = base64Decode(b64);
      final wav = _isWav(bytes);
      final dir = await getTemporaryDirectory();
      final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      final f = File('${dir.path}${Platform.pathSeparator}shx_vn_$safe.${wav ? 'wav' : 'm4a'}');
      if (!await f.exists()) await f.writeAsBytes(bytes, flush: true);
      await stopPlay();
      playing.value = key;
      if (Plat.isWindows && (wav || Store.winPlayNative)) {
        if (await _playNative(f.path, key, approxSeconds(b64))) return;
      }
      try {
        await player.play(DeviceFileSource(f.path));
      } catch (e) {
        AppLog.w('audioplayers: $e');
        if (Plat.isWindows && await _playNative(f.path, key, approxSeconds(b64))) {
          Store.winPlayNative = true;
          return;
        }
        rethrow;
      }
    } catch (e) {
      debugPrint('play error: $e');
      playing.value = null;
    }
  }

  static Future<bool> _playNative(String path, String key, int secs) async {
    final r = await WinNative.map('playStart', {'path': path});
    if (r['ok'] != true) {
      AppLog.w('native play failed: ${r['error'] ?? WinNative.lastError}');
      return false;
    }
    final mci = r['engine'] == 'mci';
    final until = DateTime.now().add(Duration(seconds: secs + 2));
    _nativePlayPoll?.cancel();
    _nativePlayPoll = Timer.periodic(const Duration(milliseconds: 300), (t) async {
      if (playing.value != key) {
        t.cancel();
        return;
      }
      final busy = mci ? await WinNative.call('playBusy') == true : DateTime.now().isBefore(until);
      if (!busy && playing.value == key) {
        t.cancel();
        playing.value = null;
      }
    });
    return true;
  }

  static Future<void> stopPlay() async {
    _nativePlayPoll?.cancel();
    if (Plat.isWindows) await WinNative.call('playStop');
    try {
      await player.stop();
    } catch (_) {}
    playing.value = null;
  }

  /// Duration (seconds) of a note: read from the MP4 'mvhd' header when possible
  /// (works for notes recorded on Android *and* Windows), otherwise estimated.
  static int approxSeconds(String b64) {
    final key = Object.hash(b64.length, b64.hashCode);
    final c = _durCache[key];
    if (c != null) return c;
    var secs = ((b64.length * 3 / 4) / 3000).round();
    try {
      final b = base64Decode(b64);
      if (_isWav(b) && b.length > 44) {
        final byteRate = b[28] | (b[29] << 8) | (b[30] << 16) | (b[31] << 24);
        if (byteRate > 0) {
          final r = ((b.length - 44) / byteRate).round().clamp(1, 600);
          _durCache[key] = r;
          return r;
        }
      }
      for (var i = 0; i + 40 < b.length; i++) {
        if (b[i] == 0x6d && b[i + 1] == 0x76 && b[i + 2] == 0x68 && b[i + 3] == 0x64) {
          final v = b[i + 4];
          int u32(int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
          int ts, dur;
          if (v == 1) {
            ts = u32(i + 8 + 16);
            dur = u32(i + 8 + 20) * 4294967296 + u32(i + 8 + 24);
          } else {
            ts = u32(i + 8 + 8);
            dur = u32(i + 8 + 12);
          }
          if (ts > 0 && dur > 0) secs = (dur / ts).round();
          break;
        }
      }
    } catch (_) {}
    final r = secs.clamp(1, 600);
    _durCache[key] = r;
    return r;
  }
}
