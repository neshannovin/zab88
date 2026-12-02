import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/voice.dart';
import '../ui/common.dart';

/// =====================================================================
///  Live teaching tools that run inside an online class:
///   • live polls / quick quizzes / comprehension checks
///   • a shared countdown timer
///   • a random student picker (roulette)
///   • floating emoji reactions
///   • "spotlight" word cards with pronunciation
/// Everything is synced through the class signalling channel.
/// =====================================================================

class LivePoll {
  final String id;
  final String q;
  final List<String> opts;
  final int correct; // -1 = no correct answer (survey)
  bool open;
  bool reveal;
  final Map<String, int> votes; // voterId -> option
  final Map<String, String> voterNames;
  List<int>? finalCounts;
  LivePoll({required this.id, required this.q, required this.opts, this.correct = -1, this.open = true, this.reveal = false})
      : votes = {},
        voterNames = {};

  List<int> get counts {
    final c = List<int>.filled(opts.length, 0);
    for (final v in votes.values) {
      if (v >= 0 && v < c.length) c[v]++;
    }
    return c;
  }

  /// Counts to display: the teacher's authoritative numbers once revealed.
  List<int> get shown {
    final f = finalCounts;
    if (f != null && f.length == opts.length) return f;
    return counts;
  }
}

class Reaction {
  final String emoji, name;
  final double x;
  final int id;
  Reaction(this.emoji, this.name, this.x, this.id);
}

class PickState {
  final List<String> names;
  final int winner;
  final String winnerId;
  final int seed;
  PickState(this.names, this.winner, this.winnerId, this.seed);
  String get winnerName => winner >= 0 && winner < names.length ? names[winner] : '';
}

class WordCard {
  final String en, fa, ex;
  WordCard(this.en, this.fa, this.ex);
}

const reactionEmojis = <String>['\uD83D\uDC4F', '\u2764\uFE0F', '\uD83D\uDE02', '\uD83D\uDE2E', '\uD83D\uDC4D', '\uD83C\uDF89', '\uD83E\uDD14', '\uD83D\uDD25'];

class LiveTools extends ChangeNotifier {
  final String myId;
  final String myName;
  final bool teacher;
  void Function(Map<String, dynamic> m)? sender;

  LiveTools({required this.myId, required this.myName, required this.teacher});

  LivePoll? poll;
  int timerEnd = 0; // local epoch ms
  int timerTotal = 0; // seconds
  String timerLabel = '';
  PickState? pick;
  WordCard? card;
  final List<Reaction> reactions = [];
  int _rid = 0;
  bool _disposed = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _emit(Map<String, dynamic> m) => sender?.call(m);

  // ------------------------------------------------------------ teacher actions
  void startPoll(String q, List<String> opts, {int correct = -1}) {
    final id = 'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    poll = LivePoll(id: id, q: q, opts: opts, correct: correct);
    _emit({'t': 'poll', 'id': id, 'q': q, 'o': opts, 'c': correct});
    _changed();
  }

  void revealPoll() {
    final p = poll;
    if (p == null) return;
    p.reveal = true;
    p.open = false;
    _emit({'t': 'pollend', 'id': p.id, 'reveal': true, 'counts': p.counts});
    _changed();
  }

  void closePoll() {
    final p = poll;
    if (p != null) _emit({'t': 'pollclose', 'id': p.id});
    poll = null;
    _changed();
  }

  void startTimer(int seconds, {String label = ''}) {
    timerTotal = seconds;
    timerEnd = DateTime.now().millisecondsSinceEpoch + seconds * 1000;
    timerLabel = label;
    _emit({'t': 'timer', 'left': seconds, 'total': seconds, 'label': label});
    _changed();
  }

  void stopTimer() {
    timerEnd = 0;
    timerTotal = 0;
    _emit({'t': 'timer', 'left': 0, 'total': 0});
    _changed();
  }

