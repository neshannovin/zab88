import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'picture_game.dart';

List<Word> _gamePool() {
  final known = Store.srs.keys.where((k) => Vocab.byId.containsKey(k)).map((k) => Vocab.byId[k]!).toList();
  if (known.length >= 30) return known;
  return [...known, ...Vocab.books[Store.level.clamp(0, 5)]];
}

class GamesHub extends StatelessWidget {
  const GamesHub({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('بازی‌ها')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HeroHeader(
          title: 'بازی کن، یاد بگیر',
          subtitle: 'بازی‌ها از کلماتی ساخته می‌شوند که خودت یاد گرفته‌ای',
          icon: Icons.sports_esports_rounded,
          colors: skillColors['games']!,
          bottom: Text('رکورد رگبار: ${Store.count('blitz_best')} امتیاز', style: const TextStyle(color: Colors.white)),
        ),
        FadeIn(
          index: 0,
          child: MenuTile(
            icon: Icons.image_rounded,
            color: kPink,
            title: 'حدس از روی تصویر \uD83D\uDDBC',
            subtitle: 'تصویر را ببین و واژه انگلیسی را پیدا کن؛ بدون ترجمه، مستقیم از تصویر به واژه',
            onTap: () => push(context, const PictureGamePage()),
          ),
        ),
        FadeIn(
          index: 0,
          child: MenuTile(
            icon: Icons.flash_on_rounded,
            color: kOrange,
            title: 'رگبار ۶۰ ثانیه‌ای ⚡',
            subtitle: 'معنی درست است یا غلط؟ هر چه سریع‌تر، امتیاز بیشتر',
            onTap: () => push(context, const BlitzGame()),
          ),
        ),
        FadeIn(
          index: 1,
          child: MenuTile(
            icon: Icons.abc_rounded,
            color: kSky,
            title: 'حدس کلمه (Hangman)',
            subtitle: 'معنی فارسی را می‌بینی؛ حرف‌به‌حرف کلمه را پیدا کن',
            onTap: () => push(context, const HangmanGame()),
          ),
        ),
        FadeIn(
          index: 2,
          child: MenuTile(
            icon: Icons.water_drop_rounded,
            color: kTeal,
            title: 'باران کلمات 🌧',
            subtitle: 'کلمه می‌بارد؛ قبل از رسیدن به زمین معنی درستش را بزن',
            onTap: () => push(context, const RainGame()),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------ Blitz ------------------------------
class BlitzGame extends StatefulWidget {
  const BlitzGame({super.key});
  @override
  State<BlitzGame> createState() => _BlitzGameState();
}

class _BlitzGameState extends State<BlitzGame> {
  final r = Random();
  late final List<Word> pool = _gamePool();
  late Word w;
  late String shown;
  late bool truth;
  int score = 0, streak = 0, left = 60, answered = 0, right = 0;
  Timer? t;
  bool started = false, over = false;
  Color? flash;

  @override
  void initState() {
    super.initState();
    _nextCard();
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _nextCard() {
    w = pool[r.nextInt(pool.length)];
    truth = r.nextBool();
    if (truth) {
      shown = w.fa;
    } else {
      final d = Vocab.distractorsFa(w, 1, r);
      shown = d.isEmpty ? w.fa : d.first;
      if (shown == w.fa) truth = true;
    }
  }

  void _start() {
    setState(() => started = true);
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => left--);
      if (left <= 0) _end();
    });
  }

  Future<void> _end() async {
    t?.cancel();
    setState(() => over = true);
    if (score > Store.count('blitz_best')) Store.bump('blitz_best', score - Store.count('blitz_best'));
    await Store.addXp(right, skill: 'games');
  }

  void _answer(bool yes) {
    if (!started || over) return;
    final ok = yes == truth;
    answered++;
    if (ok) {
      right++;
      streak++;
      score += 10 + min(streak, 10) * 2;
    } else {
      streak = 0;
      if (!truth) {}
    }
    setState(() {
      flash = ok ? kGood : kBad;
      _nextCard();
    });
    Future.delayed(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رگبار ⚡')),
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: flash?.withAlpha(40) ?? Colors.transparent,
        padding: const EdgeInsets.all(18),
        child: over ? _overView() : _game(),
      ),
    );
  }

  Widget _game() => Column(children: [
        Row(children: [
          Pill('⏱ $left', color: left < 10 ? kBad : kBrand),
          const Spacer(),
          Pill('🔥 $streak', color: kOrange),
          const SizedBox(width: 6),
          Pill('⭐ $score', color: kGood),
        ]),
        const Spacer(),
        GradientBox(
          colors: kAurora,
          child: SizedBox(
            width: double.infinity,
            height: 220,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              En(w.en, align: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              Container(height: 2, width: 60, color: Colors.white54),
              const SizedBox(height: 14),
              Text(shown, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        const Spacer(),
        if (!started)
          SizedBox(width: double.infinity, height: 58, child: FilledButton(onPressed: _start, child: const Text('شروع!', style: TextStyle(fontSize: 18))))
        else
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 70,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kBad),
                  onPressed: () => _answer(false),
                  icon: const Icon(Icons.close_rounded, size: 30),
                  label: const Text('غلط', style: TextStyle(fontSize: 18)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 70,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kGood),
                  onPressed: () => _answer(true),
                  icon: const Icon(Icons.check_rounded, size: 30),
                  label: const Text('درست', style: TextStyle(fontSize: 18)),
                ),
              ),
            ),
          ]),
        const SizedBox(height: 10),
      ]);

