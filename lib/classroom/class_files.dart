import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../core/applog.dart';
import '../core/platform.dart';
import 'board.dart';

/// =====================================================================
///  File sharing inside the live class.
///  Files travel over the same MQTT channel as the class, split into
///  48 KB chunks. Late joiners receive the file list and can download any
///  file again (the sender — or the teacher — re-sends missing chunks).
///  Images can be placed on the smart board.
/// =====================================================================

class ClassFile {
  final String id, name, by, byId;
  final int size, n;
  final Map<int, String> parts = {};
  Uint8List? bytes;
  String? savedPath;
  double upload = 1; // sender side progress
  bool requested = false;
  final int at = DateTime.now().millisecondsSinceEpoch;
  ClassFile({required this.id, required this.name, required this.by, required this.byId, required this.size, required this.n});

  bool get complete => bytes != null;
  double get progress => complete ? 1 : parts.length / max(1, n);
  String get ext => name.contains('.') ? name.split('.').last.toLowerCase() : '';
  bool get isImage => const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'].contains(ext);
  bool get isPdf => ext == 'pdf';
  bool get isAudio => const ['mp3', 'm4a', 'wav', 'ogg', 'aac'].contains(ext);
  bool get isDoc => const ['doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'txt', 'rtf'].contains(ext);
}

String fileSizeLabel(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

class ClassFiles extends ChangeNotifier {
  final String myId, myName;
  final bool teacher;

  /// to == null → everybody; otherwise one participant.
  void Function(String? to, Map<String, dynamic> m)? sender;

  /// Is a participant (by id) still in the class?
  bool Function(String id)? isPresent;

  final Map<String, ClassFile> files = {};
  int unseen = 0;
  final Set<String> _sending = {};
  bool _disposed = false;
  Timer? _notifyT;

  static const int chunk = 48 * 1024;
  static const int maxBytes = 15 * 1024 * 1024;

  ClassFiles({required this.myId, required this.myName, required this.teacher});

  List<ClassFile> get list => files.values.toList()..sort((a, b) => b.at.compareTo(a.at));

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Coalesces the many notifications produced while chunks stream in.
  void _soon() {
    if (_notifyT != null) return;
    _notifyT = Timer(const Duration(milliseconds: 150), () {
      _notifyT = null;
      _changed();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _notifyT?.cancel();
    super.dispose();
  }

  void markSeen() {
    if (unseen == 0) return;
    unseen = 0;
    _changed();
  }

  static String _safe(String n) {
    final s = n.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
    return s.isEmpty ? 'file' : (s.length > 120 ? s.substring(s.length - 120) : s);
  }

  /// Shares a file with everybody. Returns the file (sending continues in the
  /// background) or an error text.
  Future<(ClassFile?, String?)> share(String name, Uint8List data) async {
    if (data.isEmpty) return (null, 'فایل خالی است');
    if (data.length > maxBytes) return (null, 'حجم فایل بیشتر از ${maxBytes ~/ (1024 * 1024)} مگابایت است');
    final r = Random();
    final id = 'f${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${r.nextInt(1 << 20).toRadixString(36)}';
    final n = (data.length / chunk).ceil();
    final f = ClassFile(id: id, name: _safe(name), by: myName, byId: myId, size: data.length, n: n)
      ..bytes = data
      ..upload = 0;
    files[id] = f;
    if (f.isImage) await BoardImages.register(id, data);
    _changed();
    _emitMeta(null, f);
    unawaited(_sendChunks(null, f, List<int>.generate(n, (i) => i), track: true));
    return (f, null);
  }

  void _emitMeta(String? to, ClassFile f) =>
      sender?.call(to, {'t': 'fmeta', 'id': f.id, 'fname': f.name, 'size': f.size, 'n': f.n, 'by': f.by, 'byId': f.byId});

  Future<void> _sendChunks(String? to, ClassFile f, List<int> idx, {bool track = false}) async {
    final b = f.bytes;
    if (b == null) return;
    final key = '${f.id}|${to ?? 'all'}';
    if (_sending.contains(key)) return;
    _sending.add(key);
    try {
      var k = 0;
      for (final i in idx) {
        if (_disposed) return;
        final s = i * chunk;
        if (i < 0 || i >= f.n || s >= b.length) continue;
        final e = min(b.length, s + chunk);
        sender?.call(to, {'t': 'fchunk', 'id': f.id, 'i': i, 'd': base64Encode(Uint8List.sublistView(b, s, e))});
        k++;
        if (track) {
          f.upload = k / idx.length;
          _soon();
        }
        await Future.delayed(const Duration(milliseconds: 55));
      }
    } catch (e) {
      AppLog.w('file send: $e');
    } finally {
      _sending.remove(key);
      if (track) {
        f.upload = 1;
        _changed();
      }
    }
  }

  /// Ask whoever holds the file to (re)send the missing chunks to me.
  void request(ClassFile f) {
    if (f.complete) return;
    f.requested = true;
    final miss = [for (var i = 0; i < f.n; i++) if (!f.parts.containsKey(i)) i];
    sender?.call(null, {'t': 'freq', 'id': f.id, 'miss': miss.length == f.n ? null : miss});
    _changed();
  }

  /// Teacher → late joiner: list of available files.
  void sendMetaTo(String to) {
    for (final f in files.values) {
      if (f.complete) _emitMeta(to, f);
    }
  }

  bool _iShouldServe(ClassFile f) {
    if (!f.complete) return false;
    if (f.byId == myId) return true;
    final senderHere = isPresent?.call(f.byId) ?? false;
    return teacher && !senderHere;
  }

  void apply(Map<String, dynamic> d, {required String from, required String fromName}) {
    final id = d['id'];
    if (id is! String) return;
    switch (d['t']) {
      case 'fmeta':
        final size = (d['size'] as num?)?.toInt() ?? 0;
        final n = (d['n'] as num?)?.toInt() ?? 0;
        if (size <= 0 || size > maxBytes || n <= 0 || n > 1000) return;
        if (files.containsKey(id)) return;
        final f = ClassFile(
          id: id,
          name: _safe((d['fname'] as String?) ?? 'file'),
          by: (d['by'] as String?) ?? fromName,
          byId: (d['byId'] as String?) ?? from,
          size: size,
          n: n,
        );
        files[id] = f;
        unseen++;
        // images are needed for the board: fetch them automatically if they don't stream in
        if (f.isImage && size <= 6 * 1024 * 1024) {
          Future.delayed(const Duration(seconds: 3), () {
            if (!f.complete && f.parts.isEmpty && !f.requested) request(f);
          });
        }
        _changed();
        break;
      case 'fchunk':
        final f = files[id];
        if (f == null || f.complete) return;
        final i = (d['i'] as num?)?.toInt() ?? -1;
        final data = d['d'];
        if (i < 0 || i >= f.n || data is! String) return;
        f.parts[i] = data;
        if (f.parts.length == f.n) {
          _assemble(f);
        } else {
          _soon();
        }
        break;
      case 'freq':
        final f = files[id];
        if (f == null || !_iShouldServe(f)) return;
        final miss = (d['miss'] as List?)?.map((e) => (e as num).toInt()).toList() ?? List<int>.generate(f.n, (i) => i);
        _sendChunks(from, f, miss);
        break;
    }
  }

  void _assemble(ClassFile f) {
    try {
      final bb = BytesBuilder(copy: false);
      for (var i = 0; i < f.n; i++) {
        bb.add(base64Decode(f.parts[i]!));
      }
      final bytes = bb.takeBytes();
      f.parts.clear();
      if (bytes.length != f.size) AppLog.w('file ${f.name}: size ${bytes.length} != ${f.size}');
      f.bytes = bytes;
      if (f.isImage) BoardImages.register(f.id, bytes);
    } catch (e) {
      AppLog.w('file assemble: $e');
      f.parts.clear();
    }
    _changed();
  }

  /// Saves a received file to Documents\Shavix\Class files and returns its path.
  Future<String?> save(ClassFile f) async {
    final b = f.bytes;
    if (b == null) return null;
    if (f.savedPath != null) return f.savedPath;
    final file = await Plat.saveBytes('${Plat.stamp()}_${f.name}', b, sub: 'Class files');
    f.savedPath = file.path;
    _changed();
    return file.path;
  }
}