  /// [people] = id -> name of students.
  void pickRandom(Map<String, String> people) {
    if (people.isEmpty) return;
    final ids = people.keys.toList();
    final names = ids.map((i) => people[i]!).toList();
    final w = Random.secure().nextInt(ids.length);
    final seed = Random().nextInt(1 << 30);
    pick = PickState(names, w, ids[w], seed);
    _emit({'t': 'pick', 'names': names, 'w': w, 'wid': ids[w], 'seed': seed});
    _changed();
  }

  /// Students can hide a finished poll locally.
  void dismissPoll() {
    poll = null;
    _changed();
  }

  void clearPick() {
    pick = null;
    _changed();
  }

  void showCard(String en, String fa, String ex) {
    card = WordCard(en, fa, ex);
    _emit({'t': 'card', 'en': en, 'fa': fa, 'ex': ex});
    _changed();
  }

  void hideCard({bool forAll = true}) {
    card = null;
    if (forAll && teacher) _emit({'t': 'card', 'en': ''});
    _changed();
  }

  // ------------------------------------------------------------ everyone
  void vote(int i) {
    final p = poll;
    if (p == null || !p.open) return;
    p.votes[myId] = i;
    p.voterNames[myId] = myName;
    _emit({'t': 'vote', 'id': p.id, 'v': i});
    _changed();
  }

  void react(String emoji) {
    _addReaction(emoji, myName);
    _emit({'t': 'react', 'e': emoji});
  }

  void _addReaction(String emoji, String name) {
    final r = Reaction(emoji, name, 0.08 + Random().nextDouble() * 0.84, _rid++);
    reactions.add(r);
    if (reactions.length > 30) reactions.removeAt(0);
    _changed();
    Future.delayed(const Duration(milliseconds: 3200), () {
      reactions.remove(r);
      _changed();
    });
  }

  /// Snapshot sent to late joiners by the teacher.
  List<Map<String, dynamic>> snapshot() {
    final out = <Map<String, dynamic>>[];
    final p = poll;
    if (p != null) {
      out.add({'t': 'poll', 'id': p.id, 'q': p.q, 'o': p.opts, 'c': p.correct});
      if (p.reveal) out.add({'t': 'pollend', 'id': p.id, 'reveal': true, 'counts': p.counts});
    }
    final left = ((timerEnd - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    if (timerEnd > 0 && left > 0) out.add({'t': 'timer', 'left': left, 'total': timerTotal, 'label': timerLabel});
    final c = card;
    if (c != null) out.add({'t': 'card', 'en': c.en, 'fa': c.fa, 'ex': c.ex});
    return out;
  }

  /// Returns true if the message belonged to the live tools.
  bool apply(Map<String, dynamic> d, {required String from, required String fromName, required bool fromTeacher}) {
    switch (d['t']) {
      case 'poll':
        if (!fromTeacher) return true;
        final opts = (d['o'] as List?)?.map((e) => '$e').toList() ?? <String>[];
        poll = LivePoll(id: (d['id'] as String?) ?? '', q: (d['q'] as String?) ?? '', opts: opts, correct: (d['c'] as num?)?.toInt() ?? -1);
        break;
      case 'vote':
        final p = poll;
        if (p == null || d['id'] != p.id) return true;
        final v = (d['v'] as num?)?.toInt() ?? -1;
        if (v < 0 || v >= p.opts.length) return true;
        p.votes[from] = v;
        p.voterNames[from] = fromName;
        break;
      case 'pollend':
        if (!fromTeacher) return true;
        final p = poll;
        if (p == null || d['id'] != p.id) return true;
        p.open = false;
        p.reveal = d['reveal'] == true;
        final counts = (d['counts'] as List?)?.map((e) => (e as num).toInt()).toList();
        if (counts != null) p.finalCounts = counts;
        break;
      case 'pollclose':
        if (!fromTeacher) return true;
        poll = null;
        break;
      case 'timer':
        if (!fromTeacher) return true;
        final left = (d['left'] as num?)?.toInt() ?? 0;
        timerTotal = (d['total'] as num?)?.toInt() ?? left;
        timerLabel = (d['label'] as String?) ?? '';
        timerEnd = left <= 0 ? 0 : DateTime.now().millisecondsSinceEpoch + left * 1000;
        break;
      case 'pick':
        if (!fromTeacher) return true;
        final names = (d['names'] as List?)?.map((e) => '$e').toList() ?? <String>[];
        pick = PickState(names, (d['w'] as num?)?.toInt() ?? 0, (d['wid'] as String?) ?? '', (d['seed'] as num?)?.toInt() ?? 0);
        break;
      case 'react':
        final e = d['e'];
        if (e is String && reactionEmojis.contains(e)) _addReaction(e, fromName);
        return true;
      case 'card':
        if (!fromTeacher) return true;
        final en = (d['en'] as String?) ?? '';
        if (en.isEmpty) {
          card = null;
        } else {
          card = WordCard(en, (d['fa'] as String?) ?? '', (d['ex'] as String?) ?? '');
          Voice.say(en);
        }
        break;
      default:
        return false;
    }
    _changed();
    return true;
  }
}

// =====================================================================
//  Overlay widgets
// =====================================================================

/// Everything that floats over the class stage.
class LiveOverlay extends StatelessWidget {
  final LiveTools tools;
  const LiveOverlay({super.key, required this.tools});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: tools,
      builder: (context, _) {
        return Stack(children: [
          // reactions
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, cons) => Stack(children: [
                  for (final r in tools.reactions) _FloatingReaction(key: ValueKey(r.id), r: r, width: cons.maxWidth, height: cons.maxHeight),
                ]),
              ),
            ),
          ),
          if (tools.timerEnd > 0)
            Positioned(top: 8, left: 0, right: 0, child: Center(child: _TimerChip(tools: tools))),
          if (tools.card != null)
            Positioned(top: 56, left: 12, right: 12, child: Center(child: _WordCardView(tools: tools))),
          if (tools.poll != null)
            Positioned(bottom: 10, left: 10, right: 10, child: Center(child: _PollCard(tools: tools))),
          if (tools.pick != null)
            Positioned.fill(child: _PickerOverlay(key: ValueKey(tools.pick!.seed), tools: tools)),
        ]);
      },
    );
  }
}

