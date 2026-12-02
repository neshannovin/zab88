import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../data/content.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'quiz.dart';

/// Three-part placement test:
///  1) Yes/No vocabulary test with pseudo-words (X_Lex style, corrects for guessing)
///  2) Grammar ladder A1 -> C1
///  3) Listening discrimination A1 -> C1
class PlacementTest extends StatefulWidget {
  final VoidCallback? onDone;
  const PlacementTest({super.key, this.onDone});
  @override
  State<PlacementTest> createState() => _PlacementTestState();
}

class _Y {
  final String word;
  final int book; // -1 = pseudo
  _Y(this.word, this.book);
}

class _PlacementTestState extends State<PlacementTest> {
  final r = Random();
  int phase = 0; // 0 intro, 1 yes/no, 2 result
  late List<_Y> yn;
  int idx = 0;
  final yesByBook = List<int>.filled(6, 0);
  final countByBook = List<int>.filled(6, 0);
  int pseudoYes = 0, pseudoTotal = 0;
  double v = 0, g = 0, l = 0, total = 0;
  int level = 0;

  @override
  void initState() {
    super.initState();
    yn = [];
    for (var b = 0; b < 6; b++) {
      final list = List<Word>.from(Vocab.books[b])..shuffle(r);
      for (final w in list.take(6)) {
        yn.add(_Y(w.en, b));
      }
    }
    final ps = List<String>.from(Content.pseudo)..shuffle(r);
    for (final p in ps.take(12)) {
      yn.add(_Y(p, -1));
    }
    yn.shuffle(r);
  }

  void _answer(bool yes) {
    final y = yn[idx];
    if (y.book < 0) {
      pseudoTotal++;
      if (yes) pseudoYes++;
    } else {
      countByBook[y.book]++;
      if (yes) yesByBook[y.book]++;
    }
    if (idx + 1 < yn.length) {
      setState(() => idx++);
    } else {
      _part2();
    }
  }

  Future<void> _part2() async {
    final items = <QItem>[];
    final tags = <int>[];
    for (final q in Content.grammar) {
      items.add(QItem.mcq(sub: 'جای خالی را کامل کن', prompt: q[1], opts: [q[2], q[3], q[4]], r: r));
      tags.add(int.parse(q[0]));
    }
    for (final q in Content.listening) {
      items.add(QItem.mcq(sub: 'کدام جمله را شنیدی؟', audio: q[1], rate: 0.5, opts: [q[1], q[2], q[3]], r: r));
      tags.add(100 + int.parse(q[0]));
    }
    final res = await push<List<bool>>(context, QuizRunner(title: 'تعیین سطح: گرامر و شنیداری', items: items, returnResults: true));
    if (!mounted) return;
    final results = res ?? List<bool>.filled(items.length, false);

    // vocabulary score with false-alarm correction
    final fa = pseudoTotal == 0 ? 0.0 : pseudoYes / pseudoTotal;
    v = 0;
    for (var b = 0; b < 6; b++) {
      final h = countByBook[b] == 0 ? 0.0 : yesByBook[b] / countByBook[b];
      final adj = fa >= 1 ? 0.0 : ((h - fa) / (1 - fa)).clamp(0.0, 1.0);
      v += adj;
    }
    final gl = List<int>.filled(6, 0);
    var lc = 0;
    for (var k = 0; k < results.length && k < tags.length; k++) {
      if (!results[k]) continue;
      if (tags[k] >= 100) {
        lc++;
      } else {
        gl[tags[k]]++;
      }
    }
    g = 0;
    for (var k = 0; k < 6; k++) {
      g += gl[k] / 3;
    }
    l = lc.toDouble();
    total = 0.4 * v + 0.4 * g + 0.2 * l;
    level = total.floor().clamp(0, 5);
    if (fa > 0.4) level = max(0, level - 1); // too many "yes" on fake words
    Store.level = level;
    Store.placed = true;
    await Store.addXp(20, skill: 'exam');
    setState(() => phase = 2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('آزمون تعیین سطح')),
      body: SafeArea(child: phase == 0 ? _intro() : (phase == 1 ? _yesNo() : _result())),
    );
  }

  Widget _intro() => ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.psychology_alt_rounded, size: 90, color: kBrand),
        const SizedBox(height: 10),
        const Text('حدود ۸ دقیقه', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        const InfoBox(
            'بخش ۱ — واژگان: کلمه‌ای نشان داده می‌شود؛ اگر معنی‌اش را می‌دانی «می‌شناسم» را بزن. '
            'مراقب باش! بعضی کلمه‌ها ساختگی‌اند و وجود ندارند؛ اگر حدسی «می‌شناسم» بزنی، نمره‌ات اصلاح می‌شود. پس فقط صادقانه جواب بده.'),
        const InfoBox('بخش ۲ — گرامر: ۱۸ سؤال از ساده تا پیشرفته.', icon: Icons.rule_rounded),
        const InfoBox('بخش ۳ — شنیداری: جمله‌ای پخش می‌شود و باید نسخه درست را از بین جمله‌های بسیار شبیه پیدا کنی. صدای گوشی را باز کن.', icon: Icons.headphones_rounded),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => setState(() => phase = 1),
          child: const Text('شروع آزمون'),
        ),
      ]);

  Widget _yesNo() {
    final y = yn[idx];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        LinearProgressIndicator(value: (idx + 1) / yn.length),
        const SizedBox(height: 8),
        Text('بخش ۱ از ۳ — واژگان (${idx + 1}/${yn.length})'),
        const Spacer(),
        En(y.word, align: TextAlign.center, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        const Text('معنی این کلمه را می‌دانی؟'),
        const Spacer(),
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 60,
              child: OutlinedButton(onPressed: () => _answer(false), child: const Text('نمی‌شناسم', style: TextStyle(fontSize: 17))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 60,
              child: FilledButton(onPressed: () => _answer(true), child: const Text('می‌شناسم', style: TextStyle(fontSize: 17))),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _bar(String t, double val, double maxV) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$t: ${(val / maxV * 100).round()}٪'),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: (val / maxV).clamp(0.0, 1.0), minHeight: 10, borderRadius: BorderRadius.circular(8)),
        ]),
      );

  Widget _result() {
    final vocabSize = (v / 6 * 3600).round();
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 10),
      Center(
        child: Container(
          width: 150,
          height: 150,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [kBrand, kBrand2])),
          alignment: Alignment.center,
          child: Text(Store.levelName(level), style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900)),
        ),
      ),
      const SizedBox(height: 12),
      Center(child: Text('سطح تو: ${Store.levelFa(level)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
      const SizedBox(height: 16),
      _bar('واژگان', v, 6),
      _bar('گرامر', g, 6),
      _bar('شنیداری', l, 6),
      InfoBox('تخمین دامنه واژگان تو از این مجموعه ۳۶۰۰ کلمه‌ای: حدود $vocabSize کلمه.'),
      InfoBox('پیشنهاد شاوکس: از «${Vocab.bookTitles[level]}» و داستان‌های سطح ${Store.levelName(level)} شروع کن. برنامه روزانه صفحه خانه بر همین اساس تنظیم شد.',
          icon: Icons.route_rounded, color: kGood),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: () {
          if (widget.onDone != null) {
            widget.onDone!();
          } else {
            Navigator.pop(context);
          }
        },
        child: const Text('شروع یادگیری'),
      ),
    ]);
  }
}
