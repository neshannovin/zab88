import 'dart:math';
import 'package:flutter/material.dart';
import '../classroom/sync.dart';
import '../core/platform.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/content.dart';
import '../data/content2.dart';
import '../data/vocab.dart';
import 'accent.dart';
import 'achievements.dart';
import 'audio_doctor.dart';
import 'common.dart';
import 'games.dart';
import 'grammar.dart';
import 'listening.dart';
import 'mailbox.dart';
import 'placement.dart';
import 'quiz.dart';
import 'reading.dart';
import 'speak.dart';
import 'tprs.dart';
import 'vocab_ui.dart';
import 'word_visual.dart';
import 'writing.dart';

Word wordOfDay() {
  final b = Vocab.books[Store.level.clamp(0, 5)];
  return b[Random(Store.today() * 37).nextInt(b.length)];
}

// ============================ HOME ============================
class HomePage extends StatelessWidget {
  final void Function(int tab) goTab;
  const HomePage({super.key, required this.goTab});

  (int, int)? _nextUnit() {
    final b = Store.level.clamp(0, 5);
    for (var u = 0; u < Vocab.unitCount(b); u++) {
      if (Store.unitStars(b, u) == 0) return (b, u);
    }
    if (b < 5) return (b + 1, 0);
    return null;
  }

