import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/content.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'quiz.dart';

List<QItem> storyQuiz(Story s) => [
      for (final m in s.quiz) QItem.mcq(prompt: m.q, opts: m.o),
    ];

class ReadingHub extends StatelessWidget {
  const ReadingHub({super.key});

  /// Choose the missing word in a story sentence (reading cloze).
  static List<QItem> cloze({int n = 10}) {
    final r = Random();
    final lv = Store.level;
    final lines = [
      for (final s in Content.stories)
        if ((s.level - lv).abs() <= 1) ...s.lines,
    ]..shuffle(r);
    final out = <QItem>[];
    for (final l in lines) {
      if (out.length >= n) break;
      final words = l.en.split(' ');
      final idx = <int>[
        for (var k = 0; k < words.length; k++)
          if (Vocab.byId.containsKey(words[k].toLowerCase().replaceAll(RegExp(r'[^a-z]'), ''))) k,
      ];
      if (idx.isEmpty) continue;
      final k = idx[r.nextInt(idx.length)];
      final clean = words[k].toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      final w = Vocab.byId[clean]!;
      final shown = [...words]..[k] = words[k].toLowerCase().replaceAll(clean, '______');
      out.add(QItem.mcq(sub: 'کدام کلمه جای خالی را پر می‌کند؟ (${l.fa})', prompt: shown.join(' '), opts: [clean, ...Vocab.distractorsEn(w, 3, r).map((e) => e.toLowerCase())], r: r));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) => Scaffold(
        appBar: AppBar(title: const Text('خواندن')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          HeroHeader(
            title: 'Reading',
            subtitle: 'هر کلمه را لمس کن تا معنی‌اش را ببینی. پخش صوتی، متن را کلمه‌به‌کلمه هایلایت می‌کند.',
            icon: Icons.menu_book_rounded,
            colors: skillColors['reading']!,
            bottom: Text('${Store.doneCount('read_')} داستان خوانده شده • ${Store.skillXp('reading')} XP', style: const TextStyle(color: Colors.white)),
          ),
          FadeIn(index: 0, child: MenuTile(icon: Icons.bolt_rounded, color: kAccent, title: 'تندخوانی (RSVP)', subtitle: 'نمایش کلمه‌به‌کلمه با سرعت قابل تنظیم', onTap: () => push(context, const RsvpPicker()))),
          FadeIn(index: 1, child: MenuTile(icon: Icons.space_bar_rounded, color: kTeal, title: 'جای خالی متنی', subtitle: 'کلمه مناسب را در جمله‌های داستان پیدا کن', badge: 'جدید', onTap: () => push(context, QuizRunner(title: 'جای خالی', items: cloze(), skill: 'reading')))),
          FadeIn(index: 2, child: MenuTile(icon: Icons.low_priority_rounded, color: kBrand, title: 'مرتب‌سازی داستان', subtitle: 'جمله‌های درهم داستان را به ترتیب درست بچین', badge: 'جدید', onTap: () => push(context, const StoryOrderPicker()))),
          const SectionTitle('داستان‌های درجه‌بندی‌شده'),
          for (var i = 0; i < Content.stories.length; i++)
            FadeIn(
              index: i + 3,
              child: MenuTile(
                icon: Store.done('read_${Content.stories[i].id}') ? Icons.check_rounded : Icons.menu_book_rounded,
                color: Store.done('read_${Content.stories[i].id}') ? kGood : kTeal,
                title: '${Content.stories[i].title}  •  ${Content.stories[i].titleFa}',
                subtitle: 'سطح ${Store.levelName(Content.stories[i].level)}',
                onTap: () => push(context, Reader(story: Content.stories[i])),
              ),
            ),
        ]),
      ),
    );
  }
}

class StoryOrderPicker extends StatelessWidget {
  const StoryOrderPicker({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مرتب‌سازی داستان')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const InfoBox('جمله‌ها را با نگه داشتن و کشیدن جابه‌جا کن تا داستان به ترتیب درست دربیاید. این تمرین درک «انسجام متن» و کلمات ربط را تقویت می‌کند.'),
          for (final s in Content.stories)
            MenuTile(icon: Icons.low_priority_rounded, title: s.title, subtitle: 'سطح ${Store.levelName(s.level)}', onTap: () => push(context, StoryOrderGame(story: s))),
        ]),
      );
}

class StoryOrderGame extends StatefulWidget {
  final Story story;
  const StoryOrderGame({super.key, required this.story});
  @override
  State<StoryOrderGame> createState() => _StoryOrderGameState();
}

class _StoryOrderGameState extends State<StoryOrderGame> {
  late List<int> order;
  bool checked = false;

