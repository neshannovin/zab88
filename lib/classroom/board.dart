import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/platform.dart';
import '../core/store.dart';
import '../ui/common.dart';

/// =====================================================================
///  Shavix Smart Board
///  A vector whiteboard that is synced live to every participant of the
///  class (via the same MQTT signalling channel as the video call).
///  All coordinates are normalised (0..1) on a 16:9 canvas so the board
///  looks identical on a phone, a tablet or a 4K Windows monitor.
/// =====================================================================

const double kBoardAspect = 16 / 9;

const List<int> boardColors = <int>[
  0xFF251C30, // ink
  0xFFFF3B4E, // red
  0xFF2F7BFF, // blue
  0xFF12B886, // green
  0xFFFFA92E, // orange
  0xFF8C4DFF, // purple
  0xFFFF4FA0, // pink
  0xFFFFFFFF, // white (chalk)
];

/// stroke widths as a fraction of the board width
const List<double> boardSizes = <double>[0.0018, 0.0034, 0.0062, 0.011];

class BoardTool {
  final String id, label;
  final IconData icon;
  const BoardTool(this.id, this.label, this.icon);
}

const List<BoardTool> boardTools = <BoardTool>[
  BoardTool('pen', 'قلم', Icons.edit_rounded),
  BoardTool('hl', 'هایلایتر', Icons.border_color_rounded),
  BoardTool('eraser', 'پاک‌کن', Icons.auto_fix_normal_rounded),
  BoardTool('line', 'خط', Icons.horizontal_rule_rounded),
  BoardTool('arrow', 'فلش', Icons.arrow_right_alt_rounded),
  BoardTool('rect', 'مستطیل', Icons.crop_square_rounded),
  BoardTool('oval', 'بیضی', Icons.circle_outlined),
  BoardTool('text', 'متن', Icons.text_fields_rounded),
  BoardTool('laser', 'لیزر', Icons.highlight_rounded),
];

class BoardBg {
  final String id, label;
  final IconData icon;
  final bool dark;
  const BoardBg(this.id, this.label, this.icon, {this.dark = false});
}

const List<BoardBg> boardBgs = <BoardBg>[
  BoardBg('white', 'سفید', Icons.crop_din_rounded),
  BoardBg('ruled', 'خط‌دار انگلیسی (۴ خط)', Icons.format_line_spacing_rounded),
  BoardBg('grid', 'شطرنجی', Icons.grid_4x4_rounded),
  BoardBg('dots', 'نقطه‌ای', Icons.more_horiz_rounded),
  BoardBg('chalk', 'تخته‌سیاه سبز', Icons.dashboard_rounded, dark: true),
  BoardBg('dark', 'تیره', Icons.dark_mode_rounded, dark: true),
];

bool bgIsDark(String id) => boardBgs.any((b) => b.id == id && b.dark);

class BoardTemplate {
  final String id, label, desc;
  final IconData icon;
  const BoardTemplate(this.id, this.label, this.desc, this.icon);
}

const List<BoardTemplate> boardTemplates = <BoardTemplate>[
  BoardTemplate('timeline', 'خط زمان زمان‌ها', 'گذشته / حال / آینده برای تدریس گرامر', Icons.timeline_rounded),
  BoardTemplate('venn', 'نمودار ون', 'مقایسه دو مفهوم (مثلاً Present Perfect و Past Simple)', Icons.bubble_chart_rounded),
  BoardTemplate('tchart', 'جدول T', 'دو ستونی: Countable / Uncountable و ...', Icons.view_column_rounded),
  BoardTemplate('table', 'جدول صرف فعل', 'جدول ۳×۴ برای صرف فعل یا واژگان', Icons.table_chart_rounded),
  BoardTemplate('mindmap', 'نقشه ذهنی', 'یک موضوع مرکزی و چهار شاخه واژگان', Icons.hub_rounded),
  BoardTemplate('sentence', 'ساختار جمله', 'Subject + Verb + Object + ...', Icons.segment_rounded),
];

// ---------------------------------------------------------------------------
// Images placed on the board (decoded once, shared by every board instance)
// ---------------------------------------------------------------------------
class BoardImages {
  static final Map<String, ui.Image> _img = {};
  static final Set<String> _loading = {};
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static ui.Image? get(String id) => _img[id];

  static Future<ui.Image?> register(String id, Uint8List bytes) async {
    final have = _img[id];
    if (have != null) return have;
    if (_loading.contains(id)) return null;
    _loading.add(id);
    try {
      final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
      final desc = await ui.ImageDescriptor.encoded(buf);
      final big = desc.width > 2400;
      final codec = await desc.instantiateCodec(targetWidth: big ? 2400 : null);
      final fr = await codec.getNextFrame();
      _img[id] = fr.image;
      tick.value++;
      return fr.image;
    } catch (_) {
      return null;
    } finally {
      _loading.remove(id);
    }
  }
}

// ---------------------------------------------------------------------------
// Data
// ---------------------------------------------------------------------------
List<int> _encodePts(List<Offset> pts) {
  final out = <int>[];
  for (final o in pts) {
    out
      ..add((o.dx * 10000).round())
      ..add((o.dy * 10000).round());
  }
  return out;
}

List<Offset> _decodePts(dynamic l) {
  final out = <Offset>[];
  if (l is! List) return out;
  for (var i = 0; i + 1 < l.length; i += 2) {
    final a = l[i], b = l[i + 1];
    if (a is num && b is num) out.add(Offset(a / 10000, b / 10000));
  }
  return out;
}

String _sid() {
  final r = Random();
  return 's${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${r.nextInt(1 << 20).toRadixString(36)}';
}

class Stroke {
  final String id;
  final String k; // pen, hl, line, arrow, rect, oval, text
  final int c;
  final double w;
  final List<Offset> p;
  final String? x;
  final String by;
  Stroke({required this.id, required this.k, required this.c, required this.w, required this.p, this.x, this.by = ''});

  Map<String, dynamic> toJson() => {'id': id, 'k': k, 'c': c, 'w': w, 'p': _encodePts(p), if (x != null) 'x': x, 'b': by};