  Story _nextStory() {
    for (final s in Content.stories) {
      if (s.level >= Store.level - 1 && !Store.done('tprs_${s.id}')) return s;
    }
    return Content.stories[min(Store.level + 2, Content.stories.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) {
        final due = Store.dueIds().where((e) => Vocab.byId.containsKey(e)).length;
        final goal = Store.dailyGoal;
        final today = Store.todayXp;
        final nu = _nextUnit();
        final st = _nextStory();
        final week = Store.week();
        final wmax = max(goal, week.reduce(max));
        final hour = DateTime.now().hour;
        final greet = hour < 5 ? 'شب بخیر' : (hour < 12 ? 'صبح بخیر' : (hour < 18 ? 'روز بخیر' : 'عصر بخیر'));
        final wod = wordOfDay();
        final pending = Store.pendingCount;
        final dayIdx = Store.today() % 5;
        final challenges = <List<dynamic>>[
          ['باشگاه اعداد', 'thirteen یا thirty؟', Icons.pin_rounded, kOcean, () => push(context, QuizRunner(title: 'باشگاه اعداد', items: ListeningHub.numbers(), skill: 'listening'))],
          ['تله فینگلیش', 'خطاهای رایج فارسی‌زبان‌ها', Icons.warning_amber_rounded, kRose, () => push(context, QuizRunner(title: 'تله فینگلیش', items: WritingHub.traps(), skill: 'writing'))],
          ['سایه‌خوانی', 'تکرار و نمره تلفظ', Icons.record_voice_over_rounded, kSunset, () => push(context, SpeakDrill(title: 'سایه‌خوانی', items: (List<SpeakItem>.from(Content.shadow)..shuffle()).take(6).toList()))],
          ['رگبار ۶۰ ثانیه', 'بازی سرعتی واژگان', Icons.flash_on_rounded, [kAccent, kOrange], () => push(context, const BlitzGame())],
          ['جای خالی شنیداری', 'بشنو و کلمه گمشده را پیدا کن', Icons.space_bar_rounded, [kTeal, kGood], () => push(context, QuizRunner(title: 'جای خالی', items: ListeningHub.cloze(), skill: 'listening'))],
        ];
        final ch = challenges[dayIdx];
        final plan = <List<dynamic>>[
          [due == 0, due > 0 ? 'مرور $due کارت' : 'مرورها تمام شد', Icons.replay_rounded, () {
            if (due == 0) {
              goTab(1);
              return;
            }
            final ids = Store.dueIds().where((e) => Vocab.byId.containsKey(e)).take(60);
            push(context, FlashcardsPage(title: 'مرور امروز', words: ids.map((e) => Vocab.byId[e]!).toList()));
          }],
          if (nu != null) [Store.unitStars(nu.$1, nu.$2) > 0, 'کتاب ${nu.$1 + 1} • درس ${nu.$2 + 1}', Icons.style_rounded, () => push(context, UnitPage(book: nu.$1, unit: nu.$2))],
          [Store.done('tprs_${st.id}'), 'داستان: ${st.titleFa}', Icons.auto_stories_rounded, () => push(context, TprsSession(story: st))],
          [today >= goal, 'هدف روزانه $goal XP', Icons.flag_rounded, () => (ch[4] as VoidCallback)()],
        ];
        return Scaffold(
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
              // ---------- top bar ----------
              Row(children: [
                Pressable(
                  onTap: () => goTab(4),
                  child: CircleAvatar(radius: 24, backgroundColor: kBrand.withAlpha(30), child: Text(Store.avatar, style: const TextStyle(fontSize: 26))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('$greet${Store.name.isEmpty ? '' : '، ${Store.name}'}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    Text('سطح ${Store.levelName(Store.level)} • ${Store.levelFa(Store.level)}', style: TextStyle(color: softText(context), fontSize: 12.5)),
                  ]),
                ),
                Pressable(
                  onTap: () => push(context, const AchievementsPage()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: kSunset), borderRadius: BorderRadius.circular(20)),
                    child: Text('🔥 ${Store.streak}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              // ---------- hero ----------
              FadeIn(
                index: 0,
                child: GradientBox(
                  colors: kAurora,
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('پیشرفت امروز', style: TextStyle(color: Colors.white70)),
                        Text('$today از $goal XP', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          Pill('⭐ ${Store.xp} XP', color: Colors.white24),
                          Pill('📚 ${Store.learnedCount} واژه', color: Colors.white24),
                          Pill('💎 ${Store.masteredCount}', color: Colors.white24),
                        ]),
                      ]),
                    ),
                    ProgressRing(
                      value: today / goal,
                      size: 96,
                      stroke: 10,
                      colors: const [Colors.white, Color(0xFFFFE08A)],
                      child: Text(today >= goal ? '🎉' : '${(today * 100 / goal).round()}٪', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                    ),
                  ]),
                ),
              ),
              if (pending > 0)
                FadeIn(
                  index: 1,
                  child: GradientBox(
                    colors: kRose,
                    onTap: () => push(context, const MailboxPage()),
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const Text('📬', style: TextStyle(fontSize: 34)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('$pending تکلیف جدید از استاد', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                          Text('استاد ${Store.teacherName} منتظر توست', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ]),
                      ),
                      const Icon(Icons.chevron_left_rounded, color: Colors.white),
                    ]),
                  ),
                ),
              if (!Store.placed)
                MenuTile(
                  icon: Icons.psychology_alt_rounded,
                  color: kAccent,
                  title: 'آزمون تعیین سطح (۸ دقیقه)',
                  subtitle: 'تا برنامه دقیقاً برای سطح تو تنظیم شود',
                  onTap: () => push(context, const PlacementTest()),
                ),
              // ---------- plan ----------
              const SectionTitle('برنامه امروز'),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                child: Column(children: [
                  for (var k = 0; k < plan.length; k++)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: plan[k][3] as VoidCallback,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                        child: Row(children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: plan[k][0] == true ? const LinearGradient(colors: kMint) : null,
                              border: plan[k][0] == true ? null : Border.all(color: kBrand.withAlpha(90), width: 2),
                            ),
                            child: plan[k][0] == true ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                          ),
                          const SizedBox(width: 12),
                          Icon(plan[k][2] as IconData, color: kBrand, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(plan[k][1] as String,
                                style: TextStyle(fontWeight: FontWeight.w700, decoration: plan[k][0] == true ? TextDecoration.lineThrough : null)),
                          ),
                          const Icon(Icons.chevron_left_rounded),
                        ]),
                      ),
                    ),
                ]),
              ),
              // ---------- word of the day ----------
              const SectionTitle('واژه روز'),
              GradientBox(
                colors: kNight,
                onTap: () => showWordSheet(context, wod),
                child: Row(children: [
                  WordArt(wod, size: 92, radius: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      En(wod.en, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                      Text(wod.fa, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                      const SizedBox(height: 6),
                      Text('کتاب ${wod.book + 1} • درس ${wod.unit + 1}', style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
                    ]),
                  ),
                  IconButton(
                    onPressed: () => Voice.say(wod.en),
                    icon: const Icon(Icons.volume_up_rounded, color: Colors.white, size: 34),
                  ),
                ]),
              ),
              // ---------- challenge ----------
              const SectionTitle('چالش امروز'),
              GradientBox(
                colors: ch[3] as List<Color>,
                onTap: ch[4] as VoidCallback,
                child: Row(children: [
                  Icon(ch[2] as IconData, color: Colors.white, size: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ch[0] as String, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                      Text(ch[1] as String, style: const TextStyle(color: Colors.white70)),
                    ]),
                  ),
                  const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 40),
                ]),
              ),
              // ---------- skills ----------
              const SectionTitle('مهارت‌ها'),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.82,
                children: [
                  _quick(context, Icons.headphones_rounded, 'شنیدن', 'listening', const ListeningHub()),
                  _quick(context, Icons.mic_rounded, 'گفتن', 'speaking', const SpeakingHub()),
                  _quick(context, Icons.menu_book_rounded, 'خواندن', 'reading', const ReadingHub()),
                  _quick(context, Icons.edit_rounded, 'نوشتن', 'writing', const WritingHub()),
                  _quick(context, Icons.account_tree_rounded, 'گرامر', 'grammar', const GrammarHub()),
                  _quick(context, Icons.auto_stories_rounded, 'داستان', 'tprs', const TprsHub()),
                  _quick(context, Icons.sports_esports_rounded, 'بازی', 'games', const GamesHub()),
                  _quick(context, Icons.healing_rounded, 'لهجه', 'speaking', const AccentHub()),
                ],
              ),
              // ---------- week ----------
              const SectionTitle('هفته اخیر'),
              SoftCard(
                child: SizedBox(
                  height: 120,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var k = 0; k < 7; k++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Text('${week[k]}', style: const TextStyle(fontSize: 10)),
                          const SizedBox(height: 2),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: week[k] / max(1, wmax)),
                            duration: Duration(milliseconds: 500 + k * 80),
                            curve: Curves.easeOutBack,
                            builder: (_, v, __) => Container(
                              height: 4 + 74 * v.clamp(0.0, 1.2),
                              margin: const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: week[k] >= goal ? kMint : kAurora,
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(k == 6 ? 'امروز' : '${6 - k}ر', style: const TextStyle(fontSize: 10)),
                        ]),
                      ),
                  ]),
                ),
              ),
              MenuTile(icon: Icons.emoji_events_rounded, color: kAccent, title: 'افتخارات و رتبه‌بندی کلاس', subtitle: 'نشان‌ها و جایگاه تو بین هم‌کلاسی‌ها', onTap: () => push(context, const AchievementsPage())),
              MenuTile(icon: Icons.video_call_rounded, color: kBrand2, title: 'کلاس آنلاین استاد ${Store.teacherName}', subtitle: 'ورود سریع به کلاس زنده', onTap: () => goTab(3)),
            ]),
          ),
        );
      },
    );
  }

  Widget _quick(BuildContext c, IconData ic, String t, String skill, Widget page) => Pressable(
        onTap: () => push(c, page),
        child: Column(children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: skillColors[skill]!, begin: Alignment.topRight, end: Alignment.bottomLeft),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: skillColors[skill]!.first.withAlpha(80), blurRadius: 12, offset: const Offset(0, 6))],
            ),
            child: Icon(ic, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 6),
          Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
      );
}