  @override
  void initState() {
    super.initState();
    order = List<int>.generate(widget.story.lines.length, (i) => i)..shuffle(Random());
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.story.lines;
    final correct = [for (var k = 0; k < order.length; k++) if (order[k] == k) k].length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.story.title)),
      body: Column(children: [
        Expanded(
          child: ReorderableListView(
            padding: const EdgeInsets.all(14),
            onReorder: (a, b) {
              if (checked) return;
              setState(() {
                if (b > a) b--;
                final x = order.removeAt(a);
                order.insert(b, x);
              });
            },
            children: [
              for (var k = 0; k < order.length; k++)
                Container(
                  key: ValueKey(order[k]),
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: checked ? (order[k] == k ? kGood.withAlpha(35) : kBad.withAlpha(35)) : cardColor(context),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: softShadow(context),
                  ),
                  child: Row(children: [
                    CircleAvatar(radius: 14, backgroundColor: kTeal, child: Text('${k + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                    const SizedBox(width: 10),
                    Expanded(child: En(lines[order[k]].en, style: const TextStyle(fontSize: 15.5, height: 1.4))),
                    const Icon(Icons.drag_handle_rounded),
                  ]),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: () async {
                if (!checked) {
                  setState(() => checked = true);
                  return;
                }
                await showResult(context, correct: correct, total: order.length, skill: 'reading');
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(checked ? 'نتیجه: $correct از ${order.length} — پایان' : 'بررسی ترتیب'),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Tok {
  final String text;
  final int start;
  final int line;
  _Tok(this.text, this.start, this.line);
}

/// Interactive reader: tap-to-translate, read-along highlighting, reading speed.
class Reader extends StatefulWidget {
  final Story story;
  final bool listenMode; // hide text first (listening practice)
  final bool embedded; // used inside TPRS flow (no quiz at end)
  const Reader({super.key, required this.story, this.listenMode = false, this.embedded = false});
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  late final String full;
  final toks = <_Tok>[];
  int current = -1;
  bool showFa = false;
  late bool hidden;
  final sw = Stopwatch();

  @override
  void initState() {
    super.initState();
    hidden = widget.listenMode;
    final buf = StringBuffer();
    for (var l = 0; l < widget.story.lines.length; l++) {
      if (l > 0) buf.write(' ');
      for (final w in widget.story.lines[l].en.split(' ')) {
        if (w.isEmpty) continue;
        if (buf.isNotEmpty && !buf.toString().endsWith(' ')) buf.write(' ');
        toks.add(_Tok(w, buf.length, l));
        buf.write(w);
      }
    }
    full = buf.toString();
    Voice.onProgress = (s, e) {
      if (!mounted) return;
      var idx = -1;
      for (var k = 0; k < toks.length; k++) {
        if (toks[k].start <= s) idx = k;
      }
      setState(() => current = idx);
    };
    sw.start();
  }

  @override
  void dispose() {
    Voice.onProgress = null;
    Voice.stop();
    super.dispose();
  }

  Future<void> _play({double? rate}) async {
    await Voice.say(full, rate: rate);
    if (mounted) setState(() => current = -1);
  }

  void _tapWord(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^A-Za-z\x27\-]'), '');
    final fa = Vocab.lookup(clean);
    final w = Vocab.byId[clean.toLowerCase()];
    Voice.say(clean);
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: En(clean, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
            SpeakButton(clean),
            SpeakButton(clean, rate: 0.25),
          ]),
          const SizedBox(height: 6),
          Text(fa ?? 'معنی این کلمه در دیکشنری داخلی نیست؛ از ترجمه جمله کمک بگیر.', style: const TextStyle(fontSize: 19)),
          const SizedBox(height: 14),
          if (w != null)
            FilledButton.icon(
              onPressed: () {
                Store.card(w.id);
                Store.saveSrs();
                Store.refresh();
                Navigator.pop(c);
                toast(context, '«${w.en}» به جعبه مرور اضافه شد');
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('افزودن به جعبه مرور (لایتنر هوشمند)'),
            ),
        ]),
      ),
    );
  }

  Future<void> _finish() async {
    sw.stop();
    final mins = max(sw.elapsedMilliseconds / 60000.0, 0.1);
    final wpm = (toks.length / mins).round();
    Store.markDone('read_${widget.story.id}');
    if (widget.embedded) {
      Navigator.pop(context);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('سرعت خواندن تو'),
        content: Text('$wpm کلمه در دقیقه\n\n(میانگین خواننده بومی ≈ ۲۰۰ تا ۲۵۰). حالا سؤال‌های درک مطلب را جواب بده.', textAlign: TextAlign.center),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('سؤال‌ها'))],
      ),
    );
    if (!mounted) return;
    await push(context, QuizRunner(title: 'درک مطلب: ${widget.story.title}', items: storyQuiz(widget.story), skill: widget.listenMode ? 'listening' : 'reading'));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.story;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.titleFa),
        actions: [
          IconButton(
            tooltip: 'ترجمه فارسی',
            icon: Icon(showFa ? Icons.translate_rounded : Icons.g_translate_outlined),
            onPressed: () => setState(() => showFa = !showFa),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        En(s.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        Text('سطح ${Store.levelName(s.level)} • ${toks.length} کلمه', style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 10),
        Row(children: [
          FilledButton.icon(onPressed: () => _play(), icon: const Icon(Icons.play_arrow_rounded), label: const Text('پخش')),
          const SizedBox(width: 8),
          OutlinedButton.icon(onPressed: () => _play(rate: 0.3), icon: const Icon(Icons.slow_motion_video_rounded), label: const Text('آهسته')),
          const SizedBox(width: 8),
          IconButton(onPressed: () => Voice.stop(), icon: const Icon(Icons.stop_rounded)),
        ]),
        if (widget.listenMode)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: !hidden,
            onChanged: (v) => setState(() => hidden = !v),
            title: const Text('نمایش متن'),
            subtitle: const Text('اول فقط گوش کن؛ بعد متن را نشان بده'),
          ),
        const SizedBox(height: 12),
        if (!hidden)
          for (var l = 0; l < s.lines.length; l++) ...[
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(children: [
                for (var k = 0; k < toks.length; k++)
                  if (toks[k].line == l)
                    GestureDetector(
                      onTap: () => _tapWord(toks[k].text),
                      child: Container(
                        margin: const EdgeInsets.only(right: 5, bottom: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                        decoration: BoxDecoration(
                          color: k == current ? kAccent.withAlpha(120) : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(toks[k].text, style: const TextStyle(fontSize: 19, height: 1.5)),
                      ),
                    ),
              ]),
            ),
            if (showFa)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(s.lines[l].fa, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 14.5)),
              ),
            const SizedBox(height: 6),
          ],
        if (hidden)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Icon(Icons.headphones_rounded, size: 90, color: kBrand)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _finish,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(widget.embedded ? 'ادامه' : 'تمام کردم؛ برو به سؤال‌ها'),
        ),
      ]),
    );
  }
}