  static Stroke? fromJson(dynamic j) {
    if (j is! Map) return null;
    try {
      final id = j['id'];
      final k = j['k'];
      if (id is! String || k is! String) return null;
      return Stroke(
        id: id,
        k: k,
        c: (j['c'] as num?)?.toInt() ?? boardColors.first,
        w: (j['w'] as num?)?.toDouble() ?? boardSizes[1],
        p: _decodePts(j['p']),
        x: j['x'] as String?,
        by: (j['b'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

class BoardPage {
  final List<Stroke> strokes;
  String bg;
  BoardPage({List<Stroke>? strokes, this.bg = 'white'}) : strokes = strokes ?? <Stroke>[];

  Map<String, dynamic> toJson() => {'bg': bg, 's': [for (final s in strokes) s.toJson()]};

  static BoardPage fromJson(dynamic j) {
    if (j is! Map) return BoardPage();
    final list = <Stroke>[];
    final raw = j['s'];
    if (raw is List) {
      for (final e in raw) {
        final s = Stroke.fromJson(e);
        if (s != null) list.add(s);
      }
    }
    return BoardPage(strokes: list, bg: (j['bg'] as String?) ?? 'white');
  }
}

class _LiveStroke {
  final int pg;
  final Stroke s;
  _LiveStroke(this.pg, this.s);
}

class BoardLaser {
  final Offset pos;
  final int at;
  final String name;
  BoardLaser(this.pos, this.at, this.name);
}

class _UndoItem {
  final bool added; // true: I added these strokes; false: I erased them
  final int pg;
  final List<Stroke> strokes;
  _UndoItem(this.added, this.pg, this.strokes);
}

// ---------------------------------------------------------------------------
// Board model
// ---------------------------------------------------------------------------
class Board extends ChangeNotifier {
  final String myId;
  final String myName;
  final bool teacher;
  final bool live;

  /// Sends a message to every participant (set by the class session).
  void Function(Map<String, dynamic> m)? sender;

  final List<BoardPage> pages = [BoardPage()];
  int page = 0;
  String tool = 'pen';
  int color = boardColors.first;
  int sizeIdx = 1;
  bool allowAll = false;
  final Set<String> allowed = {};
  bool follow = true;

  Stroke? current;
  final Map<String, _LiveStroke> _remote = {};
  final Map<String, BoardLaser> lasers = {};
  final List<_UndoItem> _undo = [], _redo = [];
  int _sentIdx = 0;
  Timer? _flushTimer;
  int _lastLaserSend = 0;
  bool _disposed = false;

  Board({required this.myId, this.myName = '', this.teacher = true, this.live = false, this.sender});

  BoardPage get cur => pages[page.clamp(0, pages.length - 1)];
  bool get canDraw => !live || teacher || allowAll || allowed.contains(myId);
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  Iterable<Stroke> get remoteLive => _remote.values.where((l) => l.pg == page).map((l) => l.s);
  double get strokeW => boardSizes[sizeIdx.clamp(0, boardSizes.length - 1)];

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    super.dispose();
  }

  void _emit(Map<String, dynamic> m) {
    final s = sender;
    if (live && s != null) s({'t': 'wb', ...m});
  }

  void setTool(String t) {
    tool = t;
    _changed();
  }

  void setColor(int c) {
    color = c;
    if (tool == 'eraser' || tool == 'laser') tool = 'pen';
    _changed();
  }

  void toggleFollow() {
    follow = !follow;
    _changed();
  }

  void setSize(int i) {
    sizeIdx = i;
    _changed();
  }

  // ------------------------------------------------------------ drawing
  void down(Offset n) {
    if (!canDraw) return;
    _redo.clear();
    switch (tool) {
      case 'laser':
        _laser(n);
        return;
      case 'eraser':
        _eraseAt(n);
        return;
      case 'text':
        return; // handled by the canvas (needs a dialog)
    }
    final isShape = tool != 'pen' && tool != 'hl';
    current = Stroke(
      id: _sid(),
      k: tool,
      c: color,
      w: tool == 'hl' ? strokeW * 4.2 : strokeW,
      p: isShape ? [n, n] : [n],
      by: myId,
    );
    _sentIdx = 0;
    if (live) {
      _flushTimer?.cancel();
      _flushTimer = Timer.periodic(const Duration(milliseconds: 70), (_) => _flush());
    }
    _changed();
  }

  void move(Offset n) {
    if (!canDraw) return;
    if (tool == 'laser') {
      _laser(n);
      return;
    }
    if (tool == 'eraser') {
      _eraseAt(n);
      return;
    }
    final c = current;
    if (c == null) return;
    if (c.k == 'pen' || c.k == 'hl') {
      final last = c.p.last;
      if ((last - n).distance < 0.0012) return;
      c.p.add(n);
    } else {
      if (c.p.length < 2) {
        c.p.add(n);
      } else {
        c.p[1] = n;
      }
    }
    _changed();
  }

  void up() {
    if (tool == 'laser') {
      lasers.remove(myId);
      _emit({'op': 'laseroff'});
      _changed();
      return;
    }
    _flushTimer?.cancel();
    final c = current;
    current = null;
    if (c == null) {
      _changed();
      return;
    }
    if (c.p.length == 1) c.p.add(c.p.first + const Offset(0.0004, 0.0004));
    if (c.k != 'pen' && c.k != 'hl' && (c.p.first - c.p.last).distance < 0.004) {
      _emit({'op': 'cancel', 'id': c.id});
      _changed();
      return;
    }
    cur.strokes.add(c);
    _undo.add(_UndoItem(true, page, [c]));
    _emit({'op': 'add', 'pg': page, 's': c.toJson()});
    _changed();
  }

  void _flush() {
    final c = current;
    if (c == null) return;
    if (c.k == 'pen' || c.k == 'hl') {
      if (_sentIdx >= c.p.length) return;
      final pts = c.p.sublist(_sentIdx);
      _emit({'op': 'pts', 'pg': page, 'id': c.id, 'k': c.k, 'c': c.c, 'w': c.w, 'p': _encodePts(pts), 'rep': false});
      _sentIdx = c.p.length;
    } else {
      _emit({'op': 'pts', 'pg': page, 'id': c.id, 'k': c.k, 'c': c.c, 'w': c.w, 'p': _encodePts(c.p), 'rep': true});
    }
  }

  void _laser(Offset n) {
    lasers[myId] = BoardLaser(n, DateTime.now().millisecondsSinceEpoch, myName);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastLaserSend > 45) {
      _lastLaserSend = now;
      _emit({'op': 'laser', 'p': _encodePts([n])});
    }
    _changed();
  }

  void addText(Offset n, String text, {double? size}) {
    final t = text.trim();
    if (t.isEmpty || !canDraw) return;
    final s = Stroke(id: _sid(), k: 'text', c: color, w: size ?? (0.018 + sizeIdx * 0.009), p: [n], x: t, by: myId);
    cur.strokes.add(s);
    _undo.add(_UndoItem(true, page, [s]));
    _redo.clear();
    _emit({'op': 'add', 'pg': page, 's': s.toJson()});
    _changed();
  }

  /// Places an image (shared file [fileId]) in the middle of the page, under the ink.
  void addImage(String fileId, double imgAspect) {
    if (!canDraw) return;
    var w = 0.62;
    var h = w * kBoardAspect / max(0.05, imgAspect);
    if (h > 0.86) {
      h = 0.86;
      w = h * imgAspect / kBoardAspect;
    }
    final x0 = (1 - w) / 2, y0 = (1 - h) / 2;
    final st = Stroke(id: _sid(), k: 'img', c: 0, w: 0, p: [Offset(x0, y0), Offset(x0 + w, y0 + h)], x: fileId, by: myId);
    cur.strokes.insert(0, st);
    _undo.add(_UndoItem(true, page, [st]));
    _redo.clear();
    _emit({'op': 'add', 'pg': page, 's': st.toJson()});
    _changed();
  }

  void _eraseAt(Offset n) {
    final removed = <Stroke>[];
    final list = cur.strokes;
    for (var i = list.length - 1; i >= 0; i--) {
      final s = list[i];
      if (live && !teacher && s.by != myId) continue;
      if (hitStroke(s, n, 0.012)) removed.add(list.removeAt(i));
    }
    if (removed.isEmpty) return;
    _undo.add(_UndoItem(false, page, removed));
    _emit({'op': 'del', 'pg': page, 'ids': [for (final s in removed) s.id]});
    _changed();
  }

  void undo() {
    if (_undo.isEmpty) return;
    final u = _undo.removeLast();
    _applyUndo(u, reverse: true);
    _redo.add(u);
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    final u = _redo.removeLast();
    _applyUndo(u, reverse: false);
    _undo.add(u);
    _changed();
  }

  void _applyUndo(_UndoItem u, {required bool reverse}) {
    if (u.pg >= pages.length) return;
    final pg = pages[u.pg];
    final remove = u.added == reverse; // undo of "add" removes, redo of "erase" removes
    if (remove) {
      final ids = u.strokes.map((s) => s.id).toSet();
      pg.strokes.removeWhere((s) => ids.contains(s.id));
      _emit({'op': 'del', 'pg': u.pg, 'ids': ids.toList()});
    } else {
      for (final s in u.strokes) {
        if (!pg.strokes.any((e) => e.id == s.id)) pg.strokes.add(s);
        _emit({'op': 'add', 'pg': u.pg, 's': s.toJson()});
      }
    }
  }

  // ------------------------------------------------------------ pages (teacher / offline)
  bool get canManage => !live || teacher;

  void goPage(int i) {
    if (i < 0 || i >= pages.length) return;
    page = i;
    if (canManage) _emit({'op': 'page', 'pg': page, 'n': pages.length});
    _changed();
  }

  void addPage() {
    if (!canManage) return;
    pages.insert(page + 1, BoardPage(bg: cur.bg));
    page = page + 1;
    _emit({'op': 'insert', 'pg': page, 'bg': cur.bg});
    _changed();
  }

  void deletePage() {
    if (!canManage) return;
    if (pages.length == 1) {
      clearPage();
      return;
    }
    final at = page;
    pages.removeAt(at);
    page = page.clamp(0, pages.length - 1);
    _undo.clear();
    _redo.clear();
    _emit({'op': 'delpage', 'pg': at, 'cur': page});
    _changed();
  }

  void clearPage() {
    if (!canManage) return;
    if (cur.strokes.isNotEmpty) _undo.add(_UndoItem(false, page, List.of(cur.strokes)));
    cur.strokes.clear();
    _emit({'op': 'clear', 'pg': page});
    _changed();
  }

  void setBg(String bg) {
    if (!canManage) return;
    cur.bg = bg;
    final dark = bgIsDark(bg);
    if (dark && color == boardColors.first) color = 0xFFFFFFFF;
    if (!dark && color == 0xFFFFFFFF) color = boardColors.first;
    _emit({'op': 'bg', 'pg': page, 'bg': bg});
    _changed();
  }

  void setPermission({required bool all, Set<String>? ids}) {
    allowAll = all;
    if (ids != null) {
      allowed
        ..clear()
        ..addAll(ids);
    }
    _emit({'op': 'perm', 'all': allowAll, 'ids': allowed.toList()});
    _changed();
  }

  void togglePersonAllowed(String id) {
    if (allowed.contains(id)) {
      allowed.remove(id);
    } else {
      allowed.add(id);
    }
    setPermission(all: allowAll);
  }

  void insertTemplate(String id) {
    if (!canDraw) return;
    final c = bgIsDark(cur.bg) ? 0xFFFFFFFF : boardColors.first;
    final accent = boardColors[2];
    final w = boardSizes[1];
    final out = <Stroke>[];
    Stroke s(String k, List<Offset> p, {int? color, String? x, double? width}) =>
        Stroke(id: _sid(), k: k, c: color ?? c, w: width ?? w, p: p, x: x, by: myId);
    switch (id) {
      case 'timeline':
        out.add(s('text', [const Offset(0.06, 0.08)], x: 'Tense Timeline', width: 0.04, color: accent));
        out.add(s('arrow', [const Offset(0.06, 0.55), const Offset(0.94, 0.55)], width: boardSizes[2]));
        for (final e in [
          [0.2, 'Past'],
          [0.5, 'Now'],
          [0.8, 'Future'],
        ]) {
          final x = e[0] as double;
          out.add(s('line', [Offset(x, 0.49), Offset(x, 0.61)], width: boardSizes[2]));
          out.add(s('text', [Offset(x - 0.04, 0.65)], x: e[1] as String, width: 0.032, color: accent));
        }
        out.add(s('text', [const Offset(0.13, 0.32)], x: 'yesterday / ago / last ...', width: 0.02));
        out.add(s('text', [const Offset(0.44, 0.32)], x: 'now / today', width: 0.02));
        out.add(s('text', [const Offset(0.71, 0.32)], x: 'tomorrow / next ...', width: 0.02));
        break;
      case 'venn':
        out.add(s('oval', [const Offset(0.16, 0.16), const Offset(0.58, 0.9)], width: boardSizes[2], color: boardColors[2]));
        out.add(s('oval', [const Offset(0.42, 0.16), const Offset(0.84, 0.9)], width: boardSizes[2], color: boardColors[1]));
        out.add(s('text', [const Offset(0.24, 0.06)], x: 'A', width: 0.035, color: boardColors[2]));
        out.add(s('text', [const Offset(0.74, 0.06)], x: 'B', width: 0.035, color: boardColors[1]));
        out.add(s('text', [const Offset(0.46, 0.48)], x: 'Both', width: 0.026));
        break;
      case 'tchart':
        out.add(s('line', [const Offset(0.08, 0.24), const Offset(0.92, 0.24)], width: boardSizes[2]));
        out.add(s('line', [const Offset(0.5, 0.1), const Offset(0.5, 0.92)], width: boardSizes[2]));
        out.add(s('text', [const Offset(0.18, 0.1)], x: 'Countable', width: 0.036, color: boardColors[3]));
        out.add(s('text', [const Offset(0.6, 0.1)], x: 'Uncountable', width: 0.036, color: boardColors[1]));
        break;
      case 'table':
        out.add(s('rect', [const Offset(0.06, 0.1), const Offset(0.94, 0.9)], width: boardSizes[2]));
        for (final x in [0.28, 0.5, 0.72]) {
          out.add(s('line', [Offset(x, 0.1), Offset(x, 0.9)]));
        }
        for (final y in [0.26, 0.42, 0.58, 0.74]) {
          out.add(s('line', [Offset(0.06, y), Offset(0.94, y)]));
        }
        out.add(s('text', [const Offset(0.09, 0.14)], x: 'Subject', width: 0.024, color: accent));
        out.add(s('text', [const Offset(0.31, 0.14)], x: 'Present', width: 0.024, color: accent));
        out.add(s('text', [const Offset(0.53, 0.14)], x: 'Past', width: 0.024, color: accent));
        out.add(s('text', [const Offset(0.75, 0.14)], x: 'Future', width: 0.024, color: accent));
        break;
      case 'mindmap':
        out.add(s('oval', [const Offset(0.38, 0.38), const Offset(0.62, 0.62)], width: boardSizes[2], color: boardColors[5]));
        out.add(s('text', [const Offset(0.44, 0.47)], x: 'Topic', width: 0.03, color: boardColors[5]));
        for (final e in [
          [const Offset(0.1, 0.1), const Offset(0.3, 0.3), const Offset(0.4, 0.43)],
          [const Offset(0.7, 0.1), const Offset(0.9, 0.3), const Offset(0.6, 0.43)],
          [const Offset(0.1, 0.7), const Offset(0.3, 0.9), const Offset(0.4, 0.57)],
          [const Offset(0.7, 0.7), const Offset(0.9, 0.9), const Offset(0.6, 0.57)],
        ]) {
          out.add(s('oval', [e[0], e[1]], color: boardColors[2]));
          final centre = Offset((e[0].dx + e[1].dx) / 2, (e[0].dy + e[1].dy) / 2);
          out.add(s('line', [centre, e[2]], color: boardColors[2]));
        }
        break;
      case 'sentence':
        final labels = ['Subject', 'Verb', 'Object', 'Place', 'Time'];
        final colors = [boardColors[2], boardColors[1], boardColors[3], boardColors[4], boardColors[5]];
        for (var i = 0; i < labels.length; i++) {
          final x0 = 0.04 + i * 0.19;
          out.add(s('rect', [Offset(x0, 0.38), Offset(x0 + 0.17, 0.62)], color: colors[i], width: boardSizes[2]));
          out.add(s('text', [Offset(x0 + 0.02, 0.3)], x: labels[i], width: 0.024, color: colors[i]));
          if (i < labels.length - 1) out.add(s('text', [Offset(x0 + 0.172, 0.46)], x: '+', width: 0.03));
        }
        out.add(s('text', [const Offset(0.04, 0.72)], x: 'I   watched   a movie   at home   last night.', width: 0.03));
        break;
    }
    if (out.isEmpty) return;
    cur.strokes.addAll(out);
    _undo.add(_UndoItem(true, page, out));
    for (final st in out) {
      _emit({'op': 'add', 'pg': page, 's': st.toJson()});
    }
    _changed();
  }

  // ------------------------------------------------------------ serialisation
  Map<String, dynamic> toJson() => {'v': 1, 'pages': [for (final p in pages) p.toJson()]};

  void loadJson(Map<String, dynamic> j, {bool broadcast = true}) {
    final raw = j['pages'];
    final list = <BoardPage>[];
    if (raw is List) {
      for (final p in raw) {
        list.add(BoardPage.fromJson(p));
      }
    }
    if (list.isEmpty) list.add(BoardPage());
    pages
      ..clear()
      ..addAll(list);
    page = 0;
    _undo.clear();
    _redo.clear();
    if (broadcast) sendFull((m) => _emit(m));
    _changed();
  }

  /// Sends every page (one message per page, keeps packets small).
  void sendFull(void Function(Map<String, dynamic> m) to) {
    for (var i = 0; i < pages.length; i++) {
      to({'t': 'wb', 'op': 'pagefull', 'pg': i, 'n': pages.length, 'cur': page, 'data': pages[i].toJson()});
    }
    to({'t': 'wb', 'op': 'perm', 'all': allowAll, 'ids': allowed.toList()});
  }

  // ------------------------------------------------------------ remote
  void _ensurePages(int n) {
    while (pages.length < n) {
      pages.add(BoardPage());
    }
  }

  void apply(Map<String, dynamic> d, {required String from, required String fromName, required bool fromTeacher}) {
    final op = d['op'];
    final pg = (d['pg'] as num?)?.toInt() ?? 0;
    if (pg < 0 || pg > 200) return;
    switch (op) {
      case 'pts':
        final id = d['id'];
        if (id is! String) return;
        final pts = _decodePts(d['p']);
        final l = _remote[id];
        if (l == null) {
          _remote[id] = _LiveStroke(
              pg,
              Stroke(
                id: id,
                k: (d['k'] as String?) ?? 'pen',
                c: (d['c'] as num?)?.toInt() ?? boardColors.first,
                w: (d['w'] as num?)?.toDouble() ?? boardSizes[1],
                p: pts,
                by: from,
              ));
        } else if (d['rep'] == true) {
          l.s.p
            ..clear()
            ..addAll(pts);
        } else {
          l.s.p.addAll(pts);
        }
        break;
      case 'cancel':
        final id = d['id'];
        if (id is String) _remote.remove(id);
        break;
      case 'add':
        final s = Stroke.fromJson(d['s']);
        if (s == null) return;
        _ensurePages(pg + 1);
        _remote.remove(s.id);
        final list = pages[pg].strokes;
        list.removeWhere((e) => e.id == s.id);
        if (s.k == 'img') {
          list.insert(0, s);
        } else {
          list.add(s);
        }
        break;
      case 'del':
        final ids = (d['ids'] as List?)?.whereType<String>().toSet() ?? <String>{};
        if (pg < pages.length) pages[pg].strokes.removeWhere((e) => ids.contains(e.id) && (fromTeacher || e.by == from));
        break;
      case 'laser':
        final p = _decodePts(d['p']);
        if (p.isNotEmpty) lasers[from] = BoardLaser(p.first, DateTime.now().millisecondsSinceEpoch, fromName);
        Future.delayed(const Duration(milliseconds: 1600), _changed);
        break;
      case 'laseroff':
        lasers.remove(from);
        break;
      default:
        if (!fromTeacher) return;
        _applyTeacher(op, d, pg);
    }
    _changed();
  }

  void _applyTeacher(dynamic op, Map<String, dynamic> d, int pg) {
    switch (op) {
      case 'clear':
        if (pg < pages.length) pages[pg].strokes.clear();
        break;
      case 'bg':
        _ensurePages(pg + 1);
        pages[pg].bg = (d['bg'] as String?) ?? 'white';
        break;
      case 'page':
        _ensurePages((d['n'] as num?)?.toInt() ?? pg + 1);
        if (follow) page = pg.clamp(0, pages.length - 1);
        break;
      case 'insert':
        final at = pg.clamp(0, pages.length);
        pages.insert(at, BoardPage(bg: (d['bg'] as String?) ?? 'white'));
        if (follow) page = at;
        break;
      case 'delpage':
        if (pg < pages.length && pages.length > 1) pages.removeAt(pg);
        page = ((d['cur'] as num?)?.toInt() ?? page).clamp(0, pages.length - 1);
        break;
      case 'pagefull':
        final n = (d['n'] as num?)?.toInt() ?? pg + 1;
        _ensurePages(n);
        while (pages.length > n) {
          pages.removeLast();
        }
        if (pg < pages.length) pages[pg] = BoardPage.fromJson(d['data']);
        if (follow) page = ((d['cur'] as num?)?.toInt() ?? page).clamp(0, pages.length - 1);
        break;
      case 'perm':
        allowAll = d['all'] == true;
        allowed
          ..clear()
          ..addAll((d['ids'] as List?)?.whereType<String>() ?? const <String>[]);
        if (!canDraw) current = null;
        break;
    }
  }
}

// ---------------------------------------------------------------------------
// Hit testing
// ---------------------------------------------------------------------------
Offset _wu(Offset p) => Offset(p.dx, p.dy / kBoardAspect); // to "width units"

double _segDist(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
  t = t.clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

bool hitStroke(Stroke s, Offset n, double tol) {
  final p = _wu(n);
  final pts = s.p.map(_wu).toList();
  if (pts.isEmpty) return false;
  final t = tol + s.w / 2;
  switch (s.k) {
    case 'img':
      if (pts.length < 2) return false;
      return Rect.fromPoints(pts[0], pts[1]).contains(p);
    case 'text':
      final o = pts.first;
      final len = (s.x ?? '').length;
      final box = Rect.fromLTWH(o.dx, o.dy, max(0.02, len * s.w * 0.55), s.w * 1.4);
      return box.inflate(tol).contains(p);
    case 'rect':
      if (pts.length < 2) return false;
      final r = Rect.fromPoints(pts[0], pts[1]);
      final c = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft, r.topLeft];
      for (var i = 0; i < 4; i++) {
        if (_segDist(p, c[i], c[i + 1]) < t) return true;
      }
      return false;
    case 'oval':
      if (pts.length < 2) return false;
      final r = Rect.fromPoints(pts[0], pts[1]);
      Offset at(double a) => Offset(r.center.dx + cos(a) * r.width / 2, r.center.dy + sin(a) * r.height / 2);
      for (var i = 0; i < 36; i++) {
        if (_segDist(p, at(i * pi / 18), at((i + 1) * pi / 18)) < t) return true;
      }
      return false;
    default:
      if (pts.length == 1) return (p - pts.first).distance < t;
      for (var i = 0; i + 1 < pts.length; i++) {
        if (_segDist(p, pts[i], pts[i + 1]) < t) return true;
      }
      return false;
  }
}

// ---------------------------------------------------------------------------
// Painting (shared by the live canvas and the PNG exporter)
// ---------------------------------------------------------------------------
final RegExp _rtlChars = RegExp(r'[\u0600-\u06FF]');

void paintBoardBackground(Canvas canvas, Size size, String bg) {
  final rect = Offset.zero & size;
  Color base;
  switch (bg) {
    case 'chalk':
      base = const Color(0xFF1E3B2F);
      break;
    case 'dark':
      base = const Color(0xFF15122B);
      break;
    default:
      base = Colors.white;
  }
  canvas.drawRect(rect, Paint()..color = base);
  final w = size.width, h = size.height;
  switch (bg) {
    case 'grid':
      final g = Paint()
        ..color = const Color(0xFFDCE3F5)
        ..strokeWidth = max(0.6, w / 1600);
      final step = w / 40;
      for (var x = step; x < w; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, h), g);
      }
      for (var y = step; y < h; y += step) {
        canvas.drawLine(Offset(0, y), Offset(w, y), g);
      }
      break;
    case 'dots':
      final d = Paint()..color = const Color(0xFFB9C2DD);
      final step = w / 40;
      for (var x = step; x < w; x += step) {
        for (var y = step; y < h; y += step) {
          canvas.drawCircle(Offset(x, y), max(0.8, w / 900), d);
        }
      }
      break;
    case 'ruled':
      // English handwriting paper: ascender / dashed mid line / baseline / descender
      final rowH = h / 6.2;
      final thin = Paint()
        ..color = const Color(0xFF9DB7F5)
        ..strokeWidth = max(0.7, w / 1500);
      final basePaint = Paint()
        ..color = const Color(0xFFFF7B8A)
        ..strokeWidth = max(1.0, w / 1100);
      final mid = Paint()
        ..color = const Color(0xFFB9C7EE)
        ..strokeWidth = max(0.7, w / 1600);
      for (var r = 0; r < 6; r++) {
        final top = h * 0.05 + r * rowH;
        final lineGap = rowH * 0.24;
        canvas.drawLine(Offset(0, top), Offset(w, top), thin);
        final midY = top + lineGap;
        for (var x = 0.0; x < w; x += w / 90) {
          canvas.drawLine(Offset(x, midY), Offset(x + w / 180, midY), mid);
        }
        canvas.drawLine(Offset(0, top + lineGap * 2), Offset(w, top + lineGap * 2), basePaint);
        canvas.drawLine(Offset(0, top + lineGap * 3), Offset(w, top + lineGap * 3), thin);
      }
      canvas.drawLine(Offset(w * 0.06, 0), Offset(w * 0.06, h), Paint()
        ..color = const Color(0x55FF5C6C)
        ..strokeWidth = max(1.0, w / 1200));
      break;
    case 'chalk':
      final p = Paint()
        ..color = const Color(0x22FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w / 120;
      canvas.drawRect(rect.deflate(w / 240), p);
      break;
  }
}

void paintStroke(Canvas canvas, Size size, Stroke s) {
  if (s.p.isEmpty) return;
  final w = size.width, h = size.height;
  Offset px(Offset o) => Offset(o.dx * w, o.dy * h);
  var color = Color(s.c);
  if (s.k == 'hl') color = color.withAlpha(95);
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1.0, s.w * w)
    ..strokeCap = s.k == 'hl' ? StrokeCap.square : StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  switch (s.k) {
    case 'img':
      if (s.p.length < 2) return;
      final r = Rect.fromPoints(px(s.p[0]), px(s.p[1]));
      final img = BoardImages.get(s.x ?? '');
      if (img == null) {
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(10)), Paint()..color = const Color(0x226C4DFF));
        final tp = TextPainter(
          text: TextSpan(text: '\uD83D\uDDBC  در حال دریافت تصویر...', style: TextStyle(color: const Color(0xFF8E72D6), fontSize: max(10.0, w / 70), fontFamily: 'AppFont')),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: r.width);
        tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
        return;
      }
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), r, Paint()..filterQuality = FilterQuality.medium);
      return;
    case 'text':
      final fs = max(8.0, s.w * w);
      final txt = s.x ?? '';
      final tp = TextPainter(
        text: TextSpan(text: txt, style: TextStyle(color: color, fontSize: fs, fontFamily: 'AppFont', fontWeight: FontWeight.w700, height: 1.25)),
        textDirection: _rtlChars.hasMatch(txt) ? TextDirection.rtl : TextDirection.ltr,
      )..layout(maxWidth: max(40.0, w - px(s.p.first).dx));
      tp.paint(canvas, px(s.p.first));
      return;
    case 'line':
    case 'arrow':
      if (s.p.length < 2) return;
      final a = px(s.p[0]), b = px(s.p[1]);
      canvas.drawLine(a, b, paint);
      if (s.k == 'arrow') {
        final ang = atan2(b.dy - a.dy, b.dx - a.dx);
        final len = max(12.0, paint.strokeWidth * 4.5);
        for (final d in [pi - 0.45, pi + 0.45]) {
          canvas.drawLine(b, b + Offset(cos(ang + d) * len, sin(ang + d) * len), paint);
        }
      }
      return;
    case 'rect':
      if (s.p.length < 2) return;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromPoints(px(s.p[0]), px(s.p[1])), Radius.circular(paint.strokeWidth)), paint);
      return;
    case 'oval':
      if (s.p.length < 2) return;
      canvas.drawOval(Rect.fromPoints(px(s.p[0]), px(s.p[1])), paint);
      return;
  }
  final pts = s.p.map(px).toList();
  if (pts.length == 1) {
    canvas.drawCircle(pts.first, paint.strokeWidth / 2, Paint()..color = color);
    return;
  }
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  if (pts.length == 2) {
    path.lineTo(pts[1].dx, pts[1].dy);
  } else {
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
  }
  canvas.drawPath(path, paint);
}

