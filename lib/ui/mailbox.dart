import 'dart:math';
import 'package:flutter/material.dart';
import '../classroom/sync.dart';
import '../core/store.dart';
import '../data/content.dart';
import '../data/grammar_data.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'grammar.dart';
import 'quiz.dart';
import 'speak.dart';
import 'tprs.dart';
import 'vocab_ui.dart';
import 'voice_widgets.dart';

bool isEnglish(String s) => s.trim().isNotEmpty && RegExp(r'^[\x00-\x7F]*$').hasMatch(s);

/// Converts teacher-built exam questions to quiz items.
List<QItem> examItems(List<dynamic> qs, Random r) {
  final out = <QItem>[];
  for (final raw in qs) {
    final q = Map<String, dynamic>.from(raw as Map);
    final k = q['k'];
    final text = (q['q'] as String?) ?? '';
    if (k == 'mcq') {
      final o = List<String>.from((q['o'] as List?) ?? const []).where((e) => e.trim().isNotEmpty).toList();
      if (o.length < 2) continue;
      out.add(QItem.mcq(prompt: text, promptEn: isEnglish(text), opts: o, optionsEn: isEnglish(o.first), r: r, sub: 'گزینه درست را انتخاب کن'));
    } else if (k == 'text') {
      final a = List<String>.from((q['a'] as List?) ?? const []).where((e) => e.trim().isNotEmpty).toList();
      if (a.isEmpty) continue;
      out.add(QItem(prompt: text, promptEn: isEnglish(text), accept: a, sub: 'پاسخ را به انگلیسی بنویس'));
    } else if (k == 'listen') {
      final s = (q['s'] as String?) ?? '';
      if (s.isEmpty) continue;
      out.add(QItem(sub: 'بشنو و کامل بنویس', audio: s, accept: [s]));
    } else if (k == 'speak') {
      final s = (q['s'] as String?) ?? '';
      if (s.isEmpty) continue;
      out.add(QItem(sub: 'این جمله را بلند و واضح بخوان', speak: s));
    }
  }
  return out;
}

List<Word> autoWords(Map<String, dynamic> d) {
  final b = ((d['book'] as num?)?.toInt() ?? 0).clamp(0, 5);
  final from = (d['from'] as num?)?.toInt() ?? 0;
  final to = (d['to'] as num?)?.toInt() ?? from;
  final words = <Word>[];
  for (var u = from; u <= to && u < Vocab.unitCount(b); u++) {
    words.addAll(Vocab.unit(b, u));
  }
  return words.isEmpty ? Vocab.unit(b, 0) : words;
}

class MailboxPage extends StatefulWidget {
  const MailboxPage({super.key});
  @override
  State<MailboxPage> createState() => _MailboxPageState();
}

class _MailboxPageState extends State<MailboxPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync(silent: true));
  }

  Future<void> _sync({bool silent = false}) async {
    if (Store.name.trim().isEmpty) {
      if (!silent) toast(context, 'اول از پروفایل نامت را وارد کن');
      return;
    }
    final ok = await ClassSync.studentSync();
    if (!mounted) return;
    if (!silent) toast(context, ok ? 'به‌روز شد ✓' : 'اتصال برقرار نشد؛ اینترنت را بررسی کن');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) {
        final inbox = Store.inbox;
        final subs = Store.mySubs;
        final fb = Store.feedback;
        final list = inbox.values.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          ..sort((a, b) => ((b['at'] as num?) ?? 0).compareTo((a['at'] as num?) ?? 0));
        final stickersList = list.where((a) => a['type'] == 'sticker').toList();
        final todo = list.where((a) => a['type'] != 'sticker' && !subs.containsKey(a['id'])).toList();
        final done = list.where((a) => a['type'] != 'sticker' && subs.containsKey(a['id'])).toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('تکالیف من'),
            actions: [
              ValueListenableBuilder<bool>(
                valueListenable: ClassSync.syncing,
                builder: (_, s, __) => s
                    ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton(icon: const Icon(Icons.sync_rounded), onPressed: () => _sync()),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => _sync(),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              HeroHeader(
                title: 'صندوق تکالیف',
                subtitle: 'تکالیف، پیام‌های صوتی و آزمون‌هایی که استاد ${Store.teacherName} برایت فرستاده',
                icon: Icons.mark_email_unread_rounded,
                colors: kAurora,
                bottom: Row(children: [
                  Pill('${todo.length} انجام‌نشده', color: Colors.white24),
                  const SizedBox(width: 6),
                  Pill('${done.length} تحویل‌شده', color: Colors.white24),
                  const Spacer(),
                  Text('همگام‌سازی: ${ago(Store.lastSync)}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                ]),
              ),
              if (Store.name.trim().isEmpty) const InfoBox('برای دریافت تکلیف، اول در پروفایل نامت را وارد کن تا استاد تو را ببیند.', color: kBad),
              if (list.isEmpty) const EmptyState(Icons.inbox_rounded, 'هنوز تکلیفی نرسیده.\nبرای بررسی صفحه را به پایین بکش.'),
              if (todo.isNotEmpty) const SectionTitle('منتظر تو 📌'),
              for (var i = 0; i < todo.length; i++) FadeIn(index: i, child: AsgCard(asg: todo[i], sub: null, fb: null)),
              if (done.isNotEmpty) const SectionTitle('تحویل داده‌شده ✅'),
              for (final a in done)
                AsgCard(
                  asg: a,
                  sub: Map<String, dynamic>.from(subs[a['id']] as Map),
                  fb: fb[a['id']] == null ? null : Map<String, dynamic>.from(fb[a['id']] as Map),
                ),
              if (stickersList.isNotEmpty) ...[
                const SectionTitle('دیوار افتخار 🏅'),
                StickerWall(items: stickersList),
              ],
            ]),
          ),
        );
      },
    );
  }
}

