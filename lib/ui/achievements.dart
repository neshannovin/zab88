import 'package:flutter/material.dart';
import '../classroom/sync.dart';
import '../core/store.dart';
import 'common.dart';

class ShxBadge {
  final String emoji, title, desc;
  final int Function() value;
  final int target;
  const ShxBadge(this.emoji, this.title, this.desc, this.value, this.target);
  bool get unlocked => value() >= target;
  double get progress => (value() / target).clamp(0.0, 1.0);
}

List<ShxBadge> allBadges() => [
      ShxBadge('🔥', 'شعله روشن', '۳ روز پشت سر هم', () => Store.bestStreak, 3),
      ShxBadge('⚡', 'هفته طلایی', '۷ روز پشت سر هم', () => Store.bestStreak, 7),
      ShxBadge('🌋', 'آتشفشان', '۳۰ روز پشت سر هم', () => Store.bestStreak, 30),
      ShxBadge('🌱', 'جوانه', '۵۰ کلمه یاد بگیر', () => Store.learnedCount, 50),
      ShxBadge('🌳', 'درخت واژه', '۳۰۰ کلمه یاد بگیر', () => Store.learnedCount, 300),
      ShxBadge('🏔', 'قله واژگان', '۱۰۰۰ کلمه یاد بگیر', () => Store.learnedCount, 1000),
      ShxBadge('💎', 'الماس', '۱۰۰ کلمه با تسلط کامل', () => Store.masteredCount, 100),
      ShxBadge('⭐', 'ستاره', '۵۰۰ امتیاز', () => Store.xp, 500),
      ShxBadge('🌟', 'ابرستاره', '۵۰۰۰ امتیاز', () => Store.xp, 5000),
      ShxBadge('📖', 'قصه‌گو', '۳ داستان TPRS', () => Store.doneCount('tprs_'), 3),
      ShxBadge('📚', 'کتاب‌خوان', 'همه ۸ داستان', () => Store.doneCount('read_'), 8),
      ShxBadge('🧩', 'گرامردان', '۵ درس گرامر', () => Store.doneCount('gram_'), 5),
      ShxBadge('🎯', 'بی‌نقص', '۵ آزمون با نمره کامل', () => Store.count('perfect'), 5),
      ShxBadge('🏅', 'شاگرد اول', '۱۰ تکلیف تحویل بده', () => Store.count('homework'), 10),
      ShxBadge('🎮', 'گیمر', 'امتیاز ۲۰۰ در رگبار', () => Store.count('blitz_best'), 200),
      ShxBadge('🎤', 'سخنران', '۵۰۰ امتیاز گفتاری', () => Store.skillXp('speaking'), 500),
    ];

class AchievementsPage extends StatefulWidget {
  const AchievementsPage({super.key});
  @override
  State<AchievementsPage> createState() => _AchievementsPageState();
}

class _AchievementsPageState extends State<AchievementsPage> {
  @override
  void initState() {
    super.initState();
    if (ClassSync.roster.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  Future<void> _sync() async {
    await ClassSync.studentSync();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final badges = allBadges();
    final got = badges.where((b) => b.unlocked).length;
    final board = ClassSync.roster.values.toList()..sort((a, b) => ((b['xp'] as num?) ?? 0).compareTo((a['xp'] as num?) ?? 0));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('افتخارات'),
          bottom: const TabBar(tabs: [Tab(text: 'نشان‌ها 🏅'), Tab(text: 'رتبه‌بندی کلاس 🏆')]),
        ),
        body: TabBarView(children: [
          ListView(padding: const EdgeInsets.all(16), children: [
            HeroHeader(title: '$got از ${badges.length} نشان', subtitle: 'با تمرین روزانه نشان‌های بیشتری باز کن', icon: Icons.military_tech_rounded, colors: kSunset),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.78,
              children: [
                for (var i = 0; i < badges.length; i++)
                  FadeIn(
                    index: i,
                    child: SoftCard(
                      margin: EdgeInsets.zero,
                      padding: const EdgeInsets.all(8),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        ProgressRing(
                          value: badges[i].progress,
                          size: 62,
                          stroke: 5,
                          colors: badges[i].unlocked ? kSunset : const [Colors.grey, Colors.blueGrey],
                          track: Colors.grey.withAlpha(40),
                          child: Opacity(opacity: badges[i].unlocked ? 1 : 0.35, child: Text(badges[i].emoji, style: const TextStyle(fontSize: 28))),
                        ),
                        const SizedBox(height: 6),
                        Text(badges[i].title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                        Text(badges[i].desc, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 10.5, color: softText(context))),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
          RefreshIndicator(
            onRefresh: _sync,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              HeroHeader(title: 'رتبه‌بندی کلاس', subtitle: 'هم‌کلاسی‌های استاد ${Store.teacherName} بر اساس امتیاز', icon: Icons.leaderboard_rounded, colors: kAurora),
              if (board.isEmpty) const EmptyState(Icons.wifi_tethering_rounded, 'برای دیدن رتبه‌بندی به اینترنت وصل شو و صفحه را به پایین بکش'),
              for (var i = 0; i < board.length; i++)
                FadeIn(
                  index: i,
                  child: SoftCard(
                    color: board[i]['uid'] == Store.uid ? kBrand.withAlpha(35) : null,
                    child: Row(children: [
                      SizedBox(
                        width: 36,
                        child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 8),
                      Text((board[i]['avatar'] as String?) ?? '🙂', style: const TextStyle(fontSize: 28)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${board[i]['name'] ?? ''}${board[i]['uid'] == Store.uid ? ' (تو)' : ''}', style: const TextStyle(fontWeight: FontWeight.w900)),
                          Text('🔥 ${board[i]['streak'] ?? 0}  •  📚 ${board[i]['learned'] ?? 0}  •  ${Store.levelName((board[i]['level'] as num?)?.toInt() ?? 0)}', style: TextStyle(fontSize: 12, color: softText(context))),
                        ]),
                      ),
                      Pill('${board[i]['xp'] ?? 0} XP', color: i == 0 ? kAccent : kBrand),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