void paintBoardPage(Canvas canvas, Size size, BoardPage pg, {Iterable<Stroke> extra = const []}) {
  paintBoardBackground(canvas, size, pg.bg);
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  for (final s in pg.strokes) {
    paintStroke(canvas, size, s);
  }
  for (final s in extra) {
    paintStroke(canvas, size, s);
  }
  canvas.restore();
}

class BoardPainter extends CustomPainter {
  final Board b;
  BoardPainter(this.b) : super(repaint: Listenable.merge([b, BoardImages.tick]));

  @override
  void paint(Canvas canvas, Size size) {
    final extra = <Stroke>[...b.remoteLive, if (b.current != null) b.current!];
    paintBoardPage(canvas, size, b.cur, extra: extra);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final e in b.lasers.entries) {
      final age = now - e.value.at;
      if (age > 1500) continue;
      final a = (1 - age / 1500).clamp(0.0, 1.0);
      final c = Offset(e.value.pos.dx * size.width, e.value.pos.dy * size.height);
      final r = max(6.0, size.width / 160);
      canvas.drawCircle(c, r * 2.6, Paint()..color = const Color(0xFFFF2D55).withAlpha((70 * a).round()));
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFF2D55).withAlpha((255 * a).round()));
      canvas.drawCircle(c, r * 0.45, Paint()..color = Colors.white.withAlpha((230 * a).round()));
      if (e.key != b.myId && e.value.name.isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(text: e.value.name, style: TextStyle(color: Colors.white, fontSize: 11, fontFamily: 'AppFont', backgroundColor: const Color(0xCCFF2D55).withAlpha((200 * a).round()))),
          textDirection: TextDirection.rtl,
        )..layout();
        tp.paint(canvas, c + Offset(r * 1.6, -r * 2.4));
      }
    }
  }

  @override
  bool shouldRepaint(covariant BoardPainter old) => true;
}

