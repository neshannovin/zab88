import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/match.dart';
import '../core/store.dart';
import '../core/voice.dart';
import 'common.dart';

class QItem {
  final String prompt;
  final bool promptEn;
  final String? sub;
  final String? audio;
  final double? rate;
  final List<String> options;
  final int answer;
  final bool optionsEn;
  final List<String>? accept; // typed mode when not null
  final bool tiles; // word-bank mode for typed items
  final List<String> tilePool;
  final String? explain;
  final String? speak; // speaking mode: the sentence to say
  const QItem({
    this.prompt = '',
    this.promptEn = true,
    this.sub,
    this.audio,
    this.rate,
    this.options = const [],
    this.answer = 0,
    this.optionsEn = true,
    this.accept,
    this.tiles = false,
    this.tilePool = const [],
    this.explain,
    this.speak,
  });

  bool get typed => accept != null;
  bool get speaking => speak != null;
  String get correctText => speaking ? speak! : (typed ? accept!.first : (options.isEmpty ? '' : options[answer]));
  String get label => prompt.isNotEmpty ? prompt : (sub ?? (audio ?? ''));

  /// Multiple choice; the first entry of [opts] is the correct one.
  static QItem mcq({
    String prompt = '',
    bool promptEn = true,
    String? sub,
    String? audio,
    double? rate,
    required List<String> opts,
    bool optionsEn = true,
    String? explain,
    Random? r,
  }) {
    final o = List<String>.from(opts)..shuffle(r ?? Random());
    return QItem(
        prompt: prompt, promptEn: promptEn, sub: sub, audio: audio, rate: rate,
        options: o, answer: o.indexOf(opts.first), optionsEn: optionsEn, explain: explain);
  }
}

class QuizRunner extends StatefulWidget {
  final String title;
  final List<QItem> items;
  final String skill;
  final bool returnResults; // pop immediately with results (no summary)
  final int timeLimitSec; // 0 = no limit
  final void Function(List<bool> results, List<String> given)? onDone;
  const QuizRunner({super.key, required this.title, required this.items, this.skill = 'mix', this.returnResults = false, this.timeLimitSec = 0, this.onDone});
  @override
  State<QuizRunner> createState() => _QuizRunnerState();
}

class _QuizRunnerState extends State<QuizRunner> {
  int i = 0;
  int? sel;
  bool checked = false;
  bool lastOk = false;
  double lastSim = 0;
  final ctrl = TextEditingController();
  final results = <bool>[];
  final given = <String>[];
  List<String> pool = [];
  List<int> chosen = [];
  bool finished = false;
  int xpGained = 0;
  int combo = 0, bestCombo = 0;
  String heard = '';
  Timer? timer;
  int left = 0;

  QItem get q => widget.items[i];