// ============================ SKILLS ============================
class SkillsPage extends StatelessWidget {
  const SkillsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final big = <List<dynamic>>[
      [Icons.headphones_rounded, 'Listening', 'شنیدن', 'listening', const ListeningHub(), 'دیکته، اعداد، نردبان سرعت، جای خالی'],
      [Icons.mic_rounded, 'Speaking', 'گفتن', 'speaking', const SpeakingHub(), 'سایه‌خوانی، مصاحبه، نقش‌آفرینی'],
      [Icons.menu_book_rounded, 'Reading', 'خواندن', 'reading', const ReadingHub(), 'داستان تعاملی، تندخوانی، مرتب‌سازی'],
      [Icons.edit_rounded, 'Writing', 'نوشتن', 'writing', const WritingHub(), 'تله فینگلیش، ترجمه، تعمیرگاه جمله'],
    ];
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
            const Text('مهارت‌ها', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            Text('هر روز کمی از هر کدام؛ مغز زبان را از ورودی متنوع می‌سازد', style: TextStyle(color: softText(context))),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.92,
              children: [
                for (var i = 0; i < big.length; i++)
                  FadeIn(
                    index: i,
                    child: GradientBox(
                      colors: skillColors[big[i][3] as String]!,
                      margin: EdgeInsets.zero,
                      padding: const EdgeInsets.all(14),
                      onTap: () => push(context, big[i][4] as Widget),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(big[i][0] as IconData, color: Colors.white, size: 34),
                        const Spacer(),
                        Text(big[i][2] as String, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                        Text(big[i][1] as String, style: const TextStyle(color: Colors.white70)),
                        const SizedBox(height: 4),
                        Text(big[i][5] as String, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 11)),
                        const SizedBox(height: 6),
                        Pill('${Store.skillXp(big[i][3] as String)} XP', color: Colors.white24),
                      ]),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            MenuTile(icon: Icons.account_tree_rounded, color: const Color(0xFFA68BE0), title: 'گرامر به فارسی', subtitle: '۱۰ درس با مقایسه فارسی و آزمونک', onTap: () => push(context, const GrammarHub())),
            MenuTile(icon: Icons.auto_stories_rounded, color: kBrand, title: 'داستان‌گویی TPRS', subtitle: 'یادگیری طبیعی با داستان و سؤال‌های چرخشی', onTap: () => push(context, const TprsHub())),
            MenuTile(icon: Icons.healing_rounded, color: kOrange, title: 'دکتر لهجه 🩺', subtitle: 'W/V، TH، i/ee، خوشه صامت، تکیه، -ed', onTap: () => push(context, const AccentHub())),
            MenuTile(icon: Icons.sports_esports_rounded, color: kAccent, title: 'بازی‌ها', subtitle: 'رگبار، حدس کلمه، باران کلمات', onTap: () => push(context, const GamesHub())),
            const SectionTitle('آزمون‌ها'),
            MenuTile(icon: Icons.psychology_alt_rounded, color: kPink, title: 'آزمون تعیین سطح', subtitle: Store.placed ? 'سطح فعلی: ${Store.levelName(Store.level)} — دوباره بسنج' : 'هنوز انجام نشده', onTap: () => push(context, const PlacementTest())),
            MenuTile(
              icon: Icons.workspace_premium_rounded,
              color: kTeal,
              title: 'آزمون جامع مهارت‌ها',
              subtitle: 'واژگان، شنیدن، نوشتن، گفتار و گرامر سطح تو — ۲۲ سؤال، ۱۵ دقیقه',
              onTap: () {
                final r = Random();
                final b = Store.level.clamp(0, 5);
                final items = <QItem>[
                  ...wordQuiz(Vocab.books[b], 8, rnd: r),
                  ...ListeningHub.dictation(n: 3),
                  ...WritingHub.traps(n: 4),
                  ...ListeningHub.numbers(n: 2),
                  ...WritingHub.translation(tiles: false, n: 3),
                  QItem(sub: 'جمله را بلند بخوان', speak: Content.shadow[r.nextInt(Content.shadow.length)].en),
                  QItem(sub: 'جمله را بلند بخوان', speak: Content.shadow[r.nextInt(Content.shadow.length)].en),
                ];
                push(context, QuizRunner(title: 'آزمون جامع', items: items, skill: 'exam', timeLimitSec: 900));
              },
            ),
          ]),
        ),
      ),
    );
  }
}