class _FloatingReaction extends StatelessWidget {
  final Reaction r;
  final double width, height;
  const _FloatingReaction({super.key, required this.r, required this.width, required this.height});
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 3000),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        final y = height - 60 - t * height * 0.75;
        final wobble = sin(t * pi * 4 + r.id) * 14;
        return Positioned(
          left: r.x * width + wobble,
          top: y,
          child: Opacity(
            opacity: (1 - t).clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.7 + t * 0.7, child: child),
          ),
        );
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(r.emoji, style: const TextStyle(fontSize: 38)),
        if (r.name.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
            child: Text(r.name, style: const TextStyle(color: Colors.white, fontSize: 10)),
          ),
      ]),
    );
  }
}

class _TimerChip extends StatefulWidget {
  final LiveTools tools;
  const _TimerChip({required this.tools});
  @override
  State<_TimerChip> createState() => _TimerChipState();
}

class _TimerChipState extends State<_TimerChip> {
  Timer? t;
  bool _announced = false;
  int _end = 0;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tl = widget.tools;
    if (_end != tl.timerEnd) {
      _end = tl.timerEnd;
      _announced = false;
    }
    final leftMs = tl.timerEnd - DateTime.now().millisecondsSinceEpoch;
    if (leftMs < -8000 && !tl.teacher) return const SizedBox.shrink();
    final left = max(0, (leftMs / 1000).ceil());
    final done = left <= 0;
    if (done && !_announced) {
      _announced = true;
      Voice.say("Time's up!");
    }
    final frac = tl.timerTotal <= 0 ? 0.0 : (left / tl.timerTotal).clamp(0.0, 1.0);
    final urgent = left <= 10;
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: done ? const [kBad, kPink] : (urgent ? kSunset : kNight)),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: (done ? kBad : kBrand).withAlpha(110), blurRadius: 18)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 30,
            height: 30,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: frac, strokeWidth: 3.5, color: Colors.white, backgroundColor: Colors.white24),
              Icon(done ? Icons.alarm_on_rounded : Icons.timer_rounded, color: Colors.white, size: 16),
            ]),
          ),
          const SizedBox(width: 10),
          Text(
            done ? 'زمان تمام شد!' : '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          if (tl.timerLabel.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(tl.timerLabel, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
          if (tl.teacher) ...[
            const SizedBox(width: 6),
            InkWell(onTap: tl.stopTimer, child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18)),
          ],
        ]),
      ),
    );
  }
}

