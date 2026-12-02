import 'dart:math';
import 'package:flutter/material.dart';
import '../core/match.dart';
import '../core/store.dart';
import '../data/content.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'quiz.dart';

class WritingHub extends StatelessWidget {
  const WritingHub({super.key});

  static List<QItem> translation({required bool tiles, int n = 8}) {
    final r = Random();
    final lv = Store.level;
    final pool = Content.translations.where((t) => (t.level - lv).abs() <= 1 || t.level <= lv).toList()..shuffle(r);
    return [
      for (final t in pool.take(n))
        QItem(
          sub: tiles ? 'با کاشی‌ها جمله انگلیسی بساز:' : 'به انگلیسی ترجمه کن:',
          prompt: t.fa,
          promptEn: false,
          accept: t.en,
          tiles: tiles,
          tilePool: Content.tileDistractors,
        ),
    ];
  }

  static List<QItem> traps({int n = 10}) {
    final r = Random();
    final l = List<Trap>.from(Content.traps)..shuffle(r);
    return [
      for (final t in l.take(n))
        QItem.mcq(sub: 'کدام جمله درست است؟ (تله‌های رایج فارسی‌زبان‌ها)', opts: [t.right, t.wrong, t.wrong2], explain: t.ex, r: r),
    ];
  }

  static List<QItem> scramble({int n = 8}) {
    final r = Random();
    final lv = Store.level;
    final lines = [
      for (final s in Content.stories)
        if (s.level <= lv + 1) ...s.lines.where((l) => l.en.split(' ').length <= 12),
    ]..shuffle(r);
    return [
      for (final l in lines.take(n))
        QItem(sub: 'کلمات را مرتب کن تا جمله درست ساخته شود:', prompt: l.fa, promptEn: false, accept: [l.en], tiles: true),
    ];
  }

  static List<QItem> spelling({int n = 10}) {
    final r = Random();
    final known = Store.srs.keys.where((k) => Vocab.byId.containsKey(k)).toList();
    final words = <Word>[];
    if (known.length >= n) {
      known.shuffle(r);
      words.addAll(known.take(n).map((k) => Vocab.byId[k]!));
    } else {
      final b = Vocab.books[Store.level.clamp(0, 5)];
      for (var k = 0; k < n; k++) {
        words.add(b[r.nextInt(b.length)]);
      }
    }
    return [
      for (final w in words) QItem(sub: 'کلمه را بشنو و املایش را بنویس. معنی: ${w.fa}', audio: w.en, accept: [w.en]),
    ];
  }

  /// Type the corrected version of a wrong sentence.
  static List<QItem> fix({int n = 8}) {
    final r = Random();
    final l = List<Trap>.from(Content.traps)..shuffle(r);
    return [
      for (final t in l.take(n)) QItem(sub: 'این جمله غلط است؛ نسخه درستش را تایپ کن:', prompt: t.wrong, accept: [t.right], explain: t.ex),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[
      MenuTile(icon: Icons.warning_amber_rounded, color: kBad, title: 'تله فینگلیش 🪤', subtitle: 'I am agree؟ He said me؟ — خطاهای ناشی از ترجمه فارسی',
          onTap: () => push(context, QuizRunner(title: 'تله فینگلیش', items: traps(), skill: 'writing'))),
      MenuTile(icon: Icons.build_circle_rounded, color: kOrange, title: 'تعمیرگاه جمله 🔧', subtitle: 'جمله غلط را بگیر و درستش را خودت بنویس', badge: 'جدید',
          onTap: () => push(context, QuizRunner(title: 'تعمیرگاه جمله', items: fix(), skill: 'writing'))),
      MenuTile(icon: Icons.view_module_rounded, color: kTeal, title: 'ساخت جمله با کاشی', subtitle: 'ترجمه فارسی به انگلیسی با بانک کلمات',
          onTap: () => push(context, QuizRunner(title: 'ساخت جمله', items: translation(tiles: true), skill: 'writing'))),
      MenuTile(icon: Icons.keyboard_rounded, color: kBrand, title: 'ترجمه آزاد', subtitle: 'جمله فارسی را خودت بنویس؛ چند پاسخ درست پذیرفته می‌شود',
          onTap: () => push(context, QuizRunner(title: 'ترجمه', items: translation(tiles: false), skill: 'writing'))),
      MenuTile(icon: Icons.shuffle_rounded, color: kSky, title: 'جمله‌های درهم', subtitle: 'جمله‌های داستان‌ها را مرتب کن',
          onTap: () => push(context, QuizRunner(title: 'جمله‌های درهم', items: scramble(), skill: 'writing'))),
      MenuTile(icon: Icons.spellcheck_rounded, color: kPink, title: 'مسابقه املا', subtitle: 'کلماتی که یاد گرفته‌ای را بشنو و بنویس',
          onTap: () => push(context, QuizRunner(title: 'املا', items: spelling(), skill: 'writing'))),
      MenuTile(icon: Icons.draw_rounded, color: const Color(0xFFA68BE0), title: 'نگارش روزانه', subtitle: 'با ۳ کلمه امروز یک پاراگراف بنویس',
          onTap: () => push(context, const FreeWriting())),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('نوشتن')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HeroHeader(
          title: 'Writing',
          subtitle: 'از ساخت جمله تا نگارش آزاد؛ با تمرکز روی خطاهای مخصوص فارسی‌زبان‌ها',
          icon: Icons.edit_rounded,
          colors: skillColors['writing']!,
          bottom: Text('${Store.skillXp('writing')} XP در این مهارت', style: const TextStyle(color: Colors.white)),
        ),
        for (var k = 0; k < tiles.length; k++) FadeIn(index: k, child: tiles[k]),
      ]),
    );
  }
}

