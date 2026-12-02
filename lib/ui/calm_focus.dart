import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'word_visual.dart';

/// "Calm session": one minute of guided breathing to settle the mind, then
/// seven words (due ones first) shown big with their picture, and a soft
/// summary. Stress-free learning: no timer, no score pressure.
class CalmFocusPage extends StatefulWidget {
  const CalmFocusPage({super.key});
  @override
  State<CalmFocusPage> createState() => _CalmFocusPageState();
}

class _CalmFocusPageState extends State<CalmFocusPage> {
  // phase 0 = breathing, 1 = words, 2 = done
  int phase = 0;
  int cycle = 0;
  String breathText = 'آماده شو...';
  double scale = 0.6;
  Timer? _t;
  late final List<Word> words = _pick();
  int i = 0;
  bool shown = false;
  int remembered = 0;

  static const int cycles = 3;

  @override
  void initState() {
    super.initState();
    _breathe();
  }

  @override
  void dispose() {
    _t?.cancel();
    Voice.stop();
    super.dispose();
  }

  List<Word> _pick() {
    final r = Random();
    final out = <Word>[];
    for (final id in Store.dueIds()) {
      final w = Vocab.byId[id];
      if (w != null) out.add(w);
      if (out.length >= 4) break;
    }
    for (final id in Store.stubborn()) {
      final w = Vocab.byId[id];
      if (w != null && !out.contains(w)) out.add(w);
      if (out.length >= 5) break;
    }
    final book = Vocab.books[Store.level.clamp(0, Vocab.books.length - 1)];
    final fresh = book.where((w) => !Store.known(w.id)).toList();
    final pool = fresh.isEmpty ? List<Word>.from(book) : fresh;
    // prefer words that have a picture symbol
    pool.sort((a, b) => (WordVisuals.hasEmoji(b) ? 1 : 0) - (WordVisuals.hasEmoji(a) ? 1 : 0));
    final top = pool.take(60).toList()..shuffle(r);
    for (final w in top) {
      if (out.length >= 7) break;
      if (!out.contains(w)) out.add(w);
    }
    return out;
  }

  Future<void> _breathe() async {
    for (cycle = 0; cycle < cycles && mounted && phase == 0; cycle++) {
      await _step('دم بگیر...', 1.0, 4);
      await _step('نگه دار...', 1.0, 2);
      await _step('آرام بازدم...', 0.6, 5);
    }
    if (mounted && phase == 0) _startWords();
  }

  Future<void> _step(String text, double s, int secs) async {
    if (!mounted || phase != 0) return;
    setState(() {
      breathText = text;
      scale = s;
    });
    final c = Completer<void>();
    _t = Timer(Duration(seconds: secs), c.complete);
    await c.future;
  }

  void _startWords() {
    _t?.cancel();
    setState(() {
      phase = 1;
      i = 0;
      shown = false;
    });
    if (words.isNotEmpty) Voice.say(words.first.en);
  }

  Future<void> _answer(bool ok) async {
    final w = words[i];
    Store.card(w.id).review(ok ? 2 : 0);
    if (ok) remembered++;
    if (i + 1 >= words.length) {
      Store.saveSrs();
      Store.bump('calm');
      await Store.addXp(5 + remembered * 2, skill: 'vocab');
      Store.refresh();
      setState(() => phase = 2);
      return;
    }
    setState(() {
      i++;
      shown = false;
    });
    Voice.say(words[i].en);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('جلسه آرام')),
      body: SafeArea(
        child: MaxWidth(
          560,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              child: phase == 0 ? _breath() : (phase == 1 ? _word() : _done()),
            ),
          ),
        ),
      ),
    );
  }

  Widget _breath() => Column(key: const ValueKey('b'), children: [
        const Spacer(),
        AnimatedScale(
          scale: scale,
          duration: Duration(seconds: breathText.startsWith('دم') ? 4 : (breathText.startsWith('آرام') ? 5 : 1)),
          curve: Curves.easeInOutSine,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(colors: [Color(0xFFE8D9F5), Color(0xFFB9A2EE), Color(0xFF6E58B8)]),
              boxShadow: [BoxShadow(color: kBrand.withAlpha(110), blurRadius: 60, spreadRadius: 6)],
            ),
          ),
        ),
        const SizedBox(height: 36),
        Text(breathText, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('نفس ${min(cycle + 1, cycles)} از $cycles • ذهنت را برای یادگیری آماده کن', style: TextStyle(color: softText(context))),
        const Spacer(),
        TextButton(onPressed: _startWords, child: const Text('رد شدن و شروع واژه‌ها')),
      ]);

  Widget _word() {
    if (words.isEmpty) return const Center(child: Text('واژه‌ای برای امروز نمانده \uD83C\uDF3F'));
    final w = words[i];
    return Column(key: ValueKey('w$i'), children: [
      LinearProgressIndicator(value: (i + 1) / words.length, minHeight: 6, borderRadius: BorderRadius.circular(6)),
      const Spacer(),
      WordArt(w, size: 300, height: 220, radius: 32),
      const SizedBox(height: 22),
      En(w.en, align: TextAlign.center, style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [SpeakButton(w.en, size: 30), SpeakButton(w.en, rate: 0.22, size: 30)]),
      const SizedBox(height: 6),
      AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
      ),
      const Spacer(),
      if (!shown)
        SizedBox(
          width: double.infinity,
          child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)), onPressed: () => setState(() => shown = true), child: const Text('نمایش معنی')),
        )
      else
        Row(children: [
          Expanded(
            child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)), onPressed: () => _answer(false), child: const Text('یادم نبود')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: kGood), onPressed: () => _answer(true), child: const Text('یادم بود')),
          ),
        ]),
    ]);
  }

  Widget _done() => Column(key: const ValueKey('d'), children: [
        const Spacer(),
        const Text('\uD83C\uDF3F', style: TextStyle(fontSize: 80)),
        const SizedBox(height: 12),
        const Text('آفرین، آرام و عمیق یاد گرفتی', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text('$remembered از ${words.length} واژه را به یاد داشتی. واژه‌های فراموش‌شده فردا دوباره به سراغت می‌آیند.',
            textAlign: TextAlign.center, style: TextStyle(color: softText(context), height: 1.7)),
        const Spacer(),
        SizedBox(
          width: double.infinity,
          child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)), onPressed: () => Navigator.pop(context), child: const Text('پایان')),
        ),
      ]);
}