class _WordCardView extends StatelessWidget {
  final LiveTools tools;
  const _WordCardView({required this.tools});
  @override
  Widget build(BuildContext context) {
    final c = tools.card!;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.8, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.elasticOut,
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: kAurora, begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [BoxShadow(color: kBrand.withAlpha(120), blurRadius: 30, offset: const Offset(0, 12))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Text('\uD83D\uDD26 کارت واژه استاد', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const Spacer(),
              InkWell(onTap: () => tools.hideCard(forAll: tools.teacher), child: const Icon(Icons.close_rounded, color: Colors.white70)),
            ]),
            const SizedBox(height: 6),
            Text(c.en, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
            if (c.fa.isNotEmpty) Text(c.fa, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            if (c.ex.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(14)),
                child: Text(c.ex, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15, fontStyle: FontStyle.italic)),
              ),
            ],
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.tonalIcon(onPressed: () => Voice.say(c.en), icon: const Icon(Icons.volume_up_rounded), label: const Text('تلفظ')),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(onPressed: () => Voice.say(c.en, rate: 0.25), icon: const Icon(Icons.slow_motion_video_rounded), label: const Text('آهسته')),
              if (c.ex.isNotEmpty) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(onPressed: () => Voice.say(c.ex), icon: const Icon(Icons.record_voice_over_rounded), label: const Text('مثال')),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

class _PollCard extends StatelessWidget {
  final LiveTools tools;
  const _PollCard({required this.tools});

  @override
  Widget build(BuildContext context) {
    final p = tools.poll!;
    final counts = p.shown;
    final total = max(1, counts.fold<int>(0, (a, b) => a + b));
    final showResults = tools.teacher || p.reveal;
    final mine = p.votes[tools.myId];
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xF21E1B2E),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kBrand2.withAlpha(120)),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(p.open ? Icons.how_to_vote_rounded : Icons.bar_chart_rounded, color: kAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(p.q, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
            ),
            if (tools.teacher) Pill('${p.votes.length} رأی', color: kGood),
            if (!tools.teacher && !p.open) InkWell(onTap: tools.dismissPoll, child: const Icon(Icons.close_rounded, color: Colors.white70)),
          ]),
          const SizedBox(height: 10),
          for (var i = 0; i < p.opts.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: (!tools.teacher && p.open) ? () => tools.vote(i) : null,
                child: Stack(children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 400),
                          widthFactor: showResults ? counts[i] / total : 0,
                          heightFactor: 1,
                          child: Container(
                            color: (p.reveal && p.correct == i ? kGood : kBrand).withAlpha(p.reveal && p.correct == i ? 170 : 110),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: mine == i ? kAccent : Colors.white24, width: mine == i ? 2 : 1),
                    ),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: mine == i ? kAccent : Colors.white24,
                        child: Text(String.fromCharCode(65 + i), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(p.opts[i], style: const TextStyle(color: Colors.white, fontSize: 14))),
                      if (p.reveal && p.correct == i) const Icon(Icons.check_circle_rounded, color: kGood, size: 20),
                      if (showResults) Text('  ${counts[i]} • ${(counts[i] * 100 / total).round()}٪', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 6),
          if (tools.teacher)
            Row(children: [
              if (p.open)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: tools.revealPoll,
                    icon: const Icon(Icons.visibility_rounded),
                    label: Text(p.correct >= 0 ? 'پایان و نمایش جواب' : 'پایان و نمایش نتایج'),
                  ),
                ),
              if (p.open) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: tools.closePoll,
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('بستن برای همه'),
                ),
              ),
            ])
          else
            Text(
              p.open
                  ? (mine == null ? 'گزینه‌ات را انتخاب کن' : 'رأی تو ثبت شد ✓ (می‌توانی تغییرش بدهی)')
                  : (p.reveal && p.correct >= 0 ? (mine == p.correct ? '\uD83C\uDF89 آفرین! درست جواب دادی' : 'پاسخ درست سبز شده است') : 'نظرسنجی بسته شد'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
        ]),
      ),
    );
  }
}