/// Renders one page off-screen to PNG bytes (used for export).
Future<List<int>?> renderPagePng(BoardPage pg, {int width = 1920}) async {
  final h = (width / kBoardAspect).round();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  paintBoardPage(canvas, Size(width.toDouble(), h.toDouble()), pg);
  final pic = rec.endRecording();
  final img = await pic.toImage(width, h);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd?.buffer.asUint8List();
}

// ---------------------------------------------------------------------------
// Canvas widget
// ---------------------------------------------------------------------------
class BoardCanvas extends StatefulWidget {
  final Board board;
  const BoardCanvas({super.key, required this.board});
  @override
  State<BoardCanvas> createState() => _BoardCanvasState();
}

class _BoardCanvasState extends State<BoardCanvas> {
  Size _size = Size.zero;
  int? _pointer;

  Offset _norm(Offset local) => Offset((local.dx / _size.width).clamp(0.0, 1.0), (local.dy / _size.height).clamp(0.0, 1.0));

  Future<void> _askText(Offset n) async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('نوشتن متن روی تخته'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(hintText: 'English or فارسی ...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('افزودن')),
        ],
      ),
    );
    ctrl.dispose();
    if (res != null) widget.board.addText(n, res);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.board;
    return LayoutBuilder(builder: (context, cons) {
      var w = cons.maxWidth;
      var h = w / kBoardAspect;
      if (cons.maxHeight.isFinite && h > cons.maxHeight) {
        h = cons.maxHeight;
        w = h * kBoardAspect;
      }
      _size = Size(w, h);
      return Center(
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          clipBehavior: Clip.antiAlias,
          child: MouseRegion(
            cursor: b.canDraw ? (b.tool == 'text' ? SystemMouseCursors.text : SystemMouseCursors.precise) : SystemMouseCursors.basic,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryMouseButton) return;
                if (_pointer != null) return;
                if (b.tool == 'text') {
                  if (b.canDraw) _askText(_norm(e.localPosition));
                  return;
                }
                _pointer = e.pointer;
                b.down(_norm(e.localPosition));
              },
              onPointerMove: (e) {
                if (e.pointer != _pointer) return;
                b.move(_norm(e.localPosition));
              },
              onPointerUp: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                b.up();
              },
              onPointerCancel: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                b.up();
              },
              child: CustomPaint(painter: BoardPainter(b), size: Size(w, h)),
            ),
          ),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// Toolbar + full board view
