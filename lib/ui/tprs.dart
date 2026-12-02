import 'dart:math';
import 'package:flutter/material.dart';
import '../core/match.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/content.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'quiz.dart';
import 'reading.dart';

class TprsHub extends StatelessWidget {
  const TprsHub({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('داستان‌گویی TPRS')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const HeroHeader(
          title: 'داستان‌گویی TPRS',
          subtitle: 'مغز زبان را از «ورودی قابل‌فهمِ تکراری» یاد می‌گیرد: ۱) تثبیت معنا با حرکت ۲) پرسش چرخشی ۳) خواندن کامل ۴) بازگویی با صدای خودت',
          icon: Icons.auto_stories_rounded,
          colors: kNight,
        ),
        for (final s in Content.stories)
          MenuTile(
            icon: Store.done('tprs_${s.id}') ? Icons.verified_rounded : Icons.auto_stories_rounded,
            color: Store.done('tprs_${s.id}') ? kGood : (s.level <= Store.level ? kBrand : Colors.blueGrey),
            title: '${s.titleFa}  •  ${s.title}',
            subtitle: 'سطح ${Store.levelName(s.level)} — ${s.words.map((w) => w[0]).join('، ')}',
            onTap: () => push(context, TprsSession(story: s)),
          ),
      ]),
    );
  }
}

class _CQ {
  final String text;
  final List<String> options;
  final int answer;
  final String? after; // spoken/shown after answering (e.g. correction)
  _CQ(this.text, this.options, this.answer, [this.after]);
}

class TprsSession extends StatefulWidget {
  final Story story;
  final void Function(int correct, int total, String retell)? onComplete;
  const TprsSession({super.key, required this.story, this.onComplete});
  @override
  State<TprsSession> createState() => _TprsSessionState();
}

class _TprsSessionState extends State<TprsSession> {
  final r = Random();
  int phase = 0; // 0 meaning, 1 circling, 2 retell
  int line = 0;
  int qi = 0;
  int? picked;
  int correct = 0, total = 0;
  bool hideText = false;
  late List<_CQ> qs;
  String retellText = '';
  final retellCtrl = TextEditingController();

  Story get s => widget.story;
  StoryLine get l => s.lines[line];

  @override
  void initState() {
    super.initState();
    qs = _circle(s.lines[0]);
  }

  @override
  void dispose() {
    retellCtrl.dispose();
    Voice.stop();
    Voice.stopListening();
    super.dispose();
  }

  /// The circling engine: builds yes / either-or / no / wh questions from one annotated sentence.
  List<_CQ> _circle(StoryLine x) {
    final first = r.nextBool();
    final either = x.yn.replaceFirst(x.key, first ? '${x.key} or ${x.alt}' : '${x.alt} or ${x.key}');
    final no = x.yn.replaceFirst(x.key, x.alt);
    final whOpts = [x.key, x.alt, x.x]..shuffle(r);
    final eo = first ? [x.key, x.alt] : [x.alt, x.key];
    return [
      _CQ(x.yn, ['Yes', 'No'], 0),
      _CQ(either, eo, eo.indexOf(x.key)),
      _CQ(no, ['Yes', 'No'], 1, 'No! Not ${x.alt}. ${x.key[0].toUpperCase()}${x.key.substring(1)}!'),
      _CQ(x.wh, whOpts, whOpts.indexOf(x.key)),
    ];
  }

  Future<void> _sayLineThenQ() async {
    await Voice.say(l.en);
    if (!mounted) return;
    await Voice.say(qs[qi].text);
  }

  Future<void> _answer(int k) async {
    if (picked != null) return;
    final q = qs[qi];
    setState(() {
      picked = k;
      total++;
      if (k == q.answer) correct++;
    });
    if (q.after != null) {
      await Voice.say(q.after!);
    } else {
      await Voice.say(k == q.answer ? 'Yes! ${q.options[q.answer]}.' : 'Hmm. ${q.options[q.answer]}.');
    }
  }

  Future<void> _voiceAnswer() async {
    if (Voice.listening.value) {
      await Voice.stopListening();
      return;
    }
    final ok = await Voice.listen((w, fin) {
      if (!fin || !mounted) return;
      final opts = qs[qi].options;
      var best = -1;
      var bs = 0.0;
      for (var k = 0; k < opts.length; k++) {
        final sc = max(TextMatch.similarity(w, opts[k]), TextMatch.alignScore(opts[k], w));
        if (sc > bs) {
          bs = sc;
          best = k;
        }
      }
      if (best >= 0 && bs >= 0.5) {
        _answer(best);
      } else {
        toast(context, 'متوجه نشدم: «$w» — دوباره بگو یا گزینه را لمس کن');
      }
    }, listenFor: const Duration(seconds: 8), pauseFor: const Duration(seconds: 2));
    if (!ok && mounted) toast(context, Voice.sttFailText('تشخیص گفتار در دسترس نیست؛ گزینه را لمس کن.'));
  }

  void _nextQ() {
    if (qi + 1 < qs.length) {
      setState(() {
        qi++;
        picked = null;
      });
      Voice.say(qs[qi].text);
      return;
    }
    if (line + 1 < s.lines.length) {
      setState(() {
        line++;
        qi = 0;
        picked = null;
        qs = _circle(l);
      });
      _sayLineThenQ();
      return;
    }
    _readWhole();
  }

  Future<void> _readWhole() async {
    await push(context, Reader(story: s, embedded: true));
    if (!mounted) return;
    final res = await push<List<bool>>(context, QuizRunner(title: 'درک مطلب', items: storyQuiz(s), skill: 'reading', returnResults: true));
    if (!mounted) return;
    if (res != null) {
      correct += res.where((e) => e).length;
      total += res.length;
    }
    setState(() => phase = 2);
  }