class _PickerOverlay extends StatefulWidget {
  final LiveTools tools;
  const _PickerOverlay({super.key, required this.tools});
  @override
  State<_PickerOverlay> createState() => _PickerOverlayState();
}

class _PickerOverlayState extends State<_PickerOverlay> {
  int idx = 0;
  bool done = false;
  Timer? t;
  int step = 0;
  int total = 0;

  @override
  void initState() {
    super.initState();
    final p = widget.tools.pick!;
    final n = p.names.length;
    if (n == 0) {
      done = true;
      return;
    }
    final rnd = Random(p.seed);
    idx = rnd.nextInt(n);
    // after exactly [total] steps the roulette lands on the winner
    total = 26 + (((p.winner - (idx + 26)) % n) + n) % n;
    _tick();
  }

  void _tick() {
    final p = widget.tools.pick;
    if (p == null || p.names.isEmpty) return;
    if (step >= total) {
      setState(() => done = true);
      return;
    }
    final f = step / max(1, total);
    final delay = (40 + f * f * 420).round();
    t = Timer(Duration(milliseconds: delay), () {
      if (!mounted) return;
      step++;
      setState(() => idx = (idx + 1) % p.names.length);
      _tick();
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.tools.pick!;
    final me = p.winnerId == widget.tools.myId && done;
    final name = p.names.isEmpty ? '' : p.names[idx.clamp(0, p.names.length - 1)];
    return GestureDetector(
      onTap: done ? widget.tools.clearPick : null,
      child: Container(
        color: Colors.black.withAlpha(120),
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: done ? (me ? kSunset : kMint) : kNight),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [BoxShadow(color: (done ? kAccent : kBrand).withAlpha(140), blurRadius: done ? 50 : 20, spreadRadius: done ? 6 : 0)],
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(done ? (me ? '\uD83C\uDFAF نوبت توست!' : '\uD83C\uDFAF انتخاب شد') : '\uD83C\uDFB2 انتخاب تصادفی...', style: const TextStyle(color: Colors.white70, fontSize: 14)),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 90),
                child: Text(name, key: ValueKey('$idx$done'), style: TextStyle(color: Colors.white, fontSize: done ? 40 : 32, fontWeight: FontWeight.w900)),
              ),
              if (done) ...[
                const SizedBox(height: 8),
                const Text('برای بستن لمس کنید', style: TextStyle(color: Colors.white60, fontSize: 11)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
//  Teacher composer dialogs
// =====================================================================
Future<void> showPollComposer(BuildContext context, LiveTools tools) async {
  final q = TextEditingController();
  final opts = List.generate(4, (_) => TextEditingController());
  var correct = -1;
  var preset = 'custom';
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) {
        void applyPreset(String p) {
          preset = p;
          for (final o in opts) {
            o.clear();
          }
          correct = -1;
          switch (p) {
            case 'tf':
              opts[0].text = 'True ✅';
              opts[1].text = 'False ❌';
              break;
            case 'abcd':
              for (var i = 0; i < 4; i++) {
                opts[i].text = String.fromCharCode(65 + i);
              }
              break;
            case 'check':
              q.text = q.text.isEmpty ? 'متوجه شدید؟' : q.text;
              opts[0].text = '\uD83D\uDC4D کاملاً متوجه شدم';
              opts[1].text = '\uD83E\uDD14 تقریباً';
              opts[2].text = '\uD83D\uDE35 نه، دوباره توضیح بدهید';
              break;
            case 'mood':
              q.text = q.text.isEmpty ? 'How do you feel today?' : q.text;
              opts[0].text = '\uD83D\uDE04 Great';
              opts[1].text = '\uD83D\uDE42 Good';
              opts[2].text = '\uD83D\uDE10 OK';
              opts[3].text = '\uD83D\uDE34 Tired';
              break;
          }
          setD(() {});
        }

        return AlertDialog(
          title: const Text('نظرسنجی / آزمونک زنده'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in const [
                    ['custom', 'سفارشی'],
                    ['tf', 'درست / غلط'],
                    ['abcd', 'A B C D'],
                    ['check', 'سنجش فهم'],
                    ['mood', 'حال کلاس'],
                  ])
                    ChoiceChip(label: Text(e[1]), selected: preset == e[0], onSelected: (_) => applyPreset(e[0])),
                ]),
                const SizedBox(height: 10),
                TextField(controller: q, maxLines: 2, minLines: 1, decoration: const InputDecoration(labelText: 'سؤال')),
                const SizedBox(height: 8),
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: TextField(controller: opts[i], decoration: InputDecoration(labelText: 'گزینه ${String.fromCharCode(65 + i)}'))),
                      IconButton(
                        tooltip: 'پاسخ درست',
                        onPressed: () => setD(() => correct = correct == i ? -1 : i),
                        icon: Icon(correct == i ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: correct == i ? kGood : null),
                      ),
                    ]),
                  ),
                const SizedBox(height: 4),
                Text(correct >= 0 ? 'پاسخ درست: ${String.fromCharCode(65 + correct)}' : 'بدون پاسخ درست (نظرسنجی)', style: TextStyle(color: softText(context), fontSize: 12)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: () {
                final list = <String>[];
                var cor = -1;
                for (var i = 0; i < 4; i++) {
                  final t = opts[i].text.trim();
                  if (t.isEmpty) continue;
                  if (i == correct) cor = list.length;
                  list.add(t);
                }
                if (q.text.trim().isEmpty || list.length < 2) {
                  toast(context, 'سؤال و حداقل دو گزینه لازم است');
                  return;
                }
                tools.startPoll(q.text.trim(), list, correct: cor);
                Navigator.pop(c);
              },
              icon: const Icon(Icons.send_rounded),
              label: const Text('شروع'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> showTimerComposer(BuildContext context, LiveTools tools) async {
  final label = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('تایمر کلاس'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: label, decoration: const InputDecoration(labelText: 'برچسب (اختیاری)', hintText: 'مثلاً: Speaking task')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in const [30, 60, 120, 180, 300, 600, 900])
              ActionChip(
                avatar: const Icon(Icons.timer_outlined, size: 18),
                label: Text(s < 60 ? '$s ثانیه' : '${s ~/ 60} دقیقه'),
                onPressed: () {
                  tools.startTimer(s, label: label.text.trim());
                  Navigator.pop(c);
                },
              ),
          ]),
        ]),
      ),
      actions: [
        if (tools.timerEnd > 0)
          TextButton(
            onPressed: () {
              tools.stopTimer();
              Navigator.pop(c);
            },
            child: const Text('توقف تایمر'),
          ),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن')),
      ],
    ),
  );
}

Future<void> showCardComposer(BuildContext context, LiveTools tools) async {
  final en = TextEditingController(), fa = TextEditingController(), ex = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('کارت واژه برای همه'),
      content: SizedBox(
        width: 440,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: en, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'واژه یا عبارت انگلیسی')),
          const SizedBox(height: 8),
          TextField(controller: fa, decoration: const InputDecoration(labelText: 'معنی فارسی')),
          const SizedBox(height: 8),
          TextField(controller: ex, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'جمله مثال (اختیاری)')),
          const SizedBox(height: 8),
          Text('روی دستگاه همه دانش‌آموزان نمایش داده و خودکار تلفظ می‌شود.', style: TextStyle(color: softText(context), fontSize: 12)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('انصراف')),
        FilledButton.icon(
          onPressed: () {
            if (en.text.trim().isEmpty) return;
            tools.showCard(en.text.trim(), fa.text.trim(), ex.text.trim());
            Navigator.pop(c);
          },
          icon: const Icon(Icons.campaign_rounded),
          label: const Text('نمایش'),
        ),
      ],
    ),
  );
}