// ---------------------------------------------------------------------------
class BoardView extends StatelessWidget {
  final Board board;

  /// Extra actions rendered at the end of the toolbar (e.g. permissions in a live class).
  final List<Widget> extra;
  final bool dark;
  const BoardView({super.key, required this.board, this.extra = const [], this.dark = false});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final vertical = cons.maxWidth > 760 && cons.maxHeight > 420;
      final bar = AnimatedBuilder(
        animation: board,
        builder: (context, _) => _BoardToolbar(board: board, vertical: vertical, extra: extra, dark: dark),
      );
      final canvas = Padding(padding: const EdgeInsets.all(8), child: BoardCanvas(board: board));
      final banner = AnimatedBuilder(
        animation: board,
        builder: (context, _) => board.canDraw
            ? const SizedBox.shrink()
            : Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(20)),
                child: const Text('\uD83D\uDC41 حالت مشاهده — استاد در حال نوشتن است', style: TextStyle(color: Colors.white, fontSize: 12)),
              ),
      );
      if (vertical) {
        return Row(children: [
          bar,
          Expanded(child: Stack(alignment: Alignment.topCenter, children: [canvas, banner])),
        ]);
      }
      return Column(children: [
        bar,
        Expanded(child: Stack(alignment: Alignment.topCenter, children: [canvas, banner])),
      ]);
    });
  }
}

