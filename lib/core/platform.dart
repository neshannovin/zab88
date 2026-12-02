import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Small helpers that let one code base behave well on Android *and* Windows.
class Plat {
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  static bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Folder used for exported boards, attendance sheets, etc.
  /// Windows: Documents\Shavix   Android: app external files dir.
  static Future<Directory> exportDir() async {
    Directory? base;
    try {
      if (!kIsWeb && Platform.isAndroid) base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}${Platform.pathSeparator}Shavix');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static String stamp() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}';
  }

  static Future<File> saveBytes(String name, List<int> bytes, {String? sub}) async {
    var d = await exportDir();
    if (sub != null) {
      d = Directory('${d.path}${Platform.pathSeparator}$sub');
      if (!await d.exists()) await d.create(recursive: true);
    }
    final f = File('${d.path}${Platform.pathSeparator}$name');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  /// Opens a file with its default program (Windows). Returns false elsewhere.
  static Future<bool> openFile(String path) async {
    if (!isWindows) return false;
    try {
      await Process.run('explorer.exe', [path]);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Opens a folder in Windows Explorer (no-op elsewhere).
  static Future<void> openFolder(String path) async {
    if (!isWindows) return;
    try {
      await Process.run('explorer', [path]);
    } catch (_) {}
  }
}
