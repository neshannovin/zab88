import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../data/content.dart';
import 'accent.dart';
import 'common.dart';
import 'quiz.dart';
import 'reading.dart';

class ListeningHub extends StatelessWidget {
  const ListeningHub({super.key});

  static List<StoryLine> _lines() {
    final lv = Store.level;
    final l = [
      for (final s in Content.stories)
        if ((s.level - lv).abs() <= 1) ...s.lines,
    ];
    return l.isEmpty ? Content.stories.expand((s) => s.lines).toList() : l;
  }

  static List<QItem> dictation({int n = 8}) {
    final r = Random();
    final pool = <String>[
      ..._lines().map((l) => l.en),
      ...Content.shadow.map((e) => e.en),
    ]..shuffle(r);
    return [
      for (final t in pool.take(n)) QItem(sub: 'جمله‌ای را که می‌شنوی کامل بنویس (علائم نگارشی مهم نیست).', audio: t, accept: [t]),
    ];
  }

  /// Listen to the sentence and type the missing word.
  static List<QItem> cloze({int n = 10}) {
    final r = Random();
    final lines = _lines()..shuffle(r);
    final out = <QItem>[];
    for (final l in lines) {
      if (out.length >= n) break;
      final words = l.en.split(' ');
      final cands = <int>[
        for (var k = 0; k < words.length; k++)
          if (words[k].replaceAll(RegExp(r'[^A-Za-z]'), '').length >= 4) k,
      ];
      if (cands.isEmpty) continue;
      final k = cands[r.nextInt(cands.length)];
      final target = words[k].replaceAll(RegExp(r'[^A-Za-z\x27]'), '');
      final shown = [...words]..[k] = words[k].replaceAll(target, '_' * max(3, target.length ~/ 1.4));
      out.add(QItem(sub: 'گوش کن و کلمه جاافتاده را بنویس:', prompt: shown.join(' '), audio: l.en, accept: [target]));
    }
    return out;
  }

  /// Listen at increasing speed and choose the Persian meaning.
  static List<QItem> ladder({int n = 9}) {
    final r = Random();
    final lines = _lines()..shuffle(r);
    final all = Content.stories.expand((s) => s.lines).toList();
    const speeds = [0.3, 0.45, 0.6];
    return [
      for (var k = 0; k < min(n, lines.length); k++)
        QItem.mcq(
          sub: 'سرعت ${['آهسته 🐢', 'عادی 🚶', 'سریع 🐆'][k % 3]} — معنی جمله‌ای که شنیدی چیست؟',
          audio: lines[k].en,
          rate: speeds[k % 3],
          opts: [lines[k].fa, ...(all.where((x) => x.fa != lines[k].fa).toList()..shuffle(r)).take(2).map((x) => x.fa)],
          optionsEn: false,
          r: r,
        ),
    ];
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Endless generator — numbers are a classic weak point for Persian speakers.
  static List<QItem> numbers({int n = 12}) {
    final r = Random();
    final out = <QItem>[];
    for (var k = 0; k < n; k++) {
      switch (r.nextInt(5)) {
        case 0:
          final teen = 13 + r.nextInt(7);
          final ty = (teen - 10) * 10;
          final pick = r.nextBool() ? teen : ty;
          out.add(QItem(sub: 'عدد را با رقم بنویس (teen یا ty؟ به تکیه دقت کن)', audio: '$pick', accept: ['$pick']));
          break;
        case 1:
          final d = 1 + r.nextInt(99), c = r.nextInt(4) * 25;
          final ok = '\$$d.${_two(c)}';
          final d2 = d < 20 && d > 12 ? (d - 10) * 10 : d + 1;
          final opts = <String>{ok, '\$$d2.${_two(c)}', '\$$d.${_two((c + 50) % 100)}'}.toList();
          out.add(QItem.mcq(sub: 'قیمت را انتخاب کن', audio: 'It costs $d dollars${c > 0 ? ' and $c cents' : ''}.', opts: opts, r: r));
          break;
        case 2:
          final y = 1950 + r.nextInt(80);
          out.add(QItem(sub: 'سال را با رقم بنویس', audio: 'in $y', accept: ['$y', 'in $y']));
          break;
        case 3:
          final h = 1 + r.nextInt(12), m = r.nextInt(12) * 5;
          final ok = '$h:${_two(m)}';
          final o2 = '$h:${_two((m + 30) % 60)}';
          final o3 = '${h == 12 ? 1 : h + 1}:${_two(m)}';
          final say = m == 0 ? "It's $h o'clock." : "It's $h ${m < 10 ? 'oh $m' : '$m'}.";
          out.add(QItem.mcq(sub: 'ساعت چند است؟', audio: say, opts: <String>{ok, o2, o3}.toList(), r: r));
          break;
        default:
          final digits = List<int>.generate(7, (_) => r.nextInt(10)).join();
          out.add(QItem(sub: 'شماره تلفن را بنویس (فقط رقم)', audio: digits.split('').join(' '), accept: [digits], rate: 0.45));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = skillColors['listening']!;
    final items = <Widget>[
      MenuTile(icon: Icons.edit_note_rounded, color: kSky, title: 'دیکته هوشمند', subtitle: 'بشنو، بنویس، مقایسه کلمه‌به‌کلمه ببین',
          onTap: () => push(context, QuizRunner(title: 'دیکته', items: dictation(), skill: 'listening'))),
      MenuTile(icon: Icons.space_bar_rounded, color: kTeal, title: 'جای خالی شنیداری', subtitle: 'جمله را بشنو و کلمه گمشده را پیدا کن', badge: 'جدید',
          onTap: () => push(context, QuizRunner(title: 'جای خالی شنیداری', items: cloze(), skill: 'listening'))),
      MenuTile(icon: Icons.stairs_rounded, color: kBrand, title: 'نردبان سرعت', subtitle: 'آهسته ← عادی ← سریع؛ گوشت را به سرعت واقعی عادت بده', badge: 'جدید',
          onTap: () => push(context, QuizRunner(title: 'نردبان سرعت', items: ladder(), skill: 'listening'))),
      MenuTile(icon: Icons.pin_rounded, color: kOrange, title: 'باشگاه اعداد', subtitle: 'thirteen یا thirty؟ قیمت، ساعت، سال، تلفن',
          onTap: () => push(context, QuizRunner(title: 'باشگاه اعداد', items: numbers(), skill: 'listening'))),
      MenuTile(icon: Icons.healing_rounded, color: kPink, title: 'دکتر لهجه (جفت‌های کمینه)', subtitle: 'ship/sheep, west/vest, think/sink',
          onTap: () => push(context, const AccentHub())),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('شنیدن')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HeroHeader(
          title: 'Listening',
          subtitle: 'همه تمرین‌ها آفلاین با موتور صوتی گوشی. لهجه و سرعت از پروفایل قابل تنظیم است.',
          icon: Icons.headphones_rounded,
          colors: c,
          bottom: Text('${Store.skillXp('listening')} XP در این مهارت', style: const TextStyle(color: Colors.white)),
        ),
        for (var i = 0; i < items.length; i++) FadeIn(index: i, child: items[i]),
        const SectionTitle('داستان شنیداری (اول بشنو، بعد ببین)'),
        for (final s in Content.stories)
          MenuTile(
            icon: Icons.headphones_rounded,
            color: kSky,
            title: s.title,
            subtitle: 'سطح ${Store.levelName(s.level)} • ${s.titleFa}',
            onTap: () => push(context, Reader(story: s, listenMode: true)),
          ),
      ]),
    );
  }
}