class _BoardToolbar extends StatelessWidget {
  final Board board;
  final bool vertical;
  final bool dark;
  final List<Widget> extra;
  const _BoardToolbar({required this.board, required this.vertical, required this.extra, required this.dark});

  Widget _btn(BuildContext context, IconData ic, String tip, VoidCallback? onTap, {bool selected = false, Color? color}) {
    final fg = dark ? Colors.white : kInk;
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 40,
          height: 40,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            gradient: selected ? const LinearGradient(colors: kAurora) : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(ic, size: 21, color: onTap == null ? fg.withAlpha(70) : (selected ? Colors.white : (color ?? fg))),
        ),
      ),
    );
  }

  Widget _sep() => vertical
      ? Container(height: 1, width: 30, margin: const EdgeInsets.symmetric(vertical: 6), color: (dark ? Colors.white : kInk).withAlpha(30))
      : Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 6), color: (dark ? Colors.white : kInk).withAlpha(30));

  Future<void> _export(BuildContext context) async {
    try {
      final saved = <String>[];
      final st = Plat.stamp();
      for (var i = 0; i < board.pages.length; i++) {
        final bytes = await renderPagePng(board.pages[i]);
        if (bytes == null) continue;
        final f = await Plat.saveBytes('Shavix_Board_${st}_${i + 1}.png', bytes);
        saved.add(f.path);
      }
      if (!context.mounted) return;
      if (saved.isEmpty) {
        toast(context, 'ذخیره انجام نشد');
        return;
      }
      final dir = File(saved.first).parent.path;
      toast(context, '${saved.length} صفحه به صورت PNG ذخیره شد: $dir');
      await Plat.openFolder(dir);
    } catch (e) {
      if (context.mounted) toast(context, 'خطا در ذخیره: $e');
    }
  }

  void _bgMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
          const Padding(padding: EdgeInsets.all(8), child: Text('زمینه صفحه', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          for (final bg in boardBgs)
            ListTile(
              leading: Icon(bg.icon),
              title: Text(bg.label),
              trailing: board.cur.bg == bg.id ? const Icon(Icons.check_circle_rounded, color: kGood) : null,
              onTap: () {
                board.setBg(bg.id);
                Navigator.pop(c);
              },
            ),
        ]),
      ),
    );
  }

  void _templates(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
          const Padding(padding: EdgeInsets.all(8), child: Text('قالب‌های آموزشی آماده', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          for (final t in boardTemplates)
            ListTile(
              leading: CircleAvatar(backgroundColor: kBrand.withAlpha(30), child: Icon(t.icon, color: kBrand)),
              title: Text(t.label),
              subtitle: Text(t.desc),
              onTap: () {
                board.insertTemplate(t.id);
                Navigator.pop(c);
              },
            ),
        ]),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('پاک کردن صفحه'),
        content: const Text('همه نوشته‌های این صفحه پاک شود؟ (با «برگرداندن» قابل بازگشت است)'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('پاک کن')),
        ],
      ),
    );
    if (ok == true) board.clearPage();
  }

  @override
  Widget build(BuildContext context) {
    final b = board;
    final fg = dark ? Colors.white : kInk;
    final items = <Widget>[];
    if (b.canDraw) {
      for (final t in boardTools) {
        items.add(_btn(context, t.icon, t.label, () => b.setTool(t.id), selected: b.tool == t.id));
      }
      items.add(_sep());
      for (final c in boardColors) {
        items.add(Tooltip(
          message: 'رنگ',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => b.setColor(c),
            child: Container(
              width: 26,
              height: 26,
              margin: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                border: Border.all(color: b.color == c ? kPink : fg.withAlpha(60), width: b.color == c ? 3 : 1),
              ),
            ),
          ),
        ));
      }
      items.add(_sep());
      for (var i = 0; i < boardSizes.length; i++) {
        items.add(Tooltip(
          message: 'ضخامت',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => b.setSize(i),
            child: Container(
              width: 36,
              height: 30,
              margin: const EdgeInsets.all(2),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: b.sizeIdx == i ? kBrand.withAlpha(45) : null, borderRadius: BorderRadius.circular(10)),
              child: Container(width: 6.0 + i * 5, height: 6.0 + i * 5, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
            ),
          ),
        ));
      }
      items.add(_sep());
      items.add(_btn(context, Icons.undo_rounded, 'برگرداندن (Ctrl+Z)', b.canUndo ? b.undo : null));
      items.add(_btn(context, Icons.redo_rounded, 'انجام دوباره (Ctrl+Y)', b.canRedo ? b.redo : null));
      items.add(_btn(context, Icons.dashboard_customize_rounded, 'قالب‌های آموزشی', () => _templates(context)));
    }
    if (b.canManage) {
      items.add(_btn(context, Icons.wallpaper_rounded, 'زمینه صفحه', () => _bgMenu(context)));
      items.add(_btn(context, Icons.delete_sweep_rounded, 'پاک کردن صفحه', () => _confirmClear(context), color: kBad));
    }
    items.add(_sep());
    // page navigation
    items.add(_btn(context, Icons.chevron_right_rounded, 'صفحه قبل', b.page > 0 ? () => b.goPage(b.page - 1) : null));
    items.add(Padding(
      padding: const EdgeInsets.all(4),
      child: Text('${b.page + 1}/${b.pages.length}', style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12)),
    ));
    items.add(_btn(context, Icons.chevron_left_rounded, 'صفحه بعد', b.page < b.pages.length - 1 ? () => b.goPage(b.page + 1) : null));
    if (b.canManage) {
      items.add(_btn(context, Icons.note_add_rounded, 'صفحه جدید', b.addPage));
      items.add(_btn(context, Icons.layers_clear_rounded, 'حذف این صفحه', b.deletePage));
    }
    if (b.live && !b.teacher) {
      items.add(_btn(context, b.follow ? Icons.link_rounded : Icons.link_off_rounded, b.follow ? 'دنبال کردن صفحه استاد: روشن' : 'دنبال کردن صفحه استاد: خاموش', () {
        b.toggleFollow();
      }, selected: b.follow));
    }
    items.add(_btn(context, Icons.download_rounded, 'ذخیره همه صفحات (PNG)', () => _export(context)));
    items.addAll(extra);

    final bg = dark ? const Color(0xFF211A29) : cardColor(context);
    if (vertical) {
      return Container(
        width: 58,
        margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), boxShadow: softShadow(context)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: items),
        ),
      );
    }
    return Container(
      height: 52,
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), boxShadow: softShadow(context)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(children: items),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Standalone board (lesson preparation / personal practice), saved locally.
// ---------------------------------------------------------------------------
class BoardStudioPage extends StatefulWidget with FullWidthPage {
  final String storeKey;
  final String title;
  const BoardStudioPage({super.key, this.storeKey = 'wb_draft', this.title = 'تخته هوشمند'});
  @override
  State<BoardStudioPage> createState() => _BoardStudioPageState();
}