  @override
  void initState() {
    super.initState();
    left = widget.timeLimitSec;
    if (left > 0) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || finished) return;
        setState(() => left--);
        if (left <= 0) _timeUp();
      });
    }
    Voice.listening.addListener(_onListen);
    _prepare();
  }

  @override
  void dispose() {
    timer?.cancel();
    Voice.listening.removeListener(_onListen);
    ctrl.dispose();
    Voice.stop();
    Voice.stopListening();
    super.dispose();
  }

  void _onListen() {
    if (mounted) setState(() {});
  }

  void _prepare() {
    sel = null;
    checked = false;
    heard = '';
    ctrl.clear();
    chosen = [];
    pool = [];
    if (q.typed && q.tiles) {
      final words = q.accept!.first.split(' ').where((e) => e.isNotEmpty).toList();
      final r = Random();
      final extra = q.tilePool.where((d) => !words.map((w) => w.toLowerCase()).contains(d)).toList()..shuffle(r);
      pool = [...words, ...extra.take(3)]..shuffle(r);
    }
    if (q.audio != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Voice.say(q.audio!, rate: q.rate));
    }
  }

  void _timeUp() {
    timer?.cancel();
    while (results.length < widget.items.length) {
      results.add(false);
      given.add('(زمان تمام شد)');
    }
    _finishAll();
  }

  String get typedAnswer => q.tiles ? chosen.map((k) => pool[k]).join(' ') : ctrl.text;

  bool get canCheck => q.speaking ? heard.isNotEmpty : (q.typed ? typedAnswer.trim().isNotEmpty : sel != null);

  void _check() {
    bool ok;
    String g;
    if (q.speaking) {
      lastSim = TextMatch.alignScore(q.speak!, heard);
      ok = lastSim >= 0.7;
      g = heard;
    } else if (q.typed) {
      lastSim = TextMatch.best(typedAnswer, q.accept!);
      ok = lastSim >= 0.92;
      g = typedAnswer;
    } else {
      ok = sel == q.answer;
      g = q.options[sel!];
    }
    setState(() {
      checked = true;
      lastOk = ok;
      combo = ok ? combo + 1 : 0;
      bestCombo = max(bestCombo, combo);
    });
    results.add(ok);
    given.add(g);
    if (q.audio == null && q.typed && q.accept!.isNotEmpty) Voice.say(q.accept!.first);
  }

  Future<void> _mic() async {
    if (Voice.listening.value) {
      await Voice.stopListening();
      return;
    }
    setState(() => heard = '');
    final ok = await Voice.listen((w, fin) {
      if (!mounted) return;
      setState(() => heard = w);
    }, listenFor: const Duration(seconds: 15));
    if (!ok && mounted) {
      toast(context, Voice.sttFailText('تشخیص گفتار در دسترس نیست؛ این سؤال به‌عنوان «تلاش شده» ثبت می‌شود.'));
      setState(() => heard = '(no speech service)');
    }
  }

  Future<void> _next() async {
    if (i + 1 < widget.items.length) {
      setState(() {
        i++;
        _prepare();
      });
      return;
    }
    await _finishAll();
  }

  Future<void> _finishAll() async {
    timer?.cancel();
    widget.onDone?.call(results, given);
    if (widget.returnResults) {
      if (mounted) Navigator.pop(context, results);
      return;
    }
    final correct = results.where((e) => e).length;
    xpGained = correct * 2 + (correct == results.length ? 5 : 0) + (bestCombo >= 5 ? 3 : 0);
    await Store.addXp(xpGained, skill: widget.skill);
    if (correct == results.length && results.isNotEmpty) Store.bump('perfect');
    Store.bump('sessions');
    if (mounted) setState(() => finished = true);
  }

  @override
  Widget build(BuildContext context) {
    if (finished) return _summary();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (combo >= 2)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Center(child: Pill('🔥 ×$combo', color: kOrange))),
          if (widget.timeLimitSec > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(child: Pill('⏱ ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}', color: left < 30 ? kBad : kBrand)),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (i + (checked ? 1 : 0)) / widget.items.length),
                duration: const Duration(milliseconds: 400),
                builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: kBrand.withAlpha(25)),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(18), children: [
              Row(children: [
                Pill('سؤال ${i + 1} از ${widget.items.length}', color: kBrand, solid: false),
                const Spacer(),
                if (q.speaking) const Pill('🎤 گفتاری', color: kOrange, solid: false),
                if (q.typed && !q.tiles) const Pill('⌨️ نوشتاری', color: kPink, solid: false),
                if (q.audio != null) const Pill('🎧 شنیداری', color: kSky, solid: false),
              ]),
              const SizedBox(height: 12),
              if (q.sub != null) Text(q.sub!, style: TextStyle(fontSize: 14.5, height: 1.6, color: softText(context))),
              if (q.audio != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _round(Icons.volume_up_rounded, 'پخش', () => Voice.say(q.audio!, rate: q.rate), kOcean),
                    const SizedBox(width: 26),
                    _round(Icons.slow_motion_video_rounded, 'آهسته', () => Voice.say(q.audio!, rate: (q.rate ?? Store.rate) * 0.6), kAurora),
                  ]),
                ),
              if (q.prompt.isNotEmpty)
                SoftCard(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  child: q.promptEn
                      ? Row(children: [
                          Expanded(child: En(q.prompt, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800))),
                          if (q.audio == null) SpeakButton(q.prompt),
                        ])
                      : Text(q.prompt, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.6)),
                ),
              const SizedBox(height: 6),
              if (q.speaking) _speakBox(),
              if (!q.typed && !q.speaking)
                for (var k = 0; k < q.options.length; k++) _option(k),
              if (q.typed && !q.tiles)
                TextField(
                  controller: ctrl,
                  enabled: !checked,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: 'Type in English...', hintTextDirection: TextDirection.ltr),
                  style: const TextStyle(fontSize: 18),
                ),
              if (q.typed && q.tiles) _tiles(),
              if (checked) _feedback(),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: checked ? (lastOk ? kGood : kBad) : kBrand),
                onPressed: checked ? _next : (canCheck ? _check : null),
                child: Text(checked ? (i + 1 < widget.items.length ? 'ادامه' : 'پایان') : 'بررسی', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _speakBox() => SoftCard(
        child: Column(children: [
          Row(children: [
            Expanded(child: En(q.speak!, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800))),
            SpeakButton(q.speak!),
          ]),
          const SizedBox(height: 12),
          MicButton(active: Voice.listening.value, onTap: checked ? () {} : _mic, size: 70),
          const SizedBox(height: 8),
          Text(heard.isEmpty ? 'لمس کن و جمله را بلند بخوان' : heard, textDirection: heard.isEmpty ? null : TextDirection.ltr),
          if (checked) ...[
            const SizedBox(height: 10),
            WordDiff(TextMatch.words(q.speak!), TextMatch.align(q.speak!, heard)),
          ],
        ]),
      );

  Widget _round(IconData ic, String label, VoidCallback f, List<Color> cols) => Column(children: [
        Pressable(
          onTap: f,
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: cols),
              boxShadow: [BoxShadow(color: cols.first.withAlpha(90), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Icon(ic, color: Colors.white, size: 38),
          ),
        ),
        const SizedBox(height: 6),
        Text(label),
      ]);

  Widget _option(int k) {
    Color border = isDark(context) ? Colors.white12 : const Color(0xFFE6E2FA);
    Color fill = cardColor(context);
    Color badge = kBrand;
    IconData? mark;
    if (checked) {
      if (k == q.answer) {
        border = kGood;
        fill = kGood.withAlpha(30);
        badge = kGood;
        mark = Icons.check_rounded;
      } else if (k == sel) {
        border = kBad;
        fill = kBad.withAlpha(30);
        badge = kBad;
        mark = Icons.close_rounded;
      }
    } else if (k == sel) {
      border = kBrand;
      fill = kBrand.withAlpha(22);
    }
    final t = q.options[k];
    const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    return Pressable(
      onTap: checked ? null : () => setState(() => sel = k),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(color: fill, border: Border.all(color: border, width: 2), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: (k == sel || mark != null) ? badge : badge.withAlpha(25), borderRadius: BorderRadius.circular(10)),
            child: mark != null
                ? Icon(mark, color: Colors.white, size: 20)
                : Text(letters[k % letters.length], style: TextStyle(color: k == sel ? Colors.white : badge, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 12),
          Expanded(child: q.optionsEn ? En(t, style: const TextStyle(fontSize: 17)) : Text(t, style: const TextStyle(fontSize: 17))),
        ]),
      ),
    );
  }

  Widget _tiles() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        constraints: const BoxConstraints(minHeight: 80),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kBrand.withAlpha(12),
          border: Border.all(color: kBrand.withAlpha(90), width: 1.5),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in chosen)
              ActionChip(label: Text(pool[k]), onPressed: checked ? null : () => setState(() => chosen.remove(k))),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          for (var k = 0; k < pool.length; k++)
            if (!chosen.contains(k))
              Pressable(
                onTap: checked ? null : () => setState(() => chosen.add(k)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: cardColor(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kBrand.withAlpha(70)),
                    boxShadow: [BoxShadow(color: kBrand.withAlpha(40), offset: const Offset(0, 3))],
                  ),
                  child: Text(pool[k], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
        ]),
      ),
    ]);
  }

  Widget _feedback() {
    final c = lastOk ? kGood : kBad;
    final almost = (q.typed || q.speaking) && lastOk && lastSim < 0.999;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withAlpha(28), borderRadius: BorderRadius.circular(18), border: Border.all(color: c.withAlpha(80))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(lastOk ? Icons.celebration_rounded : Icons.lightbulb_rounded, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                lastOk ? (almost ? 'تقریباً کامل! (${(lastSim * 100).round()}٪)' : ['عالی!', 'درسته!', 'آفرین!', 'دقیقاً!'][i % 4]) : 'پاسخ درست:',
                style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 16)),
          ),
        ]),
        if (!lastOk || almost) ...[
          const SizedBox(height: 6),
          q.optionsEn || q.typed || q.speaking
              ? Row(children: [
                  Expanded(child: En(q.correctText, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                  SpeakButton(q.correctText),
                ])
              : Text(q.correctText, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ],
        if (q.typed && !lastOk) ...[
          const SizedBox(height: 8),
          const Text('مقایسه کلمه‌به‌کلمه:'),
          const SizedBox(height: 4),
          WordDiff(TextMatch.words(q.accept!.first), TextMatch.align(q.accept!.first, typedAnswer)),
        ],
        if (q.explain != null) ...[const SizedBox(height: 8), Text(q.explain!, style: const TextStyle(height: 1.6))],
      ]),
    );
  }

  Widget _summary() {
    final correct = results.where((e) => e).length;
    final pct = (correct * 100 / max(1, results.length)).round();
    final wrong = <int>[for (var k = 0; k < results.length; k++) if (!results[k]) k];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.all(18), children: [
          GradientBox(
            colors: pct >= 80 ? kMint : (pct >= 50 ? kAurora : kSunset),
            child: Row(children: [
              ProgressRing(
                value: pct / 100,
                size: 110,
                stroke: 11,
                colors: const [Colors.white, Color(0xFFFFF3C4)],
                child: Text('$pct٪', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(pct >= 80 ? 'فوق‌العاده! 🏆' : (pct >= 50 ? 'خوب بود! 👏' : 'ادامه بده 💪'),
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text('$correct درست از ${results.length}', style: const TextStyle(color: Colors.white)),
                  Text('بهترین کمبو: 🔥 $bestCombo', style: const TextStyle(color: Colors.white)),
                  const SizedBox(height: 6),
                  Pill('+$xpGained XP', color: Colors.black26),
                ]),
              ),
            ]),
          ),
          if (wrong.isNotEmpty) ...[
            const SectionTitle('مرور اشتباه‌ها'),
            for (final k in wrong)
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  widget.items[k].promptEn && widget.items[k].prompt.isNotEmpty
                      ? En(widget.items[k].label, style: const TextStyle(fontWeight: FontWeight.w700))
                      : Text(widget.items[k].label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  if (k < given.length)
                    Text('پاسخ تو: ${given[k]}', style: const TextStyle(color: kBad), textDirection: TextDirection.rtl),
                  Row(children: [
                    const Icon(Icons.check_circle_rounded, color: kGood, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: widget.items[k].optionsEn || widget.items[k].typed || widget.items[k].speaking
                          ? En(widget.items[k].correctText, style: const TextStyle(color: kGood, fontWeight: FontWeight.bold))
                          : Text(widget.items[k].correctText, style: const TextStyle(color: kGood, fontWeight: FontWeight.bold)),
                    ),
                  ]),
                  if (widget.items[k].explain != null) Text(widget.items[k].explain!, style: TextStyle(color: softText(context))),
                ]),
              ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () => Navigator.pop(context, results),
            child: const Text('پایان'),
          ),
        ]),
        if (pct >= 80) const Positioned.fill(child: Confetti()),
      ]),
    );
  }
}
