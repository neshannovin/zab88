import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'vocab_ui.dart';

/// "My Word Galaxy": every learned word is a star. Its brightness and colour
/// show how strong the memory is, words of one lesson form a constellation
/// and each of the six books is its own star cluster. Faint stars are the
/// words that need review – one tap lights them up again.
class ConstellationPage extends StatefulWidget {
  const ConstellationPage({super.key});
  @override
  State<ConstellationPage> createState() => _ConstellationPageState();
}

class _Star {
  final Word w;
  final Offset p; // normalised 0..1
  final int s; // strength 0..5
  final double tw; // twinkle phase
  _Star(this.w, this.p, this.s, this.tw);
}

class _ConstellationPageState extends State<ConstellationPage> with SingleTickerProviderStateMixin {
  late final AnimationController anim = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  List<_Star> stars = [];
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _build();
  }

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  static double _h(String s, int salt) {
    var h = 2166136261 ^ salt;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 16777619) & 0x7FFFFFFF;
    }
    return (h % 100000) / 100000.0;
  }

  void _build() {
    final out = <_Star>[];
    for (var b = 0; b < Vocab.books.length; b++) {
      final ang = -pi / 2 + b * 2 * pi / 6;
      final bc = Offset(0.5 + 0.31 * cos(ang), 0.5 + 0.31 * sin(ang));
      final units = Vocab.unitCount(b);
      for (final w in Vocab.books[b]) {
        if (!Store.known(w.id)) continue;
        final ua = w.unit / max(1, units) * 2 * pi + b;
        final ur = 0.045 + 0.085 * _h('u${w.unit}', b);
        final uc = bc + Offset(cos(ua) * ur, sin(ua) * ur);
        final a = _h(w.id, 7) * 2 * pi;
        final r = 0.006 + 0.03 * _h(w.id, 11);
        out.add(_Star(w, uc + Offset(cos(a) * r, sin(a) * r), Store.strength(w.id), _h(w.id, 3) * 2 * pi));
      }
    }
    stars = out;
  }

  void _tap(Offset local) {
    if (_size == Size.zero) return;
    _Star? best;
    var bd = 22.0;
    final side = min(_size.width, _size.height);
    final ox = (_size.width - side) / 2, oy = (_size.height - side) / 2;
    for (final st in stars) {
      final p = Offset(ox + st.p.dx * side, oy + st.p.dy * side);
      final d = (p - local).distance;
      if (d < bd) {
        bd = d;
        best = st;
      }
    }
    if (best != null) {
      Voice.say(best.w.en);
      showWordSheet(context, best.w).then((_) {
        if (mounted) setState(_build);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final faint = stars.where((s) => s.s <= 2).map((s) => s.w).toList();
    final bright = stars.where((s) => s.s >= 4).length;
    return Scaffold(
      appBar: AppBar(title: const Text('کهکشان واژه‌های من'), foregroundColor: Colors.white),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.2), radius: 1.2, colors: [Color(0xFF241B3A), Color(0xFF110D1A), Color(0xFF07060C)]),
        ),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                _chip('${stars.length}', 'ستاره', const Color(0xFFB9A2EE)),
                _chip('$bright', 'درخشان', const Color(0xFFF2C38B)),
                _chip('${faint.length}', 'کم‌نور', const Color(0xFF7FA6E3)),
              ]),
            ),
            Expanded(
              child: stars.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(30),
                        child: Text('هنوز ستاره‌ای نداری.\nهر واژه‌ای که یاد بگیری، یک ستاره در این آسمان روشن می‌کند \u2728',
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.8, fontSize: 15)),
                      ),
                    )
                  : InteractiveViewer(
                      minScale: 1,
                      maxScale: 6,
                      child: LayoutBuilder(builder: (context, cons) {
                        _size = Size(cons.maxWidth, cons.maxHeight);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => _tap(d.localPosition),
                          child: AnimatedBuilder(
                            animation: anim,
                            builder: (_, __) => CustomPaint(size: _size, painter: _GalaxyPainter(stars, anim.value * 2 * pi)),
                          ),
                        );
                      }),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Column(children: [
                const Text('روی هر ستاره بزن تا واژه‌اش را بشنوی • با دو انگشت یا چرخ ماوس بزرگ‌نمایی کن',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6E58B8), minimumSize: const Size.fromHeight(50)),
                    onPressed: faint.isEmpty
                        ? null
                        : () async {
                            await push(context, FlashcardsPage(title: 'روشن کردن ستاره‌ها', words: (faint..shuffle()).take(25).toList()));
                            if (mounted) setState(_build);
                          },
                    icon: const Icon(Icons.flare_rounded),
                    label: Text(faint.isEmpty ? 'همه ستاره‌ها روشن‌اند \uD83C\uDF1F' : 'روشن کردن ${min(25, faint.length)} ستاره کم‌نور'),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _chip(String v, String l, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Colors.white.withAlpha(14), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withAlpha(70))),
          child: Column(children: [
            Text(v, style: TextStyle(color: c, fontSize: 18, fontWeight: FontWeight.w900)),
            Text(l, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ]),
        ),
      );
}