class SpeakingHub extends StatelessWidget {
  const SpeakingHub({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('گفتن')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HeroHeader(
          title: 'Speaking',
          subtitle: 'برای تشخیص گفتار بدون اینترنت: Google ← Voice ← Offline speech recognition ← English',
          icon: Icons.mic_rounded,
          colors: skillColors['speaking']!,
          bottom: Text('${Store.skillXp('speaking')} XP در این مهارت', style: const TextStyle(color: Colors.white)),
        ),
        FadeIn(
          index: 0,
          child: MenuTile(
            icon: Icons.record_voice_over_rounded,
            color: kOrange,
            title: 'سایه‌خوانی (Shadowing)',
            subtitle: 'بشنو، تکرار کن، نمره کلمه‌به‌کلمه بگیر',
            onTap: () => push(context, SpeakDrill(title: 'سایه‌خوانی', items: (List<SpeakItem>.from(Content.shadow)..shuffle()).take(8).toList())),
          ),
        ),
        FadeIn(
          index: 1,
          child: MenuTile(
            icon: Icons.question_answer_rounded,
            color: kBrand,
            title: 'مصاحبه شخصی 🎙',
            subtitle: 'به سؤال‌ها آزادانه جواب بده و پاسخ نمونه را ببین',
            badge: 'جدید',
            onTap: () => push(context, const InterviewPage()),
          ),
        ),
        FadeIn(
          index: 2,
          child: MenuTile(
            icon: Icons.tornado_rounded,
            color: kPink,
            title: 'زبان‌پیچ‌ها (Tongue Twisters)',
            subtitle: 'She sells seashells… سرعت و دقت را با هم بالا ببر',
            badge: 'جدید',
            onTap: () => push(context, SpeakDrill(title: 'زبان‌پیچ‌ها', items: kTwisters)),
          ),
        ),
        FadeIn(index: 3, child: MenuTile(icon: Icons.healing_rounded, color: kBad, title: 'دکتر لهجه', subtitle: 'صداهای سخت برای فارسی‌زبان‌ها', onTap: () => push(context, const AccentHub()))),
        const SectionTitle('نقش‌آفرینی (مکالمه واقعی)'),
        for (final r in Content.roleplays)
          MenuTile(
            icon: Icons.theater_comedy_rounded,
            color: kSky,
            title: '${r.titleFa} — ${r.title}',
            subtitle: r.scene,
            onTap: () => push(context, SpeakDrill(title: r.titleFa, intro: r.scene, items: r.turns)),
          ),
        const SectionTitle('۶۰ ثانیه صحبت آزاد'),
        for (final t in Content.talks)
          MenuTile(icon: Icons.timer_rounded, color: kTeal, title: t[0], subtitle: t[1], onTap: () => push(context, TalkPage(topic: t))),
      ]),
    );
  }
}