class FreeWriting extends StatefulWidget {
  const FreeWriting({super.key});
  @override
  State<FreeWriting> createState() => _FreeWritingState();
}

class _FreeWritingState extends State<FreeWriting> {
  late List<Word> targets;
  final ctrl = TextEditingController();
  final checks = <String>[];

  @override
  void initState() {
    super.initState();
    final r = Random(Store.today());
    final known = Store.srs.keys.where((k) => Vocab.byId.containsKey(k)).toList()..shuffle(r);
    targets = known.length >= 3
        ? known.take(3).map((k) => Vocab.byId[k]!).toList()
        : List.generate(3, (_) => Vocab.random(r, book: Store.level.clamp(0, 5)));
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void _analyze() {
    final t = ctrl.text;
    checks.clear();
    // Lightweight offline checks for typical Persian-speaker errors.
    final low = ' ${TextMatch.normalize(t)} ';
    const rules = {
      ' am agree ': 'I am agree ← I agree',
      ' is agree ': 'is agree ← agrees',
      ' said me ': 'said me ← told me',
      ' explain me ': 'explain me ← explain to me',
      ' discuss about ': 'discuss about ← discuss',
      ' married with ': 'married with ← married',
      ' informations ': 'informations ← information',
      ' advices ': 'advices ← advice',
      ' more better ': 'more better ← better',
      ' open the light ': 'open the light ← turn on the light',
      ' close the tv ': 'close the TV ← turn off the TV',
      ' can to ': 'can to ← can + فعل ساده',
      ' did not went ': 'did not went ← did not go',
      ' he do not ': "he don't ← he doesn't",
      ' she do not ': "she don't ← she doesn't",
      ' it do not ': "it don't ← it doesn't",
      ' waiting you ': 'waiting you ← waiting for you',
      ' go to shopping ': 'go to shopping ← go shopping',
    };
    rules.forEach((k, v) {
      if (low.contains(k)) checks.add(v);
    });
    final sentences = t.split(RegExp(r'[.!?]+')).where((s) => s.trim().isNotEmpty);
    for (final s in sentences) {
      final f = s.trim();
      if (f.isNotEmpty && f[0] != f[0].toUpperCase()) {
        checks.add('جمله را با حرف بزرگ شروع کن: «${f.length > 18 ? '${f.substring(0, 18)}…' : f}»');
      }
    }
    if (RegExp(r'(^|\s)i(\s|$)').hasMatch(t)) checks.add('ضمیر «I» همیشه با حرف بزرگ نوشته می‌شود.');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = ctrl.text;
    final used = targets.where((w) => Vocab.textUses(t, w.en)).length;
    final words = TextMatch.words(t).length;
    return Scaffold(
      appBar: AppBar(title: const Text('نگارش روزانه')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('یک پاراگراف (حداقل ۴۰ کلمه) بنویس و این سه کلمه را به کار ببر:'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final w in targets)
            Chip(
              avatar: Vocab.textUses(t, w.en) ? const Icon(Icons.check_circle, color: kGood, size: 18) : null,
              label: Text('${w.en} — ${w.fa}'),
            ),
        ]),
        const SizedBox(height: 10),
        TextField(
          controller: ctrl,
          maxLines: 10,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Write here...', hintTextDirection: TextDirection.ltr),
        ),
        const SizedBox(height: 6),
        Text('$words کلمه • $used از ۳ کلمه هدف'),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _analyze, icon: const Icon(Icons.fact_check_rounded), label: const Text('بررسی اشتباهات رایج')),
        if (checks.isNotEmpty) ...[
          const SectionTitle('پیشنهادها'),
          for (final c in checks) InfoBox(c, icon: Icons.tips_and_updates_rounded),
        ],
        const SizedBox(height: 10),
        FilledButton(
          onPressed: words < 15
              ? null
              : () async {
                  _analyze();
                  final score = (words >= 40 ? 5 : 3) + used * 2;
                  await showResult(context, correct: score, total: 11, skill: 'writing', note: 'متنت ثبت شد. نوشتن روزانه سریع‌ترین راه برای فعال کردن واژگان «غیرفعال» است.');
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('ثبت نوشته'),
        ),
      ]),
    );
  }
}
