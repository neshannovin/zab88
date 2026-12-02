import 'dart:math';
import 'package:flutter/material.dart';
import '../data/content.dart';
import 'common.dart';
import 'quiz.dart';
import 'speak.dart';

/// "Accent Doctor": drills that target the exact sounds Persian speakers struggle with.
class AccentHub extends StatelessWidget {
  const AccentHub({super.key});

  List<QItem> _pairQuiz(PairSet p) {
    final r = Random();
    final items = <QItem>[];
    for (var k = 0; k < 2; k++) {
      for (final pr in p.pairs) {
        final t = r.nextInt(2);
        items.add(QItem(
          sub: 'کدام کلمه را شنیدی؟',
          audio: pr[t],
          options: pr,
          answer: t,
          explain: '${pr[0]} ↔ ${pr[1]}',
        ));
      }
    }
    items.shuffle(r);
    return items.take(12).toList();
  }

  List<QItem> _stressQuiz() {
    final r = Random();
    final l = List<List<String>>.from(Content.stress)..shuffle(r);
    return [
      for (final s in l.take(12))
        () {
          final syl = s[0].split('-');
          final opts = <String>[
            for (var i = 0; i < syl.length; i++)
              [for (var j = 0; j < syl.length; j++) j == i ? syl[j].toUpperCase() : syl[j].toLowerCase()].join('-'),
          ];
          return QItem(
            sub: 'تکیه (استرس) روی کدام بخش است؟ بخش با حروف بزرگ = بخش تکیه‌دار',
            audio: syl.join(''),
            options: opts,
            answer: int.parse(s[1]),
          );
        }(),
    ];
  }

  List<QItem> _edQuiz() {
    final r = Random();
    final l = List<List<String>>.from(Content.edEndings)..shuffle(r);
    return [
      for (final e in l.take(12))
        QItem(
          prompt: e[0],
          sub: 'پایانه -ed در این فعل چطور تلفظ می‌شود؟',
          audio: e[0],
          options: const ['/t/  (مثل walkt)', '/d/  (مثل playd)', '/ɪd/  (مثل wantid)'],
          answer: int.parse(e[1]),
          explain: 'قانون: بعد از t و d ← /ɪd/ ؛ بعد از صداهای بی‌واک (p, k, s, sh, ch, f) ← /t/ ؛ بقیه ← /d/. ایرانی‌ها معمولاً همه را «اِد» می‌گویند!',
        ),
    ];
  }

  List<QItem> _silentQuiz() {
    final r = Random();
    final l = List<List<String>>.from(Content.silent)..shuffle(r);
    return [
      for (final e in l.take(12))
        () {
          final letters = e[0].toLowerCase().split('').toSet().where((c) => c != e[1]).toList()..shuffle(r);
          return QItem.mcq(
            prompt: e[0],
            sub: 'کدام حرف در این کلمه خوانده نمی‌شود؟ (اول گوش کن)',
            audio: e[0],
            opts: [e[1], ...letters.take(2)],
            r: r,
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دکتر لهجه 🩺')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const HeroHeader(
          title: 'دکتر لهجه 🩺',
          subtitle: 'صداهایی که در فارسی نیستند، مهم‌ترین عامل «لهجه ایرانی»اند. برای هر گروه اول «تشخیص» و بعد «تلفظ» را تمرین کن.',
          icon: Icons.healing_rounded,
          colors: kSunset,
        ),
        for (final p in Content.pairSets)
          SoftCard(
            child: Padding(
              padding: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(p.tip, style: const TextStyle(height: 1.6)),
                const SizedBox(height: 6),
                En(p.pairs.take(4).map((e) => '${e[0]} / ${e[1]}').join('   •   '), style: const TextStyle(color: kBrand)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.hearing_rounded),
                      label: const Text('تشخیص'),
                      onPressed: () => push(context, QuizRunner(title: p.title, items: _pairQuiz(p), skill: 'listening')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.mic_rounded),
                      label: const Text('تلفظ'),
                      onPressed: () => push(
                          context,
                          SpeakDrill(
                            title: p.title,
                            intro: p.tip,
                            items: [for (final pr in p.pairs) for (final w in pr) SpeakItem(w, 'جفت کمینه: ${pr[0]} / ${pr[1]}')],
                          )),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        MenuTile(
          icon: Icons.record_voice_over_rounded,
          color: Colors.teal,
          title: 'خوشه صامت‌ها (بدون «اِ» اضافه!)',
          subtitle: 'school, street, sport ... نه «اِسکول»',
          onTap: () => push(context, SpeakDrill(title: 'خوشه صامت‌ها', intro: Content.clusterTip, items: [for (final w in Content.clusters) SpeakItem(w, 'بدون مصوت اضافه در ابتدا')])),
        ),
        MenuTile(
          icon: Icons.graphic_eq_rounded,
          color: Colors.deepOrange,
          title: 'تکیه کلمه (Word Stress)',
          subtitle: 'PHOtograph یا phoTOgraphy؟',
          onTap: () => push(context, QuizRunner(title: 'تکیه کلمه', items: _stressQuiz(), skill: 'listening')),
        ),
        MenuTile(
          icon: Icons.history_rounded,
          color: Colors.indigo,
          title: 'تلفظ -ed گذشته',
          subtitle: '/t/ ، /d/ یا /ɪd/؟',
          onTap: () => push(context, QuizRunner(title: 'پایانه -ed', items: _edQuiz(), skill: 'listening')),
        ),
        MenuTile(
          icon: Icons.volume_off_rounded,
          color: Colors.brown,
          title: 'حروف بی‌صدا (Silent Letters)',
          subtitle: 'knife, island, Wednesday...',
          onTap: () => push(context, QuizRunner(title: 'حروف بی‌صدا', items: _silentQuiz(), skill: 'listening')),
        ),
      ]),
    );
  }
}
