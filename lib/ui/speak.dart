import 'dart:async';
import 'package:flutter/material.dart';
import '../core/platform.dart';
import '../core/match.dart';
import '../core/voice.dart';
import '../data/content.dart';
import 'audio_doctor.dart';
import 'common.dart';

/// Generic speaking drill: (optional partner line) -> learner says the target.
/// Used for shadowing, role-plays, accent words and "say the word".
class SpeakDrill extends StatefulWidget {
  final String title;
  final List<SpeakItem> items;
  final String skill;
  final String? intro;
  final void Function(double avg, List<double> scores, List<String> heard)? onComplete;
  const SpeakDrill({super.key, required this.title, required this.items, this.skill = 'speaking', this.intro, this.onComplete});
  @override
  State<SpeakDrill> createState() => _SpeakDrillState();
}

class _SpeakDrillState extends State<SpeakDrill> {
  int i = 0;
  String heard = '';
  double? score;
  bool hideText = false;
  bool sttMissing = false;
  final scores = <double>[];
  final heardAll = <String>[];
  bool _evaluated = false;

  SpeakItem get it => widget.items[i];

  @override
  void initState() {
    super.initState();
    Voice.listening.addListener(_onListenChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _intro());
  }

  @override
  void dispose() {
    Voice.listening.removeListener(_onListenChange);
    Voice.stopListening();
    Voice.stop();
    super.dispose();
  }

  void _onListenChange() {
    if (!mounted) return;
    if (!Voice.listening.value && heard.isNotEmpty && !_evaluated) _evaluate();
    setState(() {});
  }

  Future<void> _intro() async {
    if (it.partner != null) {
      await Voice.say(it.partner!);
    }
  }

  Future<void> _mic() async {
    if (Voice.listening.value) {
      await Voice.stopListening();
      return;
    }
    setState(() {
      heard = '';
      score = null;
      _evaluated = false;
    });
    final ok = await Voice.listen((w, fin) {
      if (!mounted) return;
      setState(() => heard = w);
      if (fin) _evaluate();
    }, listenFor: const Duration(seconds: 15), pauseFor: const Duration(seconds: 3));
    if (!ok && mounted) setState(() => sttMissing = true);
  }

  void _evaluate() {
    if (_evaluated) return;
    _evaluated = true;
    setState(() => score = TextMatch.alignScore(it.en, heard));
  }

  void _selfOk(bool ok) {
    setState(() {
      score = ok ? 1.0 : 0.0;
      _evaluated = true;
    });
  }

  Future<void> _next() async {
    scores.add(score ?? 0);
    heardAll.add(heard);
    if (i + 1 < widget.items.length) {
      setState(() {
        i++;
        heard = '';
        score = null;
        _evaluated = false;
      });
      _intro();
    } else {
      final good = scores.where((s) => s >= 0.7).length;
      widget.onComplete?.call(scores.fold<double>(0, (a, b) => a + b) / scores.length, scores, heardAll);
      await showResult(context, correct: good, total: scores.length, skill: widget.skill,
          note: 'میانگین دقت تلفظ: ${(scores.fold<double>(0, (a, b) => a + b) * 100 / scores.length).round()}٪');
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listening = Voice.listening.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'پنهان کردن متن (چالش شنیداری)',
            icon: Icon(hideText ? Icons.visibility_off_rounded : Icons.visibility_rounded),
            onPressed: () => setState(() => hideText = !hideText),
          ),
        ],
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(6), child: LinearProgressIndicator(value: (i + 1) / widget.items.length)),
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(18), children: [
          if (widget.intro != null && i == 0) InfoBox(widget.intro!),
          if (it.partner != null) _bubble(it.partner!, it.partnerFa ?? '', left: true),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            color: kBrand.withAlpha(20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.partner != null ? 'نوبت توست! بگو:' : 'گوش کن و تکرار کن:', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (!hideText) En(it.en, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                if (hideText) const Text('••• متن پنهان است؛ فقط با گوش تکرار کن •••'),
                const SizedBox(height: 6),
                Text(it.fa, style: TextStyle(color: Theme.of(context).hintColor)),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  SpeakButton(it.en),
                  SpeakButton(it.en, rate: 0.25),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Center(child: MicButton(active: listening, onTap: _mic)),
          const SizedBox(height: 8),
          Center(child: Text(listening ? 'در حال شنیدن... صحبت کن' : 'برای صحبت، میکروفون را لمس کن')),
          if (heard.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('چیزی که شنیدم:'),
            En(heard, style: const TextStyle(fontSize: 17, fontStyle: FontStyle.italic)),
          ],
          if (score != null && heard.isNotEmpty) ...[
            const SizedBox(height: 14),
            WordDiff(TextMatch.words(it.en), TextMatch.align(it.en, heard)),
            const SizedBox(height: 8),
            Text('دقت: ${(score! * 100).round()}٪  ${score! >= 0.9 ? "عالی! 🌟" : score! >= 0.7 ? "خوب 👍" : "دوباره امتحان کن 🔁"}',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: score! >= 0.7 ? kGood : kBad)),
          ],
          if (sttMissing) ...[
            InfoBox(
                Plat.isWindows
                    ? '${Voice.sttFailText('تشخیص گفتار ویندوز در دسترس نیست.')}\nفعلاً می‌توانی خودت را ارزیابی کنی:'
                    : 'تشخیص گفتار روی این دستگاه در دسترس نیست. برنامه Google یا Speech Services by Google را نصب/به‌روز کن و در تنظیمات آن «تشخیص گفتار آفلاین» زبان انگلیسی را دانلود کن تا بدون اینترنت هم کار کند. فعلاً می‌توانی خودت را ارزیابی کنی:',
                icon: Icons.info_outline_rounded,
                color: kBad),
            if (Plat.isWindows)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => push(context, const AudioDoctorPage()),
                  icon: const Icon(Icons.medical_services_rounded),
                  label: const Text('عیب‌یابی صدا و میکروفون'),
                ),
              ),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _selfOk(false), child: const Text('هنوز خوب نیست'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => _selfOk(true), child: const Text('درست گفتم'))),
            ]),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: score == null && !sttMissing ? null : _next,
            icon: const Icon(Icons.arrow_back_rounded),
            label: Text(i + 1 < widget.items.length ? 'بعدی' : 'پایان'),
          ),
          TextButton(onPressed: _next, child: const Text('رد شدن')),
        ]),
      ),
    );
  }

  Widget _bubble(String en, String fa, {required bool left}) => Align(
        alignment: left ? Alignment.centerLeft : Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: kAccent.withAlpha(40), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.person_rounded, size: 18),
              const SizedBox(width: 4),
              const Text('طرف مقابل', style: TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              SpeakButton(en, size: 20),
            ]),
            if (!hideText) En(en, style: const TextStyle(fontSize: 17)),
            Text(fa, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ]),
        ),
      );
}