  Widget _overView() => Stack(children: [
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('⏰ وقت تمام شد!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            ProgressRing(
              value: answered == 0 ? 0 : right / answered,
              size: 140,
              track: kBrand.withAlpha(25),
              child: Text('$score', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 12),
            Text('$right پاسخ درست از $answered • رکورد: ${Store.count('blitz_best')}'),
            Text('+$right XP', style: const TextStyle(color: kBrand, fontWeight: FontWeight.bold)),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => setState(() {
                score = 0;
                streak = 0;
                left = 60;
                answered = 0;
                right = 0;
                started = false;
                over = false;
                _nextCard();
              }),
              child: const Text('دوباره'),
            ),
          ]),
        ),
        if (score >= Store.count('blitz_best') && score > 0) const Positioned.fill(child: Confetti()),
      ]);
}

// ------------------------------ Hangman ------------------------------
class HangmanGame extends StatefulWidget {
  const HangmanGame({super.key});
  @override
  State<HangmanGame> createState() => _HangmanGameState();
}

class _HangmanGameState extends State<HangmanGame> {
  final r = Random();
  late final List<Word> pool = _gamePool().where((w) => !w.en.contains(' ') && w.en.length >= 4 && w.en.length <= 11).toList();
  late Word w;
  final guessed = <String>{};
  int wrong = 0, wins = 0, rounds = 0;
  static const maxWrong = 6;

  @override
  void initState() {
    super.initState();
    _new();
  }

  void _new() {
    w = pool[r.nextInt(pool.length)];
    guessed.clear();
    wrong = 0;
  }

  String get word => w.en.toLowerCase();
  bool get won => word.split('').every((c) => !RegExp('[a-z]').hasMatch(c) || guessed.contains(c));
  bool get lost => wrong >= maxWrong;