/// Free-answer interview: the app asks, the learner answers, then sees a model answer.
class InterviewPage extends StatefulWidget {
  const InterviewPage({super.key});
  @override
  State<InterviewPage> createState() => _InterviewPageState();
}

class _InterviewPageState extends State<InterviewPage> {
  int i = 0;
  String answer = '';
  bool showModel = false;
  int totalWords = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Voice.say(kInterview[0][0]));
  }

  @override
  void dispose() {
    Voice.stopListening();
    Voice.stop();
    super.dispose();
  }

  Future<void> _mic() async {
    if (Voice.listening.value) {
      await Voice.stopListening();
      return;
    }
    final base = answer;
    final ok = await Voice.listen((w, fin) {
      if (mounted) setState(() => answer = base.isEmpty ? w : '$base $w');
    }, listenFor: const Duration(seconds: 45), pauseFor: const Duration(seconds: 4));
    if (!ok && mounted) toast(context, Voice.sttFailText('تشخیص گفتار در دسترس نیست'));
  }

  Future<void> _next() async {
    totalWords += answer.trim().isEmpty ? 0 : answer.trim().split(RegExp(r'\s+')).length;
    if (i + 1 >= kInterview.length) {
      await showResult(context, correct: min(10, totalWords ~/ 12), total: 10, skill: 'speaking', note: 'در کل $totalWords کلمه صحبت کردی 👏');
      if (mounted) Navigator.pop(context);
      return;
    }
    setState(() {
      i++;
      answer = '';
      showModel = false;
    });
    Voice.say(kInterview[i][0]);
  }

  @override
  Widget build(BuildContext context) {
    final q = kInterview[i];
    final words = answer.trim().isEmpty ? 0 : answer.trim().split(RegExp(r'\s+')).length;
    return Scaffold(
      appBar: AppBar(title: Text('مصاحبه • ${i + 1}/${kInterview.length}')),
      body: ValueListenableBuilder<bool>(
        valueListenable: Voice.listening,
        builder: (context, on, _) => ListView(padding: const EdgeInsets.all(18), children: [
          GradientBox(
            colors: kAurora,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('🎙 مصاحبه‌گر می‌پرسد:', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: En(q[0], style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900))),
                SpeakButton(q[0], color: Colors.white),
              ]),
              Text(q[1], style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          const SizedBox(height: 16),
          Center(child: MicButton(active: on, onTap: _mic, size: 84)),
          const SizedBox(height: 8),
          Center(child: Text(on ? 'در حال شنیدن... آزادانه جواب بده' : 'لمس کن و جواب بده (حداقل ۲ جمله)')),
          if (answer.isNotEmpty) SoftCard(child: En(answer, style: const TextStyle(fontSize: 16, height: 1.5))),
          if (answer.isNotEmpty)
            Row(children: [
              Pill('$words کلمه', color: words >= 15 ? kGood : kOrange, solid: false),
              const SizedBox(width: 6),
              if (words >= 15) const Pill('پاسخ کامل 👏', color: kGood),
            ]),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => setState(() => showModel = !showModel),
            icon: const Icon(Icons.tips_and_updates_rounded),
            label: Text(showModel ? 'پنهان کردن پاسخ نمونه' : 'دیدن پاسخ نمونه'),
          ),
          if (showModel)
            InfoBox(q[2], icon: Icons.star_rounded, color: kGood),
          if (showModel) Align(alignment: Alignment.centerLeft, child: SpeakButton(q[2])),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _next,
            child: Text(i + 1 >= kInterview.length ? 'پایان مصاحبه' : 'سؤال بعدی'),
          ),
        ]),
      ),
    );
  }
}

