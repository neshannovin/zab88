import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../data/content.dart';
import '../data/vocab.dart';
import 'common.dart';
import 'quiz.dart';
import 'speak.dart';
import 'calm_focus.dart';
import 'constellation.dart';
import 'picture_game.dart';
import 'word_visual.dart';

/// Mixed vocabulary questions (meaning, reverse meaning, listening, spelling).
List<QItem> wordQuiz(List<Word> words, int n, {Random? rnd}) {
  final r = rnd ?? Random();
  final pool = List<Word>.from(words)..shuffle(r);
  final out = <QItem>[];
  for (var k = 0; k < n; k++) {
    final w = pool[k % pool.length];
    switch (k % 4) {
      case 0:
        out.add(QItem.mcq(sub: 'معنی این کلمه چیست؟', prompt: w.en, opts: [w.fa, ...Vocab.distractorsFa(w, 3, r)], optionsEn: false, r: r));
        break;
      case 1:
        out.add(QItem.mcq(sub: 'معادل انگلیسی کدام است؟', prompt: w.fa, promptEn: false, opts: [w.en, ...Vocab.distractorsEn(w, 3, r)], r: r));
        break;
      case 2:
        out.add(QItem.mcq(sub: 'بشنو و معنی را انتخاب کن', audio: w.en, opts: [w.fa, ...Vocab.distractorsFa(w, 3, r)], optionsEn: false, r: r));
        break;
      default:
        out.add(QItem(sub: 'بشنو و بنویس (معنی: ${w.fa})', audio: w.en, accept: [w.en]));
    }
  }
  out.shuffle(r);
  return out;
}

const bookColors = <List<Color>>[kAurora, kOcean, kMint, kSunset, kRose, kNight];

Color strengthColor(int s) => const [Color(0xFFB8B3D6), Color(0xFFF2AFA4), Color(0xFFF2C38B), Color(0xFF9CC3EE), Color(0xFF8E72D6), Color(0xFF5FC4A6)][s.clamp(0, 5)];
String strengthLabel(int s) => const ['جدید', 'تازه دیده', 'در حال یادگیری', 'آشنا', 'قوی', 'تسلط کامل'][s.clamp(0, 5)];

class StrengthDots extends StatelessWidget {
  final int s;
  const StrengthDots(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var k = 1; k <= 5; k++)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(shape: BoxShape.circle, color: k <= s ? strengthColor(s) : strengthColor(0).withAlpha(90)),
          ),
      ]);
}

/// Beautiful bottom sheet with every detail of a word.
Future<void> showWordSheet(BuildContext context, Word w) {
  Voice.say(w.en);
  final hook = TextEditingController(text: Store.hook(w.id));
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: cardColor(c), borderRadius: const BorderRadius.vertical(top: Radius.circular(30))),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.92),
        child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Colors.grey.withAlpha(90), borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 14),
          Center(child: WordArt(w, size: 260, height: 170, radius: 28)),
          WordPhotoActions(w),
          GradientBox(
            colors: bookColors[w.book],
            child: Column(children: [
              En(w.en, align: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SpeakButton(w.en, color: Colors.white, size: 30),
                SpeakButton(w.en, rate: 0.22, color: Colors.white, size: 30),
              ]),
              Text('کتاب ${w.book + 1} • درس ${w.unit + 1} • ${strengthLabel(Store.strength(w.id))}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
              for (final ch in w.en.toUpperCase().split(''))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(color: kBrand.withAlpha(22), borderRadius: BorderRadius.circular(6)),
                  child: Text(ch, style: const TextStyle(fontWeight: FontWeight.w900, color: kBrand)),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: hook,
            decoration: const InputDecoration(labelText: '🧠 تصویر ذهنی / جمله خودت با این کلمه', isDense: true),
            onChanged: (v) => Store.setHook(w.id, v.trim()),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  Store.card(w.id);
                  Store.saveSrs();
                  Store.refresh();
                  Navigator.pop(c);
                  toast(context, '«${w.en}» به جعبه مرور اضافه شد');
                },
                icon: const Icon(Icons.add_task_rounded),
                label: const Text('افزودن به مرور'),
              ),
            ),
          ]),
        ])),
      ),
    ),
  ).whenComplete(() => Store.refresh());
}