class StickerWall extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const StickerWall({super.key, required this.items});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final s in items)
          Pressable(
            onTap: () => push(context, AssignmentPage(asg: s)),
            child: Container(
              width: 98,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFF3D6), Color(0xFFFFE0EC)]),
                borderRadius: BorderRadius.circular(22),
                boxShadow: softShadow(context, kAccent),
              ),
              child: Column(children: [
                Text(((s['data'] as Map?)?['emoji'] as String?) ?? '🌟', style: const TextStyle(fontSize: 40)),
                Text((s['title'] as String?) ?? '', textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, color: kInk, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
      ]);
}

class AsgCard extends StatelessWidget {
  final Map<String, dynamic> asg;
  final Map<String, dynamic>? sub, fb;
  const AsgCard({super.key, required this.asg, this.sub, this.fb});
  @override
  Widget build(BuildContext context) {
    final t = asgType(asg['type'] as String?);
    final due = (asg['due'] as num?)?.toInt() ?? 0;
    final stars = (fb?['stars'] as num?)?.toInt() ?? 0;
    final score = sub?['score'], total = sub?['total'];
    return SoftCard(
      onTap: () => push(context, AssignmentPage(asg: asg)),
      child: Row(children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(gradient: LinearGradient(colors: t.colors), borderRadius: BorderRadius.circular(18)),
          child: Icon(t.icon, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((asg['title'] as String?) ?? t.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
            const SizedBox(height: 3),
            Text(t.title + (asg['voice'] != null ? ' • 🎙 پیام صوتی' : ''), style: TextStyle(color: softText(context), fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              if (sub == null) Pill(dueLabel(due), color: due > 0 && due < DateTime.now().millisecondsSinceEpoch ? kBad : kBrand, solid: false),
              if (sub != null && total != null && (total as num) > 0) Pill('نمره: $score/$total', color: kGood, solid: false),
              if (sub != null && fb == null) const Pill('منتظر بررسی استاد', color: kOrange, solid: false),
              if (fb != null) Pill('${'★' * stars}${'☆' * (5 - stars)} بازخورد استاد', color: kAccent),
              if ((asg['xp'] as num? ?? 0) > 0) Pill('+${asg['xp']} XP', color: kPink, solid: false),
            ]),
          ]),
        ),
        const Icon(Icons.chevron_left_rounded),
      ]),
    );
  }
}

/// Details of one assignment + launching the activity + submitting.
class AssignmentPage extends StatefulWidget {
  final Map<String, dynamic> asg;
  const AssignmentPage({super.key, required this.asg});
  @override
  State<AssignmentPage> createState() => _AssignmentPageState();
}

class _AssignmentPageState extends State<AssignmentPage> {
  final textCtrl = TextEditingController();
  String? replyVoice;
  bool sending = false;

  Map<String, dynamic> get a => widget.asg;
  String get id => a['id'] as String;
  Map<String, dynamic> get d => Map<String, dynamic>.from((a['data'] as Map?) ?? const {});