// ============================ PROFILE ============================
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    Store.tick.addListener(_r);
  }

  @override
  void dispose() {
    Store.tick.removeListener(_r);
    super.dispose();
  }

  Future<void> _editName() async {
    final c = TextEditingController(text: Store.name);
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('نام و آواتار'),
        content: StatefulBuilder(
          builder: (context, setSt) => Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'نام نمایشی')),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in Store.avatars)
                Pressable(
                  onTap: () => setSt(() => Store.avatar = a),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Store.avatar == a ? kBrand.withAlpha(40) : null,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Store.avatar == a ? kBrand : Colors.transparent, width: 2),
                    ),
                    child: Text(a, style: const TextStyle(fontSize: 26)),
                  ),
                ),
            ]),
          ]),
        ),
        actions: [
          FilledButton(
              onPressed: () {
                Store.name = c.text.trim();
                Navigator.pop(d);
                ClassSync.studentSync();
              },
              child: const Text('ذخیره')),
        ],
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    const skills = [
      ['vocab', 'واژگان'],
      ['listening', 'شنیدن'],
      ['speaking', 'گفتن'],
      ['reading', 'خواندن'],
      ['writing', 'نوشتن'],
      ['grammar', 'گرامر'],
      ['tprs', 'داستان'],
      ['games', 'بازی'],
      ['exam', 'آزمون'],
    ];
    final maxSk = max(1, skills.map((s) => Store.skillXp(s[0])).reduce(max));
    final badges = allBadges();
    final unlocked = badges.where((b) => b.unlocked).toList();
    final stickersList = Store.inbox.values.map((e) => Map<String, dynamic>.from(e as Map)).where((a) => a['type'] == 'sticker').toList();
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          GradientBox(
            colors: kAurora,
            child: Column(children: [
              Pressable(
                onTap: _editName,
                child: Stack(children: [
                  CircleAvatar(radius: 44, backgroundColor: Colors.white, child: Text(Store.avatar, style: const TextStyle(fontSize: 46))),
                  const Positioned(bottom: 0, left: 0, child: CircleAvatar(radius: 14, backgroundColor: kAccent, child: Icon(Icons.edit, size: 15, color: Colors.white))),
                ]),
              ),
              const SizedBox(height: 8),
              Text(Store.name.isEmpty ? 'زبان‌آموز شاوکس' : Store.name, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              Text('سطح ${Store.levelName(Store.level)} • ${Store.levelFa(Store.level)}', style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 12),
              Row(children: [
                for (final e in [
                  ['🔥', '${Store.streak}', 'زنجیره'],
                  ['🏆', '${Store.bestStreak}', 'بهترین'],
                  ['⭐', '${Store.xp}', 'XP'],
                  ['📚', '${Store.learnedCount}', 'واژه'],
                ])
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(14)),
                      child: Column(children: [
                        Text('${e[0]} ${e[1]}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                        Text(e[2], style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]),
                    ),
                  ),
              ]),
            ]),
          ),
          MenuTile(
            icon: Icons.mark_email_unread_rounded,
            color: kPink,
            title: 'تکالیف من',
            subtitle: Store.pendingCount > 0 ? '${Store.pendingCount} تکلیف انجام‌نشده' : 'تکالیف، بازخوردها و پیام‌های صوتی استاد',
            badge: Store.pendingCount > 0 ? '${Store.pendingCount}' : null,
            onTap: () => push(context, const MailboxPage()),
          ),
          MenuTile(
            icon: Icons.emoji_events_rounded,
            color: kAccent,
            title: 'افتخارات و رتبه‌بندی',
            subtitle: '${unlocked.length} از ${badges.length} نشان باز شده',
            onTap: () => push(context, const AchievementsPage()),
          ),
          if (unlocked.isNotEmpty || stickersList.isNotEmpty)
            SizedBox(
              height: 64,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final s in stickersList)
                  Padding(padding: const EdgeInsets.all(4), child: Text(((s['data'] as Map?)?['emoji'] as String?) ?? '🌟', style: const TextStyle(fontSize: 38))),
                for (final b in unlocked) Padding(padding: const EdgeInsets.all(4), child: Text(b.emoji, style: const TextStyle(fontSize: 38))),
              ]),
            ),
          const SectionTitle('امتیاز مهارت‌ها'),
          SoftCard(
            child: Column(children: [
              for (final s in skills)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(width: 62, child: Text(s[1], style: const TextStyle(fontSize: 13))),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(value: Store.skillXp(s[0]) / maxSk, minHeight: 10, backgroundColor: kBrand.withAlpha(20)),
                      ),
                    ),
                    SizedBox(width: 54, child: Text(' ${Store.skillXp(s[0])}', textAlign: TextAlign.left, style: const TextStyle(fontSize: 12))),
                  ]),
                ),
            ]),
          ),
          const SectionTitle('تنظیمات صدا'),
          SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'en-US', label: Text('آمریکایی 🇺🇸')),
                  ButtonSegment(value: 'en-GB', label: Text('بریتانیایی 🇬🇧')),
                ],
                selected: {Store.accent},
                onSelectionChanged: (v) {
                  setState(() => Store.accent = v.first);
                  Voice.say('Hello! This is my accent.');
                },
              ),
              const SizedBox(height: 10),
              Text('سرعت گفتار: ${(Store.rate * 100).round()}'),
              Slider(
                value: Store.rate,
                min: 0.2,
                max: 0.7,
                divisions: 10,
                onChanged: (v) => setState(() => Store.rate = v),
                onChangeEnd: (v) => Voice.say('This is the new speaking speed.'),
              ),
              if (Plat.isWindows) const WinVoicePanel(),
            ]),
          ),
          const SectionTitle('هدف و ظاهر'),
          SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 30, label: Text('سبک ۳۰')),
                  ButtonSegment(value: 60, label: Text('معمولی ۶۰')),
                  ButtonSegment(value: 120, label: Text('جدی ۱۲۰')),
                ],
                selected: {Store.dailyGoal},
                onSelectionChanged: (v) {
                  setState(() => Store.dailyGoal = v.first);
                  Store.refresh();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حالت تاریک 🌙'),
                value: Store.dark.value,
                onChanged: (v) => setState(() => Store.setDark(v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('آسمان زنده \u2728'),
                subtitle: const Text('پس‌زمینه آرام و متحرک که رنگش با ساعت روز (سحر، روز، غروب، شب) عوض می‌شود'),
                value: Store.ambient.value,
                onChanged: (v) => setState(() => Store.setAmbient(v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تصویر سه‌بعدی برای واژه‌ها \uD83D\uDDBC'),
                subtitle: const Text('تصویرهای سه‌بعدی امن (Fluent) یک بار از اینترنت دریافت و بعد آفلاین نمایش داده می‌شوند. عکس واقعی فقط با «تصویر دیگر» و با فیلتر محتوا.'),
                value: Store.wordPhotos,
                onChanged: (v) => setState(() => Store.wordPhotos = v),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.layers_rounded),
                title: const Text('سطح'),
                trailing: DropdownButton<int>(
                  value: Store.level,
                  items: [for (var i = 0; i < 6; i++) DropdownMenuItem(value: i, child: Text(Store.levelName(i)))],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => Store.level = v);
                    Store.refresh();
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.psychology_alt_rounded),
                title: const Text('آزمون تعیین سطح دوباره'),
                onTap: () => push(context, const PlacementTest()),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.delete_forever_rounded, color: kBad),
                title: const Text('پاک کردن همه پیشرفت‌ها'),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('مطمئنی؟'),
                      content: const Text('همه امتیازها، کارت‌های مرور و تنظیمات پاک می‌شوند.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نه')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('پاک کن')),
                      ],
                    ),
                  );
                  if (ok == true) await Store.resetAll();
                },
              ),
            ]),
          ),
          const SectionTitle('درباره شاوکس'),
          const InfoBox(
              'Shavix 2.0 — آموزش انگلیسی برای فارسی‌زبان‌ها.\n'
              '۳۶۰۰ واژه با معنی فارسی، مرور فاصله‌دار، TPRS، گرامر به فارسی، دکتر لهجه، تله فینگلیش، بازی‌ها، '
              'مصاحبه گفتاری، تکالیف و پیام صوتی استاد و کلاس آنلاین زنده.\n'
              'همه بخش‌های آموزشی بدون اینترنت کار می‌کنند.',
              icon: Icons.info_outline_rounded,
              color: kBrand),
        ]),
      ),
    );
  }
}