class VocabHome extends StatefulWidget {
  const VocabHome({super.key});
  @override
  State<VocabHome> createState() => _VocabHomeState();
}

class _VocabHomeState extends State<VocabHome> {
  String q = '';

  List<Word> _search() {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return [];
    final out = <Word>[];
    for (final b in Vocab.books) {
      for (final w in b) {
        if (w.id.startsWith(t) || w.fa.contains(t)) out.add(w);
        if (out.length >= 40) return out;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) {
        final due = Store.dueIds().where((id) => Vocab.byId.containsKey(id)).toList();
        final stub = Store.stubborn().where((id) => Vocab.byId.containsKey(id)).toList();
        final total = Vocab.byId.length;
        final res = _search();
        return Scaffold(
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
              HeroHeader(
                title: 'واژگان',
                subtitle: '$total واژه با معنی فارسی در ۶ کتاب و ${Vocab.books.fold<int>(0, (a, b) => a + (b.length / 20).ceil())} درس',
                icon: Icons.style_rounded,
                colors: kAurora,
                bottom: Row(children: [
                  _stat('${Store.learnedCount}', 'یادگرفته'),
                  _stat('${Store.masteredCount}', 'تسلط'),
                  _stat('${due.length}', 'مرور امروز'),
                ]),
              ),
              TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جستجو در ۳۶۰۰ واژه (انگلیسی یا فارسی)...'),
              ),
              if (res.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final w in res)
                  SoftCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    onTap: () => showWordSheet(context, w),
                    child: Row(children: [
                      WordArt(w, size: 38, radius: 12, photo: false),
                      const SizedBox(width: 10),
                      Expanded(child: En(w.en, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                      Flexible(child: Text(w.fa, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 8),
                      StrengthDots(Store.strength(w.id)),
                    ]),
                  ),
              ] else if (q.trim().isNotEmpty)
                const EmptyState(Icons.search_off_rounded, 'واژه‌ای پیدا نشد'),
              if (q.trim().isEmpty) ...[
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: _action(
                      context,
                      due.isEmpty ? '🎉 مروری نمانده' : 'مرور ${due.length} کارت',
                      'جعبه لایتنر هوشمند',
                      Icons.replay_circle_filled_rounded,
                      due.isEmpty ? kMint : kRose,
                      due.isEmpty ? null : () => push(context, FlashcardsPage(title: 'مرور امروز', words: due.take(60).map((e) => Vocab.byId[e]!).toList())),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _action(
                      context,
                      'کلمات سرسخت (${stub.length})',
                      'کلماتی که بارها فراموش شده‌اند',
                      Icons.local_fire_department_rounded,
                      kSunset,
                      stub.isEmpty ? null : () => push(context, FlashcardsPage(title: 'کلمات سرسخت', words: stub.take(30).map((e) => Vocab.byId[e]!).toList())),
                    ),
                  ),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: _action(context, 'کهکشان من \u2728', '${Store.learnedCount} ستاره از واژه‌های یادگرفته', Icons.auto_awesome_rounded, kNight,
                        () => push(context, const ConstellationPage())),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _action(context, 'جلسه آرام ۵ دقیقه', 'تنفس، تمرکز و مرور تصویری', Icons.spa_rounded, kOcean, () => push(context, const CalmFocusPage())),
                  ),
                ]),
                _action(context, 'حدس از روی تصویر \uD83D\uDDBC', 'تصویر را ببین، واژه را پیدا کن', Icons.image_rounded, kRose, () => push(context, const PictureGamePage())),
                const SectionTitle('کتاب‌ها'),
                LayoutBuilder(builder: (context, cons) {
                  final cols = cons.maxWidth >= 1000 ? 3 : (cons.maxWidth >= 700 ? 2 : 1);
                  if (cols == 1) {
                    return Column(children: [for (var b = 0; b < Vocab.books.length; b++) FadeIn(index: b, child: _bookCard(context, b))]);
                  }
                  final w = (cons.maxWidth - 12 * (cols - 1)) / cols;
                  return Wrap(spacing: 12, runSpacing: 0, children: [
                    for (var b = 0; b < Vocab.books.length; b++) SizedBox(width: w, child: FadeIn(index: b, child: _bookCard(context, b))),
                  ]);
                }),
              ],
            ]),
          ),
        );
      },
    );
  }

  Widget _stat(String v, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(v, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            Text(l, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );

  Widget _action(BuildContext c, String t, String s, IconData ic, List<Color> cols, VoidCallback? f) => GradientBox(
        colors: f == null ? [Colors.blueGrey, Colors.blueGrey.shade300] : cols,
        padding: const EdgeInsets.all(14),
        onTap: f,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ic, color: Colors.white, size: 28),
          const SizedBox(height: 8),
          Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          Text(s, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
      );

  Widget _bookCard(BuildContext context, int b) {
    final total = Vocab.books[b].length;
    final learned = Vocab.books[b].where((w) => Store.known(w.id)).length;
    final title = Vocab.bookTitles[b];
    return GradientBox(
      colors: bookColors[b],
      padding: const EdgeInsets.all(16),
      onTap: () => push(context, BookPage(book: b)),
      child: Row(children: [
        ProgressRing(
          value: total == 0 ? 0 : learned / total,
          size: 64,
          stroke: 7,
          colors: const [Colors.white, Color(0xFFFFF0B3)],
          child: Text('${b + 1}', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('$learned از $total کلمه • ${Vocab.unitCount(b)} درس', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            const SizedBox(height: 8),
            En(Vocab.books[b].take(4).map((w) => w.en).join(' · '), maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ),
        const Icon(Icons.chevron_left_rounded, color: Colors.white),
      ]),
    );
  }
}

class BookPage extends StatelessWidget {
  final int book;
  const BookPage({super.key, required this.book});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) => Scaffold(
        appBar: AppBar(title: Text(Vocab.bookTitles[book])),
        body: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverToBoxAdapter(
              child: GradientBox(
                colors: bookColors[book],
                onTap: () => push(context, QuizRunner(title: 'آزمون جامع کتاب ${book + 1}', items: wordQuiz(Vocab.books[book], 30), skill: 'exam', timeLimitSec: 900)),
                child: const Row(children: [
                  Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 36),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('آزمون جامع کتاب', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                      Text('۳۰ سؤال • ۱۵ دقیقه • شنیداری، املا و معنی', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                  ),
                  Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 34),
                ]),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 168, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.86),
              delegate: SliverChildBuilderDelegate(
                childCount: Vocab.unitCount(book),
                (c, u) {
                  final stars = Store.unitStars(book, u);
                  final words = Vocab.unit(book, u);
                  final learned = words.where((w) => Store.known(w.id)).length;
                  final done = stars > 0;
                  return Pressable(
                    onTap: () => push(context, UnitPage(book: book, unit: u)),
                    child: Container(
                      decoration: BoxDecoration(
                        color: cardColor(context),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: softShadow(context, bookColors[book].first),
                        border: Border.all(color: done ? kGood.withAlpha(120) : Colors.transparent, width: 2),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        ProgressRing(
                          value: words.isEmpty ? 0 : learned / words.length,
                          size: 52,
                          stroke: 6,
                          colors: bookColors[book],
                          track: bookColors[book].first.withAlpha(30),
                          child: Text('${u + 1}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                        ),
                        const SizedBox(height: 6),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          for (var s = 0; s < 3; s++) Icon(s < stars ? Icons.star_rounded : Icons.star_border_rounded, size: 17, color: kAccent),
                        ]),
                        En(words.isEmpty ? '' : words.first.en, style: TextStyle(fontSize: 11, color: softText(context))),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class UnitPage extends StatefulWidget {
  final int book, unit;
  const UnitPage({super.key, required this.book, required this.unit});
  @override
  State<UnitPage> createState() => _UnitPageState();
}

class _UnitPageState extends State<UnitPage> {
  int mode = 0; // 0 cards, 1 list, 2 grid
  int page = 0;
  final flipped = <String>{};
  final pc = PageController(viewportFraction: 0.84);

  int get book => widget.book;
  int get unit => widget.unit;
  List<Color> get cols => bookColors[book];

  @override
  void dispose() {
    pc.dispose();
    _wideCtrl?.dispose();
    for (final c in _oldCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _exam(List<Word> words) async {
    final res = await push<List<bool>>(context, QuizRunner(title: 'آزمون درس ${unit + 1}', items: wordQuiz(words, 12), skill: 'exam'));
    if (res == null || res.isEmpty) return;
    final pct = res.where((e) => e).length / res.length;
    Store.setUnitStars(book, unit, pct >= 0.95 ? 3 : (pct >= 0.8 ? 2 : (pct >= 0.6 ? 1 : 0)));
    Store.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final words = Vocab.unit(book, unit);
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) {
        final learned = words.where((w) => Store.known(w.id)).length;
        final stars = Store.unitStars(book, unit);
        final acts = <List<dynamic>>[
          ['فلش‌کارت', Icons.style_rounded, kAurora, () => push(context, FlashcardsPage(title: 'درس ${unit + 1}', words: words))],
          ['جفت‌سازی', Icons.extension_rounded, kOcean, () => push(context, MatchGame(words: words))],
          ['پادکست', Icons.podcasts_rounded, kNight, () => push(context, PodcastPage(words: words, title: 'درس ${unit + 1}'))],
          ['بشنو و بزن', Icons.hearing_rounded, [kTeal, kGood], () {
            final r = Random();
            push(context, QuizRunner(title: 'شنیداری لغات', skill: 'listening', items: [
              for (final w in (List<Word>.from(words)..shuffle(r)).take(10))
                QItem.mcq(sub: 'بشنو و معنی را انتخاب کن', audio: w.en, opts: [w.fa, ...Vocab.distractorsFa(w, 3, r)], optionsEn: false, r: r),
            ]));
          }],
          ['تلفظ', Icons.mic_rounded, kSunset, () => push(context, SpeakDrill(title: 'تلفظ لغات', items: [for (final w in words) SpeakItem(w.en, w.fa)]))],
          ['املا', Icons.spellcheck_rounded, kRose, () => push(context, QuizRunner(title: 'املا', skill: 'writing', items: [
                for (final w in (List<Word>.from(words)..shuffle()).take(10)) QItem(sub: 'بشنو و بنویس (معنی: ${w.fa})', audio: w.en, accept: [w.en]),
              ]))],
          ['آزمون', Icons.workspace_premium_rounded, [kAccent, kOrange], () => _exam(words)],
        ];
        return Scaffold(
          appBar: AppBar(title: Text('کتاب ${book + 1} • درس ${unit + 1}')),
          body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GradientBox(
                colors: cols,
                child: Row(children: [
                  ProgressRing(
                    value: learned / max(1, words.length),
                    size: 78,
                    colors: const [Colors.white, Color(0xFFFFF0B3)],
                    child: Text('$learned/${words.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('درس ${unit + 1}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                      Text(Vocab.bookTitles[book], style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                      const SizedBox(height: 6),
                      Row(children: [
                        for (var s = 0; s < 3; s++) Icon(s < stars ? Icons.star_rounded : Icons.star_border_rounded, color: const Color(0xFFFFE08A)),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
            LayoutBuilder(builder: (context, cons) {
              if (cons.maxWidth >= 720) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Row(children: [
                    for (var k = 0; k < acts.length; k++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(left: k == acts.length - 1 ? 0 : 10),
                          child: _actTile(acts[k], height: 96),
                        ),
                      ),
                  ]),
                );
              }
              return SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                itemCount: acts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (c, k) => SizedBox(width: 92, child: _actTile(acts[k])),
              ),
            );
            }),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: MaxWidth(520, child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, icon: Icon(Icons.view_carousel_rounded), label: Text('کارت')),
                  ButtonSegment(value: 1, icon: Icon(Icons.view_list_rounded), label: Text('فهرست')),
                  ButtonSegment(value: 2, icon: Icon(Icons.grid_view_rounded), label: Text('شبکه')),
                ],
                selected: {mode},
                onSelectionChanged: (v) => setState(() => mode = v.first),
              )),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: mode == 0 ? _cards(words) : (mode == 1 ? _list(words) : _grid(words)),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: InfoBox('روش «کلیدواژه»: برای هر کلمه یک تصویر ذهنی خنده‌دار با یک کلمه فارسیِ هم‌صدا بساز. مثال: pale (رنگ‌پریده) ← «پیل» (فیل) رنگ‌پریده‌ای که ترسیده! روی هر کلمه بزن و تصویرت را بنویس.'),
            ),
          ]),
        );
      },
    );
  }

  Widget _actTile(List<dynamic> a, {double? height}) => Pressable(
        onTap: a[3] as VoidCallback,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: a[2] as List<Color>, begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: (a[2] as List<Color>).first.withAlpha(70), blurRadius: 10, offset: const Offset(0, 5))],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(a[1] as IconData, color: Colors.white, size: 30),
            const SizedBox(height: 6),
            Text(a[0] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ]),
        ),
      );

  PageController? _wideCtrl;
  final List<PageController> _oldCtrls = [];
  double _wideFrac = 0;

  PageController _ctrlFor(double width) {
    if (width < 720) return pc;
    final frac = (440 / width).clamp(0.3, 0.84);
    if (_wideCtrl == null || (frac - _wideFrac).abs() > 0.02) {
      final old = _wideCtrl;
      if (old != null) _oldCtrls.add(old); // disposed later, it may still be attached this frame
      _wideFrac = frac;
      _wideCtrl = PageController(viewportFraction: frac, initialPage: page);
    }
    return _wideCtrl!;
  }

  void _go(PageController c, int to, int n) {
    if (to < 0 || to >= n) return;
    c.animateToPage(to, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Widget _cards(List<Word> words) => LayoutBuilder(key: const ValueKey('cards'), builder: (context, cons) {
        final wide = cons.maxWidth >= 720;
        final ctrl = _ctrlFor(cons.maxWidth);
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(ctrl, page + 1, words.length),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(ctrl, page - 1, words.length),
            const SingleActivator(LogicalKeyboardKey.space): () => Voice.say(words[page].en),
          },
          child: Focus(autofocus: wide, child: _cardsBody(words, ctrl, wide)),
        );
      });

  Widget _cardsBody(List<Word> words, PageController ctrl, bool wide) => Column(children: [
        Row(children: [
          if (wide)
            IconButton.filledTonal(
              tooltip: 'قبلی',
              onPressed: page > 0 ? () => _go(ctrl, page - 1, words.length) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          Expanded(
            child: SizedBox(
          height: wide ? 430 : 410,
          child: PageView.builder(
            controller: ctrl,
            itemCount: words.length,
            onPageChanged: (p) {
              setState(() => page = p);
              Voice.say(words[p].en);
            },
            itemBuilder: (c, k) {
              final w = words[k];
              final f = flipped.contains(w.id);
              final hook = Store.hook(w.id);
              return AnimatedPadding(
                duration: const Duration(milliseconds: 250),
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: k == page ? 4 : 22),
                child: Pressable(
                  onTap: () => setState(() => f ? flipped.remove(w.id) : flipped.add(w.id)),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, a) => ScaleTransition(scale: Tween<double>(begin: 0.9, end: 1).animate(a), child: FadeTransition(opacity: a, child: child)),
                    child: Container(
                      key: ValueKey('${w.id}$f'),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: f ? kSunset : cols, begin: Alignment.topRight, end: Alignment.bottomLeft),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [BoxShadow(color: (f ? kOrange : cols.first).withAlpha(80), blurRadius: 22, offset: const Offset(0, 10))],
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        Row(children: [
                          Pill('${k + 1}/${words.length}', color: Colors.white24),
                          const Spacer(),
                          StrengthDots(Store.strength(w.id)),
                        ]),
                        const Spacer(),
                        if (!f) ...[
                          WordArt(w, size: wide ? 170 : 150, height: wide ? 130 : 120, radius: 24),
                          const SizedBox(height: 12),
                          En(w.en, align: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          const Text('لمس کن تا معنی را ببینی', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ] else ...[
                          WordArt(w, size: 96, height: 76, radius: 18),
                          const SizedBox(height: 10),
                          Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          En(w.en, style: const TextStyle(color: Colors.white70, fontSize: 18)),
                          if (hook.isNotEmpty) ...[const SizedBox(height: 10), Text('🧠 $hook', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))],
                        ],
                        const Spacer(),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          SpeakButton(w.en, color: Colors.white, size: 30),
                          SpeakButton(w.en, rate: 0.22, color: Colors.white, size: 30),
                          IconButton(onPressed: () => showWordSheet(context, w), icon: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 30)),
                        ]),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
          ),
          if (wide)
            IconButton.filledTonal(
              tooltip: 'بعدی',
              onPressed: page < words.length - 1 ? () => _go(ctrl, page + 1, words.length) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < words.length; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: k == page ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(color: k == page ? cols.first : cols.first.withAlpha(60), borderRadius: BorderRadius.circular(4)),
            ),
        ]),
      ]);

  Widget _list(List<Word> words) => Padding(
        key: const ValueKey('list'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(builder: (context, cons) {
          final colCount = cons.maxWidth >= 720 ? 2 : 1;
          final w = (cons.maxWidth - 12 * (colCount - 1)) / colCount;
          return Wrap(spacing: 12, children: [
          for (var k = 0; k < words.length; k++)
            SizedBox(width: w, child: FadeIn(
              index: k,
              child: SoftCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                onTap: () => showWordSheet(context, words[k]),
                child: Row(children: [
                  WordArt(words[k], size: 46, radius: 14, photo: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      En(words[k].en, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(words[k].fa, style: TextStyle(color: softText(context), fontSize: 13)),
                      if (Store.hook(words[k].id).isNotEmpty) Text('🧠 ${Store.hook(words[k].id)}', style: const TextStyle(fontSize: 12, color: kBrand)),
                    ]),
                  ),
                  StrengthDots(Store.strength(words[k].id)),
                  SpeakButton(words[k].en),
                ]),
              ),
            )),
        ]);
        }),
      );

  Widget _grid(List<Word> words) => Padding(
        key: const ValueKey('grid'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: GridView.extent(
          maxCrossAxisExtent: 230,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            for (final w in words)
              Pressable(
                onTap: () => showWordSheet(context, w),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: strengthColor(Store.strength(w.id)).withAlpha(isDark(context) ? 60 : 38),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: strengthColor(Store.strength(w.id)).withAlpha(120), width: 1.5),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    En(w.en, align: TextAlign.center, maxLines: 1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(w.fa, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: softText(context))),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      StrengthDots(Store.strength(w.id)),
                      SpeakButton(w.en, size: 20),
                    ]),
                  ]),
                ),
              ),
          ],
        ),
      );
}