  Future<void> _retellMic() async {
    if (Voice.listening.value) {
      await Voice.stopListening();
      return;
    }
    final base = retellCtrl.text;
    final ok = await Voice.listen((w, fin) {
      if (!mounted) return;
      setState(() {
        retellCtrl.text = base.isEmpty ? w : '$base $w';
        retellText = retellCtrl.text;
      });
    }, listenFor: const Duration(seconds: 60), pauseFor: const Duration(seconds: 5));
    if (!ok && mounted) toast(context, Voice.sttFailText('تشخیص گفتار در دسترس نیست؛ بازگویی را تایپ کن.'));
  }

  Future<void> _finish() async {
    final used = s.retell.where((k) => Vocab.textUses(retellText, k)).length;
    Store.markDone('tprs_${s.id}');
    for (final w in s.words) {
      final v = Vocab.byId[w[0]];
      if (v != null) Store.card(v.id);
    }
    Store.saveSrs();
    widget.onComplete?.call(correct + used, total + s.retell.length, retellText);
    await showResult(context,
        correct: correct + used, total: total + s.retell.length, skill: 'tprs',
        note: 'در بازگویی از $used کلمه کلیدی از ${s.retell.length} استفاده کردی. کلمات این داستان به جعبه مرور اضافه شدند.');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(s.titleFa),
        actions: [
          if (phase == 1)
            IconButton(
              tooltip: 'پنهان کردن جمله',
              icon: Icon(hideText ? Icons.visibility_off_rounded : Icons.visibility_rounded),
              onPressed: () => setState(() => hideText = !hideText),
            ),
        ],
      ),
      body: SafeArea(child: phase == 0 ? _meaning() : (phase == 1 ? _circling() : _retell())),
    );
  }

  Widget _meaning() => ListView(padding: const EdgeInsets.all(18), children: [
        const Text('مرحله ۱: تثبیت معنا', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('هر کلمه را بشنو، با صدای بلند تکرار کن و حرکتش را انجام بده. حرکت بدن، حافظه را چند برابر قوی‌تر می‌کند (TPR).'),
        const SizedBox(height: 12),
        for (final w in s.words)
          Card(
            child: ListTile(
              title: En(w[0], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              subtitle: Text('${w[1]}\n🤸 ${w[2]}', style: const TextStyle(height: 1.6)),
              isThreeLine: true,
              trailing: SpeakButton(w[0]),
              onTap: () => Voice.say(w[0]),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () {
            setState(() => phase = 1);
            _sayLineThenQ();
          },
          child: const Text('شروع داستان'),
        ),
      ]);

  Widget _circling() {
    final q = qs[qi];
    return ListView(padding: const EdgeInsets.all(18), children: [
      LinearProgressIndicator(value: (line * 4 + qi + 1) / (s.lines.length * 4)),
      const SizedBox(height: 10),
      Text('جمله ${line + 1} از ${s.lines.length}', style: TextStyle(color: Theme.of(context).hintColor)),
      Card(
        elevation: 0,
        color: kBrand.withAlpha(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!hideText) En(l.en, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, height: 1.5)) else const Text('🎧 فقط گوش کن'),
            if (!hideText && picked != null && qi == 3) Text(l.fa, style: TextStyle(color: Theme.of(context).hintColor)),
            Align(alignment: Alignment.centerLeft, child: SpeakButton(l.en)),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      Row(children: [
        const Icon(Icons.record_voice_over_rounded, color: kAccent),
        const SizedBox(width: 6),
        Expanded(child: En(q.text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800))),
        SpeakButton(q.text),
      ]),
      const SizedBox(height: 12),
      for (var k = 0; k < q.options.length; k++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: picked == null
                  ? null
                  : (k == q.answer ? kGood.withAlpha(40) : (k == picked ? kBad.withAlpha(40) : null)),
              side: BorderSide(color: picked != null && k == q.answer ? kGood : Colors.grey.withAlpha(120), width: 1.5),
            ),
            onPressed: picked == null ? () => _answer(k) : null,
            child: En(q.options[k], style: const TextStyle(fontSize: 18)),
          ),
        ),
      if (picked != null && q.after != null) InfoBox(q.after!, icon: Icons.campaign_rounded),
      const SizedBox(height: 10),
      ValueListenableBuilder<bool>(
        valueListenable: Voice.listening,
        builder: (_, on, __) => Center(
          child: Column(children: [
            MicButton(active: on, onTap: picked == null ? _voiceAnswer : () {}, size: 62),
            const SizedBox(height: 4),
            const Text('یا جواب را بلند بگو'),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: picked == null ? null : _nextQ,
        child: const Text('ادامه'),
      ),
    ]);
  }

  Widget _retell() => ListView(padding: const EdgeInsets.all(18), children: [
        const Text('مرحله آخر: بازگویی داستان', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('داستان را با زبان خودت تعریف کن (با صدا یا تایپ). سعی کن از این کلمات استفاده کنی:'),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in s.retell)
              Chip(
                label: Text(k),
                backgroundColor: Vocab.textUses(retellText, k) ? kGood.withAlpha(60) : null,
                avatar: Vocab.textUses(retellText, k) ? const Icon(Icons.check, size: 16) : null,
              ),
          ]),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: retellCtrl,
          maxLines: 6,
          textDirection: TextDirection.ltr,
          onChanged: (v) => setState(() => retellText = v),
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Once upon a time...', hintTextDirection: TextDirection.ltr),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<bool>(
          valueListenable: Voice.listening,
          builder: (_, on, __) => Center(child: MicButton(active: on, onTap: _retellMic)),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _finish,
          child: const Text('پایان و دریافت امتیاز'),
        ),
      ]);
}