class _GalaxyPainter extends CustomPainter {
  final List<_Star> stars;
  final double t;
  _GalaxyPainter(this.stars, this.t);

  static const _cols = [
    Color(0xFF6F6A8A),
    Color(0xFF8D86B8),
    Color(0xFF9CC3EE),
    Color(0xFFB9A2EE),
    Color(0xFFE894BA),
    Color(0xFFF2D08B),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final side = min(size.width, size.height);
    final ox = (size.width - side) / 2, oy = (size.height - side) / 2;
    Offset at(Offset p) => Offset(ox + p.dx * side, oy + p.dy * side);

    // dust
    final rnd = Random(42);
    final dust = Paint()..color = Colors.white.withAlpha(28);
    for (var i = 0; i < 160; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), rnd.nextDouble() * 1.1, dust);
    }
    // cluster glows + labels
    for (var b = 0; b < 6; b++) {
      final ang = -pi / 2 + b * 2 * pi / 6;
      final c = at(Offset(0.5 + 0.31 * cos(ang), 0.5 + 0.31 * sin(ang)));
      final r = side * 0.16;
      canvas.drawCircle(
          c, r, Paint()..shader = RadialGradient(colors: [bookColors[b].first.withAlpha(55), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: r)));
      final tp = TextPainter(
        text: TextSpan(text: 'کتاب ${b + 1}', style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'AppFont')),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, c + Offset(-tp.width / 2, r * 0.95));
    }
    // constellation lines (same lesson)
    final line = Paint()
      ..color = Colors.white.withAlpha(22)
      ..strokeWidth = 0.7;
    _Star? prev;
    for (final s in stars) {
      if (prev != null && prev.w.book == s.w.book && prev.w.unit == s.w.unit && s.s >= 2 && prev.s >= 2) {
        canvas.drawLine(at(prev.p), at(s.p), line);
      }
      prev = s;
    }
    // stars
    for (final s in stars) {
      final p = at(s.p);
      final tw = 0.65 + 0.35 * sin(t + s.tw);
      final c = _cols[s.s.clamp(0, 5)];
      final r = 1.3 + s.s * 0.75;
      canvas.drawCircle(p, r * 3.2, Paint()..color = c.withAlpha((40 * tw).round()));
      canvas.drawCircle(p, r, Paint()..color = c.withAlpha((150 + 105 * tw).round().clamp(0, 255)));
      if (s.s == 5) {
        final g = Paint()
          ..color = c.withAlpha((120 * tw).round())
          ..strokeWidth = 0.8;
        canvas.drawLine(p - Offset(r * 3, 0), p + Offset(r * 3, 0), g);
        canvas.drawLine(p - Offset(0, r * 3), p + Offset(0, r * 3), g);
      }
    }
  }

  @override
  bool shouldRepaint(_GalaxyPainter o) => o.t != t || o.stars != stars;
}