/// Hands-free "podcast" mode: listens through the unit automatically.
class PodcastPage extends StatefulWidget {
  final List<Word> words;
  final String title;
  const PodcastPage({super.key, required this.words, required this.title});
  @override
  State<PodcastPage> createState() => _PodcastPageState();
}

class _PodcastPageState extends State<PodcastPage> {
  int i = 0;
  bool playing = false;
  bool showFa = false;
  int session = 0;

  @override
  void dispose() {
    session++;
    Voice.stop();
    super.dispose();
  }

  Future<void> _loop() async {
    final my = ++session;
    setState(() => playing = true);
    while (mounted && my == session) {
      final w = widget.words[i];
      setState(() => showFa = false);
      await Voice.say(w.en);
      if (!mounted || my != session) return;
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted || my != session) return;
      await Voice.say(w.en, rate: 0.25);
      if (!mounted || my != session) return;
      setState(() => showFa = true);
      await Future.delayed(const Duration(milliseconds: 1800));
      if (!mounted || my != session) return;
      setState(() => i = (i + 1) % widget.words.length);
    }
  }

  void _stop() {
    session++;
    Voice.stop();
    setState(() => playing = false);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.words[i];
    return Scaffold(
      appBar: AppBar(title: Text('پادکست ${widget.title}')),
      body: MaxWidth(720, child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          const InfoBox('حالت دست‌آزاد: گوشی را کنار بگذار؛ هر کلمه دو بار (عادی و آهسته) خوانده می‌شود و معنی‌اش نمایش داده می‌شود. برای پیاده‌روی و رفت‌وآمد عالی است.', icon: Icons.headphones_rounded, color: kBrand),
          const Spacer(),
          ProgressRing(
            value: (i + 1) / widget.words.length,
            size: 230,
            stroke: 12,
            track: kBrand.withAlpha(25),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                En(w.en, align: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                AnimatedOpacity(
                  opacity: showFa ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, color: kBrand, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text('${i + 1} از ${widget.words.length}'),
          const Spacer(),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(iconSize: 40, onPressed: () => setState(() => i = (i - 1 + widget.words.length) % widget.words.length), icon: const Icon(Icons.skip_next_rounded)),
            const SizedBox(width: 16),
            Pressable(
              onTap: playing ? _stop : _loop,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: kAurora), boxShadow: [BoxShadow(color: kBrand.withAlpha(90), blurRadius: 20)]),
                child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 46),
              ),
            ),
            const SizedBox(width: 16),
            IconButton(iconSize: 40, onPressed: () => setState(() => i = (i + 1) % widget.words.length), icon: const Icon(Icons.skip_previous_rounded)),
          ]),
          const SizedBox(height: 20),
        ]),
      )),
    );
  }
}