// ============================ ONBOARDING ============================
class Onboarding extends StatefulWidget {
  final VoidCallback onDone;
  const Onboarding({super.key, required this.onDone});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final ctrl = TextEditingController();
  final pc = PageController();
  int page = 0;
  String avatar = Store.avatar;

  static const slides = [
    ['🎧', 'بشنو، بگو، بخوان، بنویس', 'چهار مهارت با تمرین‌های هوشمند و تشخیص گفتار — تقریباً همه چیز بدون اینترنت.'],
    ['📖', 'یادگیری با داستان (TPRS)', 'مثل کودکی که زبان مادری را یاد می‌گیرد: داستان، سؤال، تکرار طبیعی.'],
    ['🩺', 'مخصوص فارسی‌زبان‌ها', 'دکتر لهجه و تله فینگلیش دقیقاً روی اشتباهاتی کار می‌کنند که ما ایرانی‌ها داریم.'],
    ['👩‍🏫', 'همراه استادت', 'تکلیف، آزمون، پیام صوتی و کلاس زنده با استاد شقایق یعقوبی.'],
  ];

  @override
  void dispose() {
    ctrl.dispose();
    pc.dispose();
    super.dispose();
  }

  void _finish({required bool test}) {
    Store.name = ctrl.text.trim();
    Store.avatar = avatar;
    Store.onboarded = true;
    if (test) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlacementTest(onDone: () {
            Navigator.of(context).pop();
            widget.onDone();
          })));
    } else {
      Store.level = 0;
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = page == slides.length;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2D2340), Color(0xFF8E72D6), Color(0xFFB98AD0)], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        child: SafeArea(
          child: Column(children: [
            const SizedBox(height: 20),
            const En('Shavix', style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
            const Text('انگلیسی را مثل زبان مادری‌ات یاد بگیر', style: TextStyle(color: Colors.white70)),
            Expanded(
              child: PageView(
                controller: pc,
                onPageChanged: (p) => setState(() => page = p),
                children: [
                  for (final s in slides)
                    Padding(
                      padding: const EdgeInsets.all(30),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          width: 150,
                          height: 150,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(35)),
                          child: Center(child: Text(s[0], style: const TextStyle(fontSize: 76))),
                        ),
                        const SizedBox(height: 26),
                        Text(s[1], textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 10),
                        Text(s[2], textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.7)),
                      ]),
                    ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: cardColor(context), borderRadius: BorderRadius.circular(28)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('خودت را معرفی کن', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 12),
                        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                          for (final a in Store.avatars)
                            Pressable(
                              onTap: () => setState(() => avatar = a),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: avatar == a ? kBrand.withAlpha(40) : null,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: avatar == a ? kBrand : Colors.transparent, width: 2),
                                ),
                                child: Text(a, style: const TextStyle(fontSize: 28)),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 12),
                        TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'اسمت چیست؟', prefixIcon: Icon(Icons.person_rounded))),
                        const SizedBox(height: 6),
                        Text('استادت با همین نام تو را می‌بیند و برایت تکلیف می‌فرستد.', style: TextStyle(color: softText(context), fontSize: 12)),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                          onPressed: () => _finish(test: true),
                          icon: const Icon(Icons.psychology_alt_rounded),
                          label: const Text('آزمون تعیین سطح (پیشنهادی)'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                          onPressed: () => _finish(test: false),
                          child: const Text('از صفر شروع می‌کنم'),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k <= slides.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: k == page ? 22 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(k == page ? 255 : 90), borderRadius: BorderRadius.circular(6)),
                ),
            ]),
            const SizedBox(height: 14),
            if (!last)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: kBrand),
                    onPressed: () => pc.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
                    child: const Text('بعدی', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  ),
                ),
              )
            else
              const SizedBox(height: 20),
          ]),
        ),
      ),
    );
  }
}
