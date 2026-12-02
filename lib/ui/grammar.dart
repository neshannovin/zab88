import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../data/grammar_data.dart';
import 'common.dart';
import 'quiz.dart';

List<QItem> grammarQuiz(GLesson l, [Random? r]) => [
      for (final q in l.quiz) QItem.mcq(prompt: q[0], opts: [q[1], q[2], q[3]], r: r, sub: 'گزینه درست را انتخاب کن'),
    ];

class GrammarHub extends StatelessWidget {
  const GrammarHub({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.tick,
      builder: (context, _, __) => Scaffold(
        appBar: AppBar(title: const Text('گرامر')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          HeroHeader(
            title: 'گرامر به زبان فارسی',
            subtitle: 'هر درس: توضیح ساده با مقایسه فارسی، مثال صوتی، خطای رایج ایرانی‌ها و آزمونک',
            icon: Icons.account_tree_rounded,
            colors: skillColors['grammar']!,
            bottom: Text('${Store.doneCount('gram_')} از ${kGrammar.length} درس کامل شده', style: const TextStyle(color: Colors.white)),
          ),
          for (var i = 0; i < kGrammar.length; i++)
            FadeIn(
              index: i,
              child: MenuTile(
                icon: Store.done('gram_${kGrammar[i].id}') ? Icons.verified_rounded : Icons.menu_book_rounded,
                color: Store.done('gram_${kGrammar[i].id}') ? kGood : const Color(0xFFA68BE0),
                title: '${kGrammar[i].emoji}  ${kGrammar[i].title}',
                subtitle: '${kGrammar[i].titleEn} • سطح ${Store.levelName(kGrammar[i].level)}',
                onTap: () => push(context, GrammarLessonPage(lesson: kGrammar[i])),
              ),
            ),
        ]),
      ),
    );
  }
}

class GrammarLessonPage extends StatelessWidget {
  final GLesson lesson;
  final void Function(int correct, int total)? onComplete;
  const GrammarLessonPage({super.key, required this.lesson, this.onComplete});

  @override
  Widget build(BuildContext context) {
    final l = lesson;
    return Scaffold(
      appBar: AppBar(title: Text(l.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HeroHeader(title: '${l.emoji} ${l.title}', subtitle: l.titleEn, colors: skillColors['grammar']!, icon: Icons.school_rounded),
        const SectionTitle('نکته‌ها'),
        for (var i = 0; i < l.points.length; i++)
          FadeIn(
            index: i,
            child: SoftCard(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 13, backgroundColor: const Color(0xFFA68BE0), child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                const SizedBox(width: 10),
                Expanded(child: Text(l.points[i], style: const TextStyle(height: 1.75))),
              ]),
            ),
          ),
        const SectionTitle('مثال‌ها'),
        for (final e in l.examples)
          SoftCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  En(e.en, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(e.fa, style: TextStyle(color: softText(context))),
                ]),
              ),
              SpeakButton(e.en),
            ]),
          ),
        InfoBox(l.persianTrap, icon: Icons.warning_amber_rounded, color: kBad),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () async {
            final res = await push<List<bool>>(context, QuizRunner(title: 'آزمونک: ${l.title}', items: grammarQuiz(l), skill: 'grammar'));
            if (res == null) return;
            final c = res.where((e) => e).length;
            if (c >= 3) Store.markDone('gram_${l.id}');
            Store.refresh();
            onComplete?.call(c, res.length);
            if (onComplete != null && context.mounted) Navigator.pop(context);
          },
          icon: const Icon(Icons.quiz_rounded),
          label: const Text('آزمونک این درس'),
        ),
      ]),
    );
  }
}