  @override
  void dispose() {
    textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(Map<String, dynamic> result) async {
    setState(() => sending = true);
    final ok = await ClassSync.submit(a, result);
    if (!mounted) return;
    setState(() => sending = false);
    toast(context, ok ? 'تحویل داده شد و برای استاد ارسال شد 🎉' : 'ذخیره شد؛ به محض اتصال اینترنت دوباره «ارسال» را بزن');
    if (!ok) Store.saveMySub(id, {...result, 'aid': id, 'pending': true, 'at': DateTime.now().millisecondsSinceEpoch});
  }

  Future<void> _runQuiz(List<QItem> items, {int time = 0}) async {
    List<bool>? res;
    List<String>? given;
    await push<List<bool>>(
      context,
      QuizRunner(
        title: (a['title'] as String?) ?? 'آزمون',
        items: items,
        skill: 'exam',
        timeLimitSec: time,
        onDone: (r, g) {
          res = List<bool>.from(r);
          given = List<String>.from(g);
        },
      ),
    );
    final rr = res;
    if (rr == null || !mounted) return;
    final gg = given ?? <String>[];
    await _submit({
      'score': rr.where((e) => e).length,
      'total': rr.length,
      'answers': [
        for (var k = 0; k < items.length && k < rr.length; k++)
          {'q': items[k].label, 'correct': items[k].correctText, 'given': k < gg.length ? gg[k] : '', 'ok': rr[k]},
      ],
    });
  }

  Future<void> _start() async {
    final type = a['type'];
    final seed = id.hashCode;
    if (type == 'unit') {
      final b = ((d['book'] as num?)?.toInt() ?? 0).clamp(0, 5);
      final u = (d['unit'] as num?)?.toInt() ?? 0;
      await _runQuiz(wordQuiz(Vocab.unit(b, min(u, Vocab.unitCount(b) - 1)), (d['n'] as num?)?.toInt() ?? 12, rnd: Random(seed)));
    } else if (type == 'auto') {
      await _runQuiz(wordQuiz(autoWords(d), (d['n'] as num?)?.toInt() ?? 15, rnd: Random(seed)), time: ((d['time'] as num?)?.toInt() ?? 0) * 60);
    } else if (type == 'exam') {
      final items = examItems((d['questions'] as List?) ?? const [], Random(seed));
      if (items.isEmpty) {
        toast(context, 'این آزمون سؤالی ندارد');
        return;
      }
      await _runQuiz(items, time: ((d['time'] as num?)?.toInt() ?? 0) * 60);
    } else if (type == 'story') {
      final s = Content.stories.firstWhere((x) => x.id == d['story'], orElse: () => Content.stories.first);
      Map<String, dynamic>? out;
      await push(context, TprsSession(story: s, onComplete: (c, t, retell) => out = {'score': c, 'total': t, 'text': retell}));
      if (out != null) await _submit(out!);
    } else if (type == 'speak') {
      final lines = List<String>.from((d['lines'] as List?) ?? const []).where((e) => e.trim().isNotEmpty).toList();
      if (lines.isEmpty) return;
      Map<String, dynamic>? out;
      await push(
        context,
        SpeakDrill(
          title: (a['title'] as String?) ?? 'تمرین تلفظ',
          items: [for (final l in lines) SpeakItem(l, 'تکلیف استاد')],
          onComplete: (avg, scores, heard) => out = {
            'score': scores.where((x) => x >= 0.7).length,
            'total': scores.length,
            'avg': (avg * 100).round(),
            'answers': [
              for (var k = 0; k < lines.length && k < scores.length; k++)
                {'q': lines[k], 'correct': lines[k], 'given': k < heard.length ? heard[k] : '', 'ok': scores[k] >= 0.7, 'pct': (scores[k] * 100).round()},
            ],
          },
        ),
      );
      if (out != null) await _submit(out!);
    } else if (type == 'grammar') {
      final l = kGrammar.firstWhere((x) => x.id == d['lesson'], orElse: () => kGrammar.first);
      Map<String, dynamic>? out;
      await push(context, GrammarLessonPage(lesson: l, onComplete: (c, t) => out = {'score': c, 'total': t}));
      if (out != null) await _submit(out!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = asgType(a['type'] as String?);
    final type = a['type'] as String?;
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) {
        final mine = Store.mySubs[id];
        final sub = mine == null ? null : Map<String, dynamic>.from(mine as Map);
        final fbRaw = Store.feedback[id];
        final fb = fbRaw == null ? null : Map<String, dynamic>.from(fbRaw as Map);
        final note = (a['note'] as String?) ?? '';
        return Scaffold(
          appBar: AppBar(title: Text(t.title)),
          body: Stack(children: [
            ListView(padding: const EdgeInsets.all(16), children: [
              GradientBox(
                colors: t.colors,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (type == 'sticker')
                      Text((d['emoji'] as String?) ?? '🌟', style: const TextStyle(fontSize: 54))
                    else
                      Icon(t.icon, color: Colors.white, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((a['title'] as String?) ?? t.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                        Text('از طرف استاد ${Store.teacherName} • ${ago((a['at'] as num?)?.toInt() ?? 0)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, children: [
                    if (type != 'sticker') Pill(dueLabel((a['due'] as num?)?.toInt() ?? 0), color: Colors.white24),
                    if ((a['xp'] as num? ?? 0) > 0) Pill('جایزه: ${a['xp']} XP', color: Colors.white24),
                  ]),
                ]),
              ),
              if (note.isNotEmpty)
                SoftCard(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('👩‍🏫', style: TextStyle(fontSize: 26)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(note, style: const TextStyle(height: 1.7, fontSize: 15))),
                  ]),
                ),
              if (a['voice'] is String) VoiceBubble(b64: a['voice'] as String, id: 'asg_$id', label: 'صدای استاد'),
              const SizedBox(height: 8),
              if (type == 'writing' || type == 'voice') ..._replyForm(sub),
              if (type != 'writing' && type != 'voice' && type != 'sticker')
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: sending ? null : _start,
                  icon: Icon(sub == null ? Icons.play_arrow_rounded : Icons.replay_rounded),
                  label: Text(sub == null ? 'شروع تکلیف' : 'انجام دوباره (نتیجه جدید ارسال می‌شود)'),
                ),
              if (type == 'sticker')
                const InfoBox('این نشان افتخار روی «دیوار افتخار» تو ثبت شد. ادامه بده! 🌟', icon: Icons.emoji_events_rounded, color: kAccent),
              if (sub != null) ...[
                const SectionTitle('تحویل تو'),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (sub['total'] != null && (sub['total'] as num) > 0)
                      Row(children: [
                        ProgressRing(
                          value: (sub['score'] as num) / (sub['total'] as num),
                          size: 64,
                          track: kBrand.withAlpha(25),
                          child: Text('${sub['score']}/${sub['total']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text('تحویل: ${ago((sub['at'] as num?)?.toInt() ?? 0)}${sub['pending'] == true ? '\n⚠️ هنوز برای استاد ارسال نشده' : ''}')),
                      ]),
                    if ((sub['text'] as String? ?? '').isNotEmpty) ...[const SizedBox(height: 8), En(sub['text'] as String)],
                    if (sub['voice'] is String) VoiceBubble(b64: sub['voice'] as String, id: 'mysub_$id', label: 'پاسخ صوتی تو', colors: kOcean),
                    if (sub['pending'] == true)
                      TextButton.icon(onPressed: () => _submit(Map<String, dynamic>.from(sub)..remove('pending')), icon: const Icon(Icons.send_rounded), label: const Text('ارسال دوباره')),
                  ]),
                ),
              ],
              if (fb != null) ...[
                const SectionTitle('بازخورد استاد'),
                GradientBox(
                  colors: const [Color(0xFFF2C38B), Color(0xFFE894BA)],
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      for (var k = 0; k < 5; k++)
                        Icon(k < ((fb['stars'] as num?)?.toInt() ?? 0) ? Icons.star_rounded : Icons.star_border_rounded, color: Colors.white, size: 30),
                    ]),
                    if ((fb['text'] as String? ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(fb['text'] as String, style: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.7)),
                    ],
                    if (fb['voice'] is String) VoiceBubble(b64: fb['voice'] as String, id: 'fb_$id', label: 'بازخورد صوتی استاد', colors: kNight),
                  ]),
                ),
              ],
            ]),
            if (type == 'sticker' || ((fb?['stars'] as num?)?.toInt() ?? 0) >= 5) const Positioned.fill(child: Confetti()),
          ]),
        );
      },
    );
  }

  List<Widget> _replyForm(Map<String, dynamic>? sub) {
    final isWriting = a['type'] == 'writing';
    final prompt = (d['prompt'] as String?) ?? '';
    final minWords = (d['minWords'] as num?)?.toInt() ?? 0;
    final words = textCtrl.text.trim().isEmpty ? 0 : textCtrl.text.trim().split(RegExp(r'\s+')).length;
    return [
      if (prompt.isNotEmpty) InfoBox(prompt, icon: Icons.edit_note_rounded, color: kPink),
      if (isWriting)
        TextField(
          controller: textCtrl,
          maxLines: 8,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: 'Write your answer here...', hintTextDirection: TextDirection.ltr, helperText: minWords > 0 ? '$words / حداقل $minWords کلمه' : '$words کلمه'),
        ),
      const SizedBox(height: 8),
      VoiceRecorder(onChanged: (v) => setState(() => replyVoice = v), hint: isWriting ? 'پاسخ صوتی (اختیاری)' : 'با صدای خودت جواب بده'),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: sending || (isWriting && words < max(1, minWords) && replyVoice == null) || (!isWriting && replyVoice == null && textCtrl.text.trim().isEmpty && sub != null)
            ? null
            : () => _submit({'text': textCtrl.text.trim(), if (replyVoice != null) 'voice': replyVoice, 'total': 0, 'score': 0}),
        icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
        label: Text(isWriting ? 'تحویل تکلیف' : (replyVoice == null ? 'شنیدم ✓' : 'ارسال پاسخ صوتی')),
      ),
    ];
  }
}