/// Flashcards with spaced repetition (forgot / hard / good / easy).
class FlashcardsPage extends StatefulWidget {
  final String title;
  final List<Word> words;
  const FlashcardsPage({super.key, required this.title, required this.words});
  @override
  State<FlashcardsPage> createState() => _FlashcardsPageState();
}

class _FlashcardsPageState extends State<FlashcardsPage> {
  late List<Word> queue;
  bool flipped = false;
  bool reverse = false; // Persian -> English
  int done = 0, good = 0;

  @override
  void initState() {
    super.initState();
    queue = List<Word>.from(widget.words);
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakFront());
  }

  @override
  void dispose() {
    Store.saveSrs();
    super.dispose();
  }

  void _speakFront() {
    if (queue.isNotEmpty && !reverse) Voice.say(queue.first.en);
  }

  Future<void> _grade(int g) async {
    final w = queue.removeAt(0);
    Store.card(w.id).review(g);
    done++;
    if (g >= 2) good++;
    Store.refresh();
    if (g == 0) queue.add(w); // see it again in this session
    if (queue.isEmpty) {
      Store.saveSrs();
      await showResult(context, correct: good, total: done, skill: 'vocab');
      if (mounted) Navigator.pop(context);
      return;
    }
    setState(() => flipped = false);
    _speakFront();
  }

  @override
  Widget build(BuildContext context) {
    if (queue.isEmpty) return Scaffold(appBar: AppBar(title: Text(widget.title)), body: const Center(child: Text('کارتی نیست')));
    final w = queue.first;
    final hook = Store.hook(w.id);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.title} • ${queue.length} مانده'),
        actions: [
          IconButton(
            tooltip: 'جهت کارت',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: () => setState(() {
              reverse = !reverse;
              flipped = false;
            }),
          ),
        ],
      ),
      body: SafeArea(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.space): () {
              setState(() => flipped = !flipped);
              if (flipped && reverse) Voice.say(w.en);
            },
            const SingleActivator(LogicalKeyboardKey.digit1): () { if (flipped) _grade(0); },
            const SingleActivator(LogicalKeyboardKey.digit2): () { if (flipped) _grade(1); },
            const SingleActivator(LogicalKeyboardKey.digit3): () { if (flipped) _grade(2); },
            const SingleActivator(LogicalKeyboardKey.digit4): () { if (flipped) _grade(3); },
            const SingleActivator(LogicalKeyboardKey.keyP): () => Voice.say(w.en),
          },
          child: Focus(
            autofocus: true,
            child: MaxWidth(
              680,
              child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() => flipped = !flipped);
                  if (flipped && reverse) Voice.say(w.en);
                },
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                  child: Container(
                    key: ValueKey('${w.id}$flipped$reverse'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: flipped ? kSunset : kAurora,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (!reverse || flipped) ...[
                        WordArt(w, size: 190, height: 140, radius: 26),
                        const SizedBox(height: 14),
                      ],
                      if (!flipped && !reverse || flipped && reverse) ...[
                        En(w.en, align: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
                        SpeakButton(w.en, color: Colors.white, size: 34),
                      ],
                      if (flipped && !reverse || !flipped && reverse)
                        Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold)),
                      if (flipped && hook.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text('🧠 $hook', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                      ],
                      const SizedBox(height: 18),
                      if (!flipped) const Text('برای دیدن پاسخ لمس کن', style: TextStyle(color: Colors.white70)),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (flipped)
              Row(children: [
                _g('یادم نبود', kBad, 0),
                _g('سخت', Colors.orange, 1),
                _g('خوب', kGood, 2),
                _g('آسان', Colors.blue, 3),
              ])
            else
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(onPressed: () {
                  setState(() => flipped = true);
                  if (reverse) Voice.say(w.en);
                }, child: const Text('نمایش پاسخ')),
              ),
            if (isWide(context))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('میان‌بر: Space برگرداندن کارت • P تلفظ • ۱ تا ۴ امتیاز', style: TextStyle(fontSize: 11.5, color: softText(context))),
              ),
          ]),
        ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _g(String t, Color c, int g) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c, minimumSize: const Size.fromHeight(54), padding: EdgeInsets.zero),
            onPressed: () => _grade(g),
            child: Text(t),
          ),
        ),
      );
}