class _BoardStudioPageState extends State<BoardStudioPage> {
  late final Board board = Board(myId: Store.uid, myName: Store.name, teacher: true, live: false);
  Timer? _save;

  @override
  void initState() {
    super.initState();
    final raw = Store.p.getString(widget.storeKey);
    if (raw != null) {
      try {
        board.loadJson(Map<String, dynamic>.from(jsonDecode(raw) as Map), broadcast: false);
      } catch (_) {}
    }
    board.addListener(_schedule);
  }

  void _schedule() {
    if (board.current != null) return;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 800), _persist);
  }

  void _persist() => Store.p.setString(widget.storeKey, jsonEncode(board.toJson()));

  @override
  void dispose() {
    _save?.cancel();
    _persist();
    board.removeListener(_schedule);
    board.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): board.undo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): board.redo,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            actions: [
              IconButton(
                tooltip: 'شروع از نو',
                icon: const Icon(Icons.restart_alt_rounded),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('تخته جدید'),
                      content: const Text('همه صفحات این تخته پاک شود؟'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('بله')),
                      ],
                    ),
                  );
                  if (ok == true) board.loadJson({'pages': []}, broadcast: false);
                },
              ),
            ],
          ),
          body: SafeArea(child: BoardView(board: board)),
        ),
      ),
    );
  }
}
