import 'dart:io';
import 'package:flutter/foundation.dart';

/// Small file logger used to diagnose start-up problems on user machines.
/// Windows: %LOCALAPPDATA%\Shavix\app.log  (the native runner writes
/// startup.log and plugins_failed.txt into the same folder).
class AppLog {
  static File? _file;
  static final List<String> _early = [];
  static List<String> failedPlugins = const [];

  static String get dirPath {
    if (!kIsWeb && Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'] ?? Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
      return '$base${Platform.pathSeparator}Shavix';
    }
    return Directory.systemTemp.path;
  }

  static Future<void> init() async {
    try {
      final d = Directory(dirPath);
      if (!await d.exists()) await d.create(recursive: true);
      final f = File('${d.path}${Platform.pathSeparator}app.log');
      // keep the log small
      if (await f.exists() && await f.length() > 512 * 1024) await f.writeAsString('');
      _file = f;
      w('---- Shavix start ${DateTime.now().toIso8601String()} (${Platform.operatingSystem} ${Platform.operatingSystemVersion}) ----');
      for (final e in _early) {
        _write(e);
      }
      _early.clear();
      final pf = File('${d.path}${Platform.pathSeparator}plugins_failed.txt');
      if (await pf.exists()) {
        failedPlugins = (await pf.readAsLines()).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        if (failedPlugins.isNotEmpty) w('native plugins that failed to load: $failedPlugins');
      }
    } catch (e) {
      debugPrint('log init failed: $e');
    }
  }

  static bool pluginFailed(String cls) => failedPlugins.any((l) => l.startsWith(cls));

  static void _write(String line) {
    try {
      _file?.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  static void w(String msg) {
    final line = '[${DateTime.now().toIso8601String().substring(11, 23)}] $msg';
    debugPrint(line);
    if (_file == null) {
      _early.add(line);
    } else {
      _write(line);
    }
  }
}