  void _guess(String c) {
    if (won || lost || guessed.contains(c)) return;
    setState(() {
      guessed.add(c);
      if (!word.contains(c)) wrong++;
      if (won) {
        wins++;
        rounds++;
        Voice.say(w.en);
        Store.addXp(3, skill: 'games');
      } else if (lost) {
        rounds++;
        Voice.say(w.en);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final letters = 'abcdefghijklmnopqrstuvwxyz'.split('');
    return Scaffold(
      appBar: AppBar(title: Text('حدس کلمه • $wins/$rounds')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        GradientBox(
          colors: lost ? kSunset : (won ? kMint : kOcean),
          child: Column(children: [
            Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                for (final c in word.split(''))
                  Container(
                    width: 30,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white.withAlpha(50), borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      guessed.contains(c) || lost || !RegExp('[a-z]').hasMatch(c) ? c.toUpperCase() : '',
                      style: TextStyle(color: lost && !guessed.contains(c) ? const Color(0xFFFFE08A) : Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k < maxWrong; k++)
                Padding(padding: const EdgeInsets.all(2), child: Icon(k < maxWrong - wrong ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: Colors.white)),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            for (final c in letters)
              Pressable(
                onTap: () => _guess(c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 42,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: guessed.contains(c) ? (word.contains(c) ? kGood : kBad.withAlpha(120)) : cardColor(context),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: softShadow(context),
                  ),
                  child: Text(c.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: guessed.contains(c) ? Colors.white : null)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        if (won || lost)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => setState(_new),
            icon: Icon(won ? Icons.celebration_rounded : Icons.refresh_rounded),
            label: Text(won ? 'آفرین! کلمه بعدی' : 'کلمه بعدی'),
          ),
      ]),
    );
  }
}

// ------------------------------ Word Rain ------------------------------
class RainGame extends StatefulWidget {
  const RainGame({super.key});
  @override
  State<RainGame> createState() => _RainGameState();
}

class _RainGameState extends State<RainGame> with SingleTickerProviderStateMixin {
  final r = Random();
  late final List<Word> pool = _gamePool();
  late final AnimationController c;
  late Word w;
  List<String> opts = [];
  int score = 0, lives = 3;
  double speed = 6.0; // seconds to fall
  bool over = false;

  @override
  void initState() {
    super.initState();
    c = AnimationController(vsync: this);
    c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _miss();
    });
    _drop();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  void _drop() {
    w = pool[r.nextInt(pool.length)];
    opts = [w.fa, ...Vocab.distractorsFa(w, 3, r)]..shuffle(r);
    c.duration = Duration(milliseconds: (speed * 1000).round());
    c.forward(from: 0);
  }

  void _miss() {
    if (over) return;
    lives--;
    Voice.say(w.en);
    if (lives <= 0) {
      setState(() => over = true);
      Store.addXp(score ~/ 2, skill: 'games');
      return;
    }
    setState(_drop);
  }

  void _pick(String o) {
    if (over) return;
    if (o == w.fa) {
      score += 5 + (10 * (1 - c.value)).round();
      speed = max(2.2, speed - 0.25);
      setState(_drop);
    } else {
      c.stop();
      _miss();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('باران کلمات')),
      body: over
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('🌧 بازی تمام شد', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                Text('امتیاز: $score', style: const TextStyle(fontSize: 20)),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() {
                    score = 0;
                    lives = 3;
                    speed = 6;
                    over = false;
                    _drop();
                  }),
                  child: const Text('دوباره'),
                ),
              ]),
            )
          : Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  for (var k = 0; k < 3; k++) Icon(k < lives ? Icons.water_drop_rounded : Icons.water_drop_outlined, color: kSky),
                  const Spacer(),
                  Pill('⭐ $score', color: kGood),
                ]),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => AnimatedBuilder(
                    animation: c,
                    builder: (_, __) => Stack(children: [
                      Positioned(
                        top: (box.maxHeight - 70) * c.value,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: kOcean),
                              borderRadius: BorderRadius.circular(30),
                              boxShadow: [BoxShadow(color: kSky.withAlpha(90), blurRadius: 16)],
                            ),
                            child: En(w.en, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(height: 6, color: kBad.withAlpha(120)),
                      ),
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.6,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    for (final o in opts)
                      Pressable(
                        onTap: () => _pick(o),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: cardColor(context), borderRadius: BorderRadius.circular(16), boxShadow: softShadow(context)),
                          child: Text(o, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
              ),
            ]),
    );
  }
}