/// 60-second free talk with live transcript, words-per-minute and lexical variety.
class TalkPage extends StatefulWidget {
  final List<String> topic; // [fa, en]
  const TalkPage({super.key, required this.topic});
  @override
  State<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends State<TalkPage> {
  final parts = <String>[];
  String partial = '';
  int left = 60;
  Timer? timer;
  bool running = false;
  bool done = false;
  bool fail = false;

  @override
  void dispose() {
    timer?.cancel();
    Voice.stopListening();
    super.dispose();
  }

  String get transcript => [...parts, if (partial.isNotEmpty) partial].join(' ');

  Future<void> _start() async {
    setState(() {
      parts.clear();
      partial = '';
      left = 60;
      running = true;
      done = false;
    });
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => left--);
      if (left <= 0) _finish();
    });
    await _listenChunk();
  }

  Future<void> _listenChunk() async {
    if (!running) return;
    final ok = await Voice.listen((w, fin) {
      if (!mounted) return;
      setState(() => partial = w);
      if (fin) {
        if (w.trim().isNotEmpty) parts.add(w.trim());
        partial = '';
        // Android stops after a pause: restart until time is up.
        Future.delayed(const Duration(milliseconds: 300), _listenChunk);
      }
    }, listenFor: Duration(seconds: left.clamp(5, 60)), pauseFor: const Duration(seconds: 4));
    if (!ok && mounted) {
      setState(() => fail = true);
      _finish();
    }
  }

  Future<void> _finish() async {
    if (!running) return;
    timer?.cancel();
    running = false;
    await Voice.stopListening();
    if (partial.trim().isNotEmpty) parts.add(partial.trim());
    partial = '';
    if (mounted) setState(() => done = true);
  }

  @override
  Widget build(BuildContext context) {
    final words = TextMatch.words(transcript);
    final unique = words.toSet().length;
    final secs = 60 - left;
    final wpm = secs <= 0 ? 0 : (words.length * 60 / secs).round();
    return Scaffold(
      appBar: AppBar(title: const Text('۶۰ ثانیه صحبت')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Text(widget.topic[0], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        En(widget.topic[1], style: const TextStyle(fontSize: 17)),
        const InfoBox('هدف: یک دقیقه بی‌وقفه حرف بزن. اشتباه مهم نیست؛ روان بودن مهم است! اگر کلمه‌ای را نمی‌دانی، با کلمات ساده‌تر توضیحش بده.'),
        const SizedBox(height: 10),
        Center(
          child: Text(running ? '$left' : (done ? 'تمام شد!' : '60'),
              style: TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: running ? kBad : kBrand)),
        ),
        Center(child: MicButton(active: running, onTap: running ? _finish : _start, size: 84)),
        const SizedBox(height: 16),
        if (transcript.isNotEmpty) Card(child: Padding(padding: const EdgeInsets.all(12), child: En(transcript, style: const TextStyle(fontSize: 16, height: 1.5)))),
        if (fail) InfoBox(Voice.sttFailText('تشخیص گفتار در دسترس نیست. سرویس گفتار Google را نصب و بسته آفلاین انگلیسی را دانلود کن.'), color: kBad),
        if (done) ...[
          const SectionTitle('گزارش'),
          _stat('تعداد کلمات', '${words.length}'),
          _stat('سرعت گفتار', '$wpm کلمه در دقیقه'),
          _stat('تنوع واژگان', '$unique کلمه متفاوت'),
          InfoBox(wpm >= 110
              ? 'سرعتت خیلی خوب است؛ حالا روی دقت و واژه‌های پیشرفته‌تر کار کن.'
              : wpm >= 70
                  ? 'خوب است! با سایه‌خوانی روزانه سرعتت به ۱۲۰ کلمه می‌رسد.'
                  : 'شروع خوبی است. جمله‌های کوتاه و ساده بگو و مکث‌ها را کم کن.'),
          FilledButton(
            onPressed: () async {
              await showResult(context, correct: (words.length / 10).floor().clamp(0, 15), total: 15, skill: 'speaking');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('ثبت و پایان'),
          ),
        ],
      ]),
    );
  }

  Widget _stat(String a, String b) => ListTile(dense: true, title: Text(a), trailing: Text(b, style: const TextStyle(fontWeight: FontWeight.bold)));
}