/// Tap-to-match game, 5 pairs per round.
class MatchGame extends StatefulWidget {
  final List<Word> words;
  const MatchGame({super.key, required this.words});
  @override
  State<MatchGame> createState() => _MatchGameState();
}

class _MatchGameState extends State<MatchGame> {
  final r = Random();
  late List<Word> all;
  int round = 0;
  List<Word> cur = [];
  List<Word> left = [], right = [];
  final matched = <String>{};
  Word? selL, selR;
  int mistakes = 0;
  String? flashBad;
  final sw = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    all = List<Word>.from(widget.words)..shuffle(r);
    _setup();
  }

  int get rounds => (all.length / 5).ceil();

  void _setup() {
    cur = all.skip(round * 5).take(5).toList();
    left = List<Word>.from(cur)..shuffle(r);
    right = List<Word>.from(cur)..shuffle(r);
    matched.clear();
    selL = selR = null;
  }

  Future<void> _try() async {
    if (selL == null || selR == null) return;
    if (selL!.id == selR!.id) {
      matched.add(selL!.id);
      Voice.say(selL!.en);
      selL = selR = null;
      setState(() {});
      if (matched.length == cur.length) {
        if (round + 1 < rounds) {
          await Future.delayed(const Duration(milliseconds: 400));
          setState(() {
            round++;
            _setup();
          });
        } else {
          final total = all.length;
          final secs = sw.elapsed.inSeconds;
          await showResult(context, correct: max(0, total - mistakes), total: total, skill: 'vocab', note: 'زمان: $secs ثانیه • اشتباه: $mistakes');
          if (mounted) Navigator.pop(context);
        }
      }
    } else {
      mistakes++;
      setState(() => flashBad = '${selL!.id}|${selR!.id}');
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      setState(() {
        flashBad = null;
        selL = selR = null;
      });
    }
  }

  Widget _cell(Word w, bool isLeft) {
    final done = matched.contains(w.id);
    final sel = isLeft ? selL?.id == w.id : selR?.id == w.id;
    final bad = flashBad != null && sel;
    return Padding(
      padding: const EdgeInsets.all(5),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: done ? 0.25 : 1,
        child: InkWell(
          onTap: done
              ? null
              : () {
                  setState(() {
                    if (isLeft) {
                      selL = w;
                      Voice.say(w.en);
                    } else {
                      selR = w;
                    }
                  });
                  _try();
                },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 62,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: bad ? kBad.withAlpha(60) : (sel ? kBrand.withAlpha(50) : Colors.grey.withAlpha(25)),
              border: Border.all(color: bad ? kBad : (sel ? kBrand : Colors.transparent), width: 2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: isLeft
                ? En(w.en, align: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))
                : Text(w.fa, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('جفت‌سازی • مرحله ${round + 1} از $rounds')),
      body: MaxWidth(820, child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Text('اشتباه: $mistakes', style: const TextStyle(color: kBad)),
          const SizedBox(height: 8),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(children: [for (final w in right) _cell(w, false)])),
              Expanded(child: Column(children: [for (final w in left) _cell(w, true)])),
            ]),
          ),
        ]),
      )),
    );
  }
}
