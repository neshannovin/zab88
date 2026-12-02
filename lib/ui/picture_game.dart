import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'word_visual.dart';

/// "Guess from the picture": the word's picture (photo / symbol / aura) is
/// shown, the learner picks the English word. Seeing before reading builds
/// a direct image → word link instead of translating through Persian.
class PictureGamePage extends StatefulWidget {
  const PictureGamePage({super.key});
  @override
  State<PictureGamePage> createState() => _PictureGamePageState();
}

class _PictureGamePageState extends State<PictureGamePage> {
  final r = Random();
  static const rounds = 10;
  late final List<Word> pool = _pool();
  late List<Word> deck;
  int i = 0, score = 0, streak = 0;
  List<Word> opts = [];
  Word? chosen;
  bool hint = false;

  List<Word> _pool() {
    final known = Store.srs.keys.where((k) => Vocab.byId.containsKey(k)).map((k) => Vocab.byId[k]!).toList();
    final base = [...known, ...Vocab.books[Store.level.clamp(0, Vocab.books.length - 1)]];
    final seen = <String>{};
    final withPic = base.where((w) => WordVisuals.hasEmoji(w) && seen.add(w.id)).toList();
    if (withPic.length >= 12) return withPic;
    return Vocab.all.where((w) => WordVisuals.hasEmoji(w)).toList();
  }

  @override
  void initState() {
    super.initState();
    deck = (List<Word>.from(pool)..shuffle(r)).take(rounds).toList();
    _round();
  }

  void _round() {
    final w = deck[i];
    final others = pool.where((x) => x.id != w.id && WordVisuals.emoji(x) != WordVisuals.emoji(w)).toList()..shuffle(r);
    opts = [w, ...others.take(3)]..shuffle(r);
    chosen = null;
    hint = false;
  }

  Future<void> _pick(Word o) async {
    if (chosen != null) return;
    final w = deck[i];
    final ok = o.id == w.id;
    setState(() => chosen = o);
    if (ok) {
      score++;
      streak++;
    } else {
      streak = 0;
    }
    Store.card(w.id).review(ok ? (hint ? 1 : 2) : 0);
    Voice.say(w.en);
    await Future.delayed(Duration(milliseconds: ok ? 1100 : 1900));
    if (!mounted) return;
    if (i + 1 >= deck.length) {
      Store.saveSrs();
      await showResult(context, correct: score, total: deck.length, skill: 'games', note: 'تصویر ← واژه، بدون ترجمه \uD83E\uDDE0');
      if (mounted) Navigator.pop(context);
      return;
    }
    setState(() {
      i++;
      _round();
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = deck[i];
    return Scaffold(
      appBar: AppBar(title: Text('حدس از روی تصویر • ${i + 1}/${deck.length}'), actions: [
        Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Pill('\u2B50 $score${streak >= 3 ? '  \uD83D\uDD25$streak' : ''}', color: kAccent))),
      ]),
      body: SafeArea(
        child: MaxWidth(
          560,
          child: ListView(padding: const EdgeInsets.all(18), children: [
            Center(child: WordArt(w, key: ValueKey(w.id), size: 320, height: 230, radius: 30)),
            const SizedBox(height: 10),
            Center(
              child: hint
                  ? Text(w.fa, style: TextStyle(color: softText(context), fontSize: 16))
                  : TextButton.icon(onPressed: () => setState(() => hint = true), icon: const Icon(Icons.lightbulb_outline_rounded), label: const Text('راهنما (معنی فارسی)')),
            ),
            const SizedBox(height: 6),
            for (final o in opts) _opt(o, w),
          ]),
        ),
      ),
    );
  }

  Widget _opt(Word o, Word answer) {
    Color? bg;
    if (chosen != null) {
      if (o.id == answer.id) {
        bg = kGood;
      } else if (o.id == chosen!.id) {
        bg = kBad;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: SoftCard(
        color: bg,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        onTap: () => _pick(o),
        child: Row(children: [
          Expanded(child: En(o.en, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: bg != null ? Colors.white : null))),
          if (chosen != null && o.id == answer.id) const Icon(Icons.check_circle_rounded, color: Colors.white),
        ]),
      ),
    );
  }
}