class RsvpPicker extends StatelessWidget {
  const RsvpPicker({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تندخوانی RSVP')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const InfoBox('در تندخوانی RSVP چشم حرکت نمی‌کند و کلمات یکی‌یکی در مرکز صفحه ظاهر می‌شوند؛ این کار عادت «ترجمه ذهنی کلمه‌به‌کلمه» را می‌شکند و مغز را وادار می‌کند مستقیم به انگلیسی فکر کند.'),
          for (final s in Content.stories)
            MenuTile(icon: Icons.speed_rounded, title: s.title, subtitle: 'سطح ${Store.levelName(s.level)}', onTap: () => push(context, RsvpPage(story: s))),
        ]),
      );
}

class RsvpPage extends StatefulWidget {
  final Story story;
  const RsvpPage({super.key, required this.story});
  @override
  State<RsvpPage> createState() => _RsvpPageState();
}

class _RsvpPageState extends State<RsvpPage> {
  late final List<String> words = widget.story.text.split(' ').where((e) => e.isNotEmpty).toList();
  int i = 0;
  double wpm = 180;
  Timer? t;
  bool running = false;

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (running) {
      t?.cancel();
      setState(() => running = false);
      return;
    }
    if (i >= words.length) i = 0;
    setState(() => running = true);
    _schedule();
  }

  void _schedule() {
    final w = words[i];
    var ms = 60000 / wpm;
    if (w.endsWith('.') || w.endsWith(',') || w.endsWith('!') || w.endsWith('?') || w.endsWith(':')) ms *= 1.8;
    t = Timer(Duration(milliseconds: ms.round()), () {
      if (!mounted) return;
      if (i + 1 >= words.length) {
        setState(() => running = false);
        _done();
        return;
      }
      setState(() => i++);
      _schedule();
    });
  }

  Future<void> _done() async {
    await push(context, QuizRunner(title: 'درک مطلب', items: storyQuiz(widget.story), skill: 'reading'));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = words[min(i, words.length - 1)];
    final int maxPivot = w.isEmpty ? 0 : w.length - 1;
    final int pivot = min<int>(w.length ~/ 3, maxPivot);
    return Scaffold(
      appBar: AppBar(title: Text(widget.story.title)),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          LinearProgressIndicator(value: (i + 1) / words.length),
          const Spacer(),
          Directionality(
            textDirection: TextDirection.ltr,
            child: RichText(
              text: TextSpan(style: TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface), children: [
                TextSpan(text: w.substring(0, pivot)),
                TextSpan(text: w.isEmpty ? '' : w.substring(pivot, pivot + 1), style: const TextStyle(color: kBad)),
                TextSpan(text: w.isEmpty ? '' : w.substring(pivot + 1)),
              ]),
            ),
          ),
          const Spacer(),
          Text('سرعت: ${wpm.round()} کلمه در دقیقه'),
          Slider(value: wpm, min: 100, max: 600, divisions: 25, label: '${wpm.round()}', onChanged: (v) => setState(() => wpm = v)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: _toggle,
              icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
              label: Text(running ? 'توقف' : 'شروع'),
            ),
          ),
        ]),
      ),
    );
  }
}
