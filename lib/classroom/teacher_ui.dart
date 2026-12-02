import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/store.dart';
import '../data/content.dart';
import '../data/grammar_data.dart';
import '../data/vocab.dart';
import '../ui/common.dart';
import '../ui/mailbox.dart';
import '../ui/quiz.dart';
import '../ui/voice_widgets.dart';
import 'board.dart';
import 'class_service.dart';
import 'class_ui.dart';
import 'sync.dart';

class TeacherHome extends StatefulWidget {
  const TeacherHome({super.key});
  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  late TeacherData data = ClassSync.cachedTeacher();
  bool loading = false;
  String query = '';
  String? code;
  final noticeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    noticeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => loading = true);
    final d = await ClassSync.teacherFetch();
    if (!mounted) return;
    setState(() {
      loading = false;
      if (d != null) data = d;
    });
    if (d == null) toast(context, 'اتصال برقرار نشد؛ آخرین اطلاعات ذخیره‌شده نمایش داده می‌شود');
  }

  List<Map<String, dynamic>> get students {
    final l = data.roster.values.toList()..sort((a, b) => ((b['seen'] as num?) ?? 0).compareTo((a['seen'] as num?) ?? 0));
    if (query.trim().isEmpty) return l;
    return l.where((s) => ((s['name'] as String?) ?? '').contains(query.trim())).toList();
  }

  int get pendingReviews {
    var n = 0;
    data.subs.forEach((k, v) {
      final parts = k.split('/');
      if (parts.length == 2 && ClassSync.sentFeedback(parts[0], parts[1]) == null) n++;
    });
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final activeToday = data.roster.values.where((s) => DateTime.now().millisecondsSinceEpoch - ((s['seen'] as num?) ?? 0) < 86400000).length;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('پنل استاد'),
          actions: [
            loading
                ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(onPressed: _refresh, icon: const Icon(Icons.sync_rounded)),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(icon: Icon(Icons.groups_rounded), text: 'دانش‌آموزان'),
            Tab(icon: Icon(Icons.assignment_rounded), text: 'تکالیف'),
            Tab(icon: Icon(Icons.live_tv_rounded), text: 'کلاس زنده'),
            Tab(icon: Icon(Icons.settings_rounded), text: 'تنظیمات'),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => push(context, Composer(roster: data.roster)).then((_) => setState(() {})),
          icon: const Icon(Icons.add_rounded),
          label: const Text('تکلیف / آزمون جدید'),
        ),
        body: TabBarView(children: [
          _studentsTab(activeToday),
          _assignmentsTab(),
          _liveTab(),
          _settingsTab(),
        ]),
      ),
    );
  }

  Widget _studentsTab(int activeToday) => RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
          GradientBox(
            colors: kNight,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('سلام استاد ${Store.teacherName} 🌷', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(children: [
                _kpi('${data.roster.length}', 'دانش‌آموز'),
                _kpi('$activeToday', 'فعال امروز'),
                _kpi('$pendingReviews', 'منتظر بررسی'),
                _kpi('${Store.sent.length}', 'تکلیف'),
              ]),
            ]),
          ),
          TextField(onChanged: (v) => setState(() => query = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جستجوی دانش‌آموز...')),
          const SizedBox(height: 8),
          if (data.roster.isEmpty)
            const EmptyState(Icons.group_add_rounded,
                'هنوز دانش‌آموزی ثبت نشده.\nدانش‌آموزان کافی است برنامه را نصب کنند و نامشان را وارد کنند؛ به‌طور خودکار اینجا ظاهر می‌شوند.'),
          for (var i = 0; i < students.length; i++) FadeIn(index: i, child: _studentCard(students[i])),
        ]),
      );

  Widget _kpi(String v, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withAlpha(35), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(v, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            Text(l, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );

  Widget _studentCard(Map<String, dynamic> s) {
    final uid = s['uid'] as String;
    final seen = (s['seen'] as num?)?.toInt() ?? 0;
    final online = DateTime.now().millisecondsSinceEpoch - seen < 15 * 60000;
    final subs = data.subs.keys.where((k) => k.startsWith('$uid/')).length;
    return SoftCard(
      onTap: () => push(context, StudentPage(student: s, data: data)).then((_) => setState(() {})),
      child: Row(children: [
        Stack(children: [
          CircleAvatar(radius: 28, backgroundColor: kBrand.withAlpha(30), child: Text((s['avatar'] as String?) ?? '🙂', style: const TextStyle(fontSize: 28))),
          Positioned(
            bottom: 2,
            right: 2,
            child: Container(width: 13, height: 13, decoration: BoxDecoration(color: online ? kGood : Colors.grey, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text((s['name'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
              const SizedBox(width: 6),
              Pill(Store.levelName((s['level'] as num?)?.toInt() ?? 0), color: kBrand, solid: false),
            ]),
            const SizedBox(height: 4),
            Text('⭐ ${s['xp'] ?? 0} XP   🔥 ${s['streak'] ?? 0}   📚 ${s['learned'] ?? 0}   📝 $subs', style: TextStyle(color: softText(context), fontSize: 12.5)),
            Text('آخرین بازدید: ${ago(seen)}', style: TextStyle(color: softText(context), fontSize: 11.5)),
          ]),
        ),
        const Icon(Icons.chevron_left_rounded),
      ]),
    );
  }

  Widget _assignmentsTab() {
    final list = Store.sent.values.map((e) => Map<String, dynamic>.from(e as Map)).toList()
      ..sort((a, b) => ((b['at'] as num?) ?? 0).compareTo((a['at'] as num?) ?? 0));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
      if (list.isEmpty) const EmptyState(Icons.assignment_add, 'هنوز تکلیفی نفرستاده‌اید.\nدکمه «تکلیف / آزمون جدید» را بزنید.'),
      for (final a in list) _asgTile(a),
    ]);
  }

  Widget _asgTile(Map<String, dynamic> a) {
    final t = asgType(a['type'] as String?);
    final id = a['id'] as String;
    final targets = List<String>.from((a['targets'] as List?) ?? const []);
    final got = data.subs.entries.where((e) => e.key.endsWith('/$id')).length;
    final names = targets.isEmpty ? 'همه دانش‌آموزان' : targets.map((u) => (data.roster[u]?['name'] as String?) ?? '؟').join('، ');
    return SoftCard(
      onTap: () => push(context, AsgStatsPage(asg: a, data: data)).then((_) => setState(() {})),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(gradient: LinearGradient(colors: t.colors), borderRadius: BorderRadius.circular(16)),
          child: Icon(t.icon, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((a['title'] as String?) ?? t.title, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text('برای: $names', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: softText(context), fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: [
              Pill('$got تحویل', color: kGood, solid: false),
              Pill(dueLabel((a['due'] as num?)?.toInt() ?? 0), color: kBrand, solid: false),
            ]),
          ]),
        ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'del') {
              await ClassSync.remove(id);
              if (mounted) setState(() {});
            } else {
              final ok = await ClassSync.send(a, targets);
              if (mounted) toast(context, ok ? 'دوباره ارسال شد' : 'ارسال نشد');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 're', child: Text('ارسال دوباره')),
            PopupMenuItem(value: 'del', child: Text('حذف برای دانش‌آموزان')),
          ],
        ),
      ]),
    );
  }

  Future<void> _startLive(String room, String title) async {
    final m = await pickClassMode(context);
    if (m == null || !mounted) return;
    push(context, ClassRoomPage(room: room, name: 'استاد ${Store.teacherName}', teacher: true, title: title, mode: m));
  }

  Widget _liveTab() => ListView(padding: const EdgeInsets.all(16), children: [
        MenuTile(
          icon: Icons.live_tv_rounded,
          title: 'شروع کلاس اصلی',
          subtitle: 'اول شیوه برگزاری (تصویری / ارائه / صوتی) را انتخاب می‌کنید؛ دانش‌آموزان با دکمه «ورود به کلاس استاد» بدون کد وارد می‌شوند',
          onTap: () => _startLive(Store.teacherMainRoom, 'کلاس اصلی'),
        ),
        MenuTile(
          icon: Icons.tag_rounded,
          color: kTeal,
          title: 'کلاس جدید با کد',
          subtitle: code == null ? 'برای کلاس خصوصی یا گروه جداگانه' : 'کد کلاس: $code (لمس برای شروع)',
          trailing: code == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code!));
                    toast(context, 'کد کپی شد');
                  },
                ),
          onTap: () {
            if (code == null) {
              setState(() => code = (100000 + Random.secure().nextInt(900000)).toString());
            } else {
              _startLive(code!, 'کلاس $code');
            }
          },
        ),
        MenuTile(
          icon: Icons.draw_rounded,
          color: kPink,
          title: 'تخته هوشمند و آماده‌سازی درس',
          subtitle: 'صفحات درس را از قبل بکشید (قالب خط زمان، نمودار ون، جدول صرف فعل، کاغذ ۴ خط انگلیسی و ...) و در کلاس با یک لمس برای همه بارگذاری کنید',
          onTap: () => push(context, const BoardStudioPage(storeKey: 'wb_draft', title: 'آماده‌سازی تخته درس')),
        ),
        const SectionTitle('جعبه ابزار کلاس زنده'),
        Wrap(spacing: 6, runSpacing: 6, children: const [
          Pill('\uD83D\uDD8A تخته هوشمند همگام', color: kBrand, solid: false),
          Pill('\uD83D\uDDF3 نظرسنجی و آزمونک زنده', color: kPink, solid: false),
          Pill('⏱ تایمر مشترک', color: kOrange, solid: false),
          Pill('\uD83C\uDFB2 گردونه انتخاب دانش‌آموز', color: kTeal, solid: false),
          Pill('\uD83D\uDD26 کارت واژه با تلفظ', color: kSky, solid: false),
          Pill('\uD83D\uDDA5 اشتراک صفحه (ویندوز)', color: kBrand, solid: false),
          Pill('✋ صف نوبت', color: kAccent, solid: false),
          Pill('\uD83D\uDCCB حضور و غیاب CSV', color: kGood, solid: false),
          Pill('\uD83D\uDD12 قفل کلاس و گفتگو', color: kBad, solid: false),
        ]),
        const SectionTitle('اطلاعیه عمومی کلاس'),
        TextField(controller: noticeCtrl, maxLines: 3, decoration: const InputDecoration(hintText: 'مثلاً: کلاس بعدی شنبه ساعت ۱۸ است.')),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            final ok = await Notice.post(Store.teacherMainRoom, noticeCtrl.text.trim());
            if (mounted) toast(context, ok ? 'اطلاعیه منتشر شد' : 'ارسال نشد');
          },
          icon: const Icon(Icons.campaign_rounded),
          label: const Text('انتشار اطلاعیه'),
        ),
      ]);

  Widget _settingsTab() => ListView(padding: const EdgeInsets.all(16), children: [
        SoftCard(child: ListTile(leading: const Icon(Icons.person), title: const Text('نام کاربری'), subtitle: const En(Store.teacherUser))),
        SoftCard(child: ListTile(leading: const Icon(Icons.password_rounded), title: const Text('تغییر رمز عبور'), onTap: _changePass)),
        SoftCard(
          child: ListTile(
            leading: const Icon(Icons.cloud_upload_rounded),
            title: const Text('ارسال دوباره همه تکالیف'),
            subtitle: const Text('اگر دانش‌آموزی تکلیفی را نمی‌بیند'),
            onTap: () async {
              final n = await ClassSync.republishAll();
              if (mounted) toast(context, '$n تکلیف دوباره ارسال شد');
            },
          ),
        ),
        SoftCard(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: kBad),
            title: const Text('خروج از حساب استاد'),
            onTap: () {
              Store.teacherLogged = false;
              Navigator.pop(context);
            },
          ),
        ),
        const InfoBox('داده‌ها از طریق سرور عمومی MQTT منتقل می‌شوند. برای حریم خصوصی بیشتر، «classKey» را در فایل class_service.dart به یک کلید اختصاصی تغییر دهید.', icon: Icons.shield_rounded, color: kBrand),
      ]);

  Future<void> _changePass() async {
    final a = TextEditingController(), b = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تغییر رمز عبور'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'رمز جدید')),
          const SizedBox(height: 8),
          TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'تکرار رمز جدید')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('انصراف')),
          FilledButton(
            onPressed: () {
              if (a.text.length >= 6 && a.text == b.text) {
                Store.teacherPass = a.text;
                Navigator.pop(c);
                toast(context, 'رمز تغییر کرد');
              } else {
                toast(context, 'رمز باید حداقل ۶ کاراکتر و یکسان باشد');
              }
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
  }
}

// ============================ Student profile (teacher view) ============================
class StudentPage extends StatelessWidget {
  final Map<String, dynamic> student;
  final TeacherData data;
  const StudentPage({super.key, required this.student, required this.data});

  @override
  Widget build(BuildContext context) {
    final s = student;
    final uid = s['uid'] as String;
    final skills = Map<String, dynamic>.from((s['skills'] as Map?) ?? const {});
    final week = List<num>.from((s['week'] as List?) ?? const []);
    final wmax = week.isEmpty ? 1 : max(1, week.map((e) => e.toInt()).reduce(max));
    final sent = Store.sent.values.map((e) => Map<String, dynamic>.from(e as Map)).where((a) {
      final t = List<String>.from((a['targets'] as List?) ?? const []);
      return t.isEmpty || t.contains(uid);
    }).toList()
      ..sort((a, b) => ((b['at'] as num?) ?? 0).compareTo((a['at'] as num?) ?? 0));
    final maxSk = max(1, skills.values.map((e) => (e as num).toInt()).fold<int>(0, max));
    const skillFa = {'vocab': 'واژگان', 'listening': 'شنیدن', 'speaking': 'گفتن', 'reading': 'خواندن', 'writing': 'نوشتن', 'grammar': 'گرامر', 'tprs': 'داستان', 'games': 'بازی', 'exam': 'آزمون'};
    void compose(String type) => push(context, Composer(roster: data.roster, targets: [uid], type: type));
    return Scaffold(
      appBar: AppBar(title: Text((s['name'] as String?) ?? '')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        GradientBox(
          colors: kAurora,
          child: Column(children: [
            CircleAvatar(radius: 40, backgroundColor: Colors.white, child: Text((s['avatar'] as String?) ?? '🙂', style: const TextStyle(fontSize: 42))),
            const SizedBox(height: 8),
            Text((s['name'] as String?) ?? '', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            Text('سطح ${Store.levelName((s['level'] as num?)?.toInt() ?? 0)} • آخرین بازدید ${ago((s['seen'] as num?)?.toInt() ?? 0)}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            Row(children: [
              for (final e in [
                ['⭐', '${s['xp'] ?? 0}', 'XP'],
                ['🔥', '${s['streak'] ?? 0}', 'زنجیره'],
                ['📚', '${s['learned'] ?? 0}', 'واژه'],
                ['💎', '${s['mastered'] ?? 0}', 'تسلط'],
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
        const SectionTitle('ارسال سریع'),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final t in ['voice', 'exam', 'unit', 'writing', 'speak', 'story', 'grammar', 'sticker'])
              Pressable(
                onTap: () => compose(t),
                child: Container(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: asgType(t).colors), borderRadius: BorderRadius.circular(18)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(asgType(t).icon, color: Colors.white),
                    const SizedBox(height: 4),
                    Text(asgType(t).title, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ],
        ),
        if (week.isNotEmpty) ...[
          const SectionTitle('فعالیت ۷ روز اخیر'),
          SoftCard(
            child: SizedBox(
              height: 100,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var k = 0; k < week.length; k++)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text('${week[k]}', style: const TextStyle(fontSize: 10)),
                      Container(
                        height: 4 + 64 * (week[k] / wmax),
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(gradient: const LinearGradient(colors: kAurora, begin: Alignment.bottomCenter, end: Alignment.topCenter), borderRadius: BorderRadius.circular(6)),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
        ],
        if (skills.isNotEmpty) ...[
          const SectionTitle('مهارت‌ها'),
          SoftCard(
            child: Column(children: [
              for (final e in skills.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    SizedBox(width: 64, child: Text(skillFa[e.key] ?? e.key, style: const TextStyle(fontSize: 12.5))),
                    Expanded(child: LinearProgressIndicator(value: (e.value as num) / maxSk, minHeight: 9, borderRadius: BorderRadius.circular(8))),
                    SizedBox(width: 46, child: Text(' ${e.value}', style: const TextStyle(fontSize: 12))),
                  ]),
                ),
            ]),
          ),
        ],
        const SectionTitle('تکالیف این دانش‌آموز'),
        if (sent.isEmpty) const EmptyState(Icons.assignment_outlined, 'هنوز تکلیفی برای این دانش‌آموز نفرستاده‌اید'),
        for (final a in sent)
          () {
            final sub = data.subs['$uid/${a['id']}'];
            final fb = ClassSync.sentFeedback(uid, a['id'] as String);
            final t = asgType(a['type'] as String?);
            return SoftCard(
              onTap: sub == null ? null : () => push(context, ReviewPage(sub: sub, asg: a)),
              child: Row(children: [
                Icon(t.icon, color: t.colors.first),
                const SizedBox(width: 10),
                Expanded(child: Text((a['title'] as String?) ?? t.title, style: const TextStyle(fontWeight: FontWeight.w700))),
                if (sub == null)
                  const Pill('انجام نشده', color: Colors.grey, solid: false)
                else if (fb == null)
                  Pill((sub['total'] as num? ?? 0) > 0 ? '${sub['score']}/${sub['total']} • بررسی کنید' : 'تحویل شد • بررسی کنید', color: kOrange)
                else
                  Pill('★' * ((fb['stars'] as num?)?.toInt() ?? 0), color: kGood),
              ]),
            );
          }(),
      ]),
    );
  }
}

// ============================ Assignment stats ============================
class AsgStatsPage extends StatelessWidget {
  final Map<String, dynamic> asg;
  final TeacherData data;
  const AsgStatsPage({super.key, required this.asg, required this.data});
  @override
  Widget build(BuildContext context) {
    final id = asg['id'] as String;
    final t = asgType(asg['type'] as String?);
    final subs = data.subs.entries.where((e) => e.key.endsWith('/$id')).map((e) => e.value).toList();
    final scored = subs.where((s) => (s['total'] as num? ?? 0) > 0).toList();
    final avg = scored.isEmpty ? 0 : scored.map((s) => (s['score'] as num) / (s['total'] as num)).reduce((a, b) => a + b) / scored.length;
    return Scaffold(
      appBar: AppBar(title: Text((asg['title'] as String?) ?? t.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        GradientBox(
          colors: t.colors,
          child: Row(children: [
            ProgressRing(
              value: avg.toDouble(),
              size: 84,
              colors: const [Colors.white, Color(0xFFFFF0B3)],
              child: Text('${(avg * 100).round()}٪', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                Text('${subs.length} تحویل • میانگین نمره ${(avg * 100).round()}٪', style: const TextStyle(color: Colors.white70)),
              ]),
            ),
          ]),
        ),
        if (asg['voice'] is String) VoiceBubble(b64: asg['voice'] as String, id: 'tasg_$id', label: 'صدای شما'),
        const SectionTitle('تحویل‌ها'),
        if (subs.isEmpty) const EmptyState(Icons.hourglass_empty_rounded, 'هنوز کسی تحویل نداده.\nبرای به‌روزرسانی، در صفحه اصلی پنل دکمه همگام‌سازی را بزنید.'),
        for (final s in subs)
          SoftCard(
            onTap: () => push(context, ReviewPage(sub: s, asg: asg)),
            child: Row(children: [
              Text((s['avatar'] as String?) ?? '🙂', style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 10),
              Expanded(child: Text((s['name'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w800))),
              if ((s['total'] as num? ?? 0) > 0) Pill('${s['score']}/${s['total']}', color: kGood),
              if (s['voice'] is String) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.mic_rounded, color: kPink)),
              const Icon(Icons.chevron_left_rounded),
            ]),
          ),
      ]),
    );
  }
}

// ============================ Review & feedback ============================
class ReviewPage extends StatefulWidget {
  final Map<String, dynamic> sub;
  final Map<String, dynamic>? asg;
  const ReviewPage({super.key, required this.sub, this.asg});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  int stars = 5;
  final ctrl = TextEditingController();
  String? voice;
  bool sending = false;
  Map<String, dynamic>? existing;

  String get uid => widget.sub['uid'] as String;
  String get aid => widget.sub['aid'] as String;

  @override
  void initState() {
    super.initState();
    existing = ClassSync.sentFeedback(uid, aid);
    if (existing != null) {
      stars = (existing!['stars'] as num?)?.toInt() ?? 5;
      ctrl.text = (existing!['text'] as String?) ?? '';
    } else {
      final total = (widget.sub['total'] as num?)?.toInt() ?? 0;
      if (total > 0) {
        final pct = ((widget.sub['score'] as num?) ?? 0) / total;
        stars = pct >= 0.9 ? 5 : (pct >= 0.75 ? 4 : (pct >= 0.55 ? 3 : (pct >= 0.35 ? 2 : 1)));
      }
    }
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => sending = true);
    final ok = await ClassSync.sendFeedback(uid, aid, {'stars': stars, 'text': ctrl.text.trim(), if (voice != null) 'voice': voice});
    if (!mounted) return;
    setState(() => sending = false);
    toast(context, ok ? 'بازخورد برای ${widget.sub['name']} ارسال شد 💐' : 'ارسال نشد؛ اینترنت را بررسی کنید');
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sub;
    final answers = List<dynamic>.from((s['answers'] as List?) ?? const []);
    final total = (s['total'] as num?)?.toInt() ?? 0;
    const praise = ['عالی بود! 🌟', 'آفرین، پیشرفتت چشمگیره 👏', 'تلفظت خیلی بهتر شده 🎤', 'یه کم بیشتر تمرین کن 💪', 'به جزئیات دقت کن 🎯'];
    return Scaffold(
      appBar: AppBar(title: Text('بررسی: ${s['name'] ?? ''}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SoftCard(
          child: Row(children: [
            Text((s['avatar'] as String?) ?? '🙂', style: const TextStyle(fontSize: 40)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((s['title'] as String?) ?? (widget.asg?['title'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text('${s['name'] ?? ''} • ${ago((s['at'] as num?)?.toInt() ?? 0)}', style: TextStyle(color: softText(context))),
              ]),
            ),
            if (total > 0)
              ProgressRing(
                value: ((s['score'] as num?) ?? 0) / total,
                size: 60,
                track: kBrand.withAlpha(25),
                child: Text('${s['score']}/$total', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
              ),
          ]),
        ),
        if ((s['text'] as String? ?? '').isNotEmpty) ...[
          const SectionTitle('متن دانش‌آموز'),
          SoftCard(child: En(s['text'] as String, style: const TextStyle(fontSize: 16, height: 1.6))),
        ],
        if (s['voice'] is String) ...[
          const SectionTitle('پاسخ صوتی'),
          VoiceBubble(b64: s['voice'] as String, id: 'sub_${uid}_$aid', label: 'صدای ${s['name'] ?? ''}', colors: kOcean),
        ],
        if (answers.isNotEmpty) ...[
          const SectionTitle('پاسخ‌ها'),
          for (var k = 0; k < answers.length; k++)
            () {
              final a = Map<String, dynamic>.from(answers[k] as Map);
              final ok = a['ok'] == true;
              return SoftCard(
                padding: const EdgeInsets.all(12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded, color: ok ? kGood : kBad),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${k + 1}. ${a['q'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('پاسخ: ${a['given'] ?? ''}', style: TextStyle(color: ok ? kGood : kBad)),
                      if (!ok) Text('درست: ${a['correct'] ?? ''}', style: TextStyle(color: softText(context))),
                      if (a['pct'] != null) Text('دقت تلفظ: ${a['pct']}٪', style: TextStyle(color: softText(context), fontSize: 12)),
                    ]),
                  ),
                ]),
              );
            }(),
        ],
        const SectionTitle('بازخورد شما'),
        SoftCard(
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 1; k <= 5; k++)
                IconButton(
                  iconSize: 38,
                  onPressed: () => setState(() => stars = k),
                  icon: Icon(k <= stars ? Icons.star_rounded : Icons.star_border_rounded, color: kAccent),
                ),
            ]),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in praise) ActionChip(label: Text(p), onPressed: () => setState(() => ctrl.text = ctrl.text.isEmpty ? p : '${ctrl.text} $p')),
            ]),
            const SizedBox(height: 10),
            TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(hintText: 'یادداشت برای دانش‌آموز...')),
          ]),
        ),
        VoiceRecorder(onChanged: (v) => voice = v, hint: 'بازخورد صوتی (اختیاری)'),
        if (existing != null) const InfoBox('قبلاً بازخورد فرستاده‌اید؛ ارسال دوباره جایگزین آن می‌شود.', icon: Icons.info_outline_rounded, color: kSky),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: sending ? null : _send,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
          label: const Text('ارسال نمره و بازخورد'),
        ),
      ]),
    );
  }
}

// ============================ Composer ============================
const _qIcons = <String, String>{'mcq': '🔘', 'text': '⌨️', 'listen': '🎧', 'speak': '🎤'};
const _qTitles = <String, String>{'mcq': 'سؤال چندگزینه‌ای', 'text': 'سؤال تایپی', 'listen': 'دیکته (شنیداری)', 'speak': 'سؤال گفتاری'};

class Composer extends StatefulWidget {
  final Map<String, Map<String, dynamic>> roster;
  final List<String> targets;
  final String? type;
  const Composer({super.key, required this.roster, this.targets = const [], this.type});
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late String type = widget.type ?? 'voice';
  late Set<String> targets = widget.targets.toSet();
  final title = TextEditingController();
  final note = TextEditingController();
  final prompt = TextEditingController();
  final lines = TextEditingController();
  String? voice;
  int dueDays = 3;
  int xp = 10;
  int book = Store.level.clamp(0, 5);
  int unit = 0, unitTo = 2, n = 12, time = 0, minWords = 40;
  String story = Content.stories.first.id;
  String lesson = kGrammar.first.id;
  String sticker = stickers.first[0];
  final questions = <Map<String, dynamic>>[];
  bool sending = false;

  @override
  void dispose() {
    for (final c in [title, note, prompt, lines]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _data() {
    switch (type) {
      case 'unit':
        return {'book': book, 'unit': unit, 'n': n};
      case 'auto':
        return {'book': book, 'from': min(unit, unitTo), 'to': max(unit, unitTo), 'n': n, 'time': time};
      case 'exam':
        return {'questions': questions, 'time': time};
      case 'story':
        return {'story': story};
      case 'speak':
        return {'lines': lines.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()};
      case 'writing':
        return {'prompt': prompt.text.trim(), 'minWords': minWords};
      case 'grammar':
        return {'lesson': lesson};
      case 'sticker':
        return {'emoji': sticker};
    }
    return {};
  }

  String _defaultTitle() {
    switch (type) {
      case 'unit':
        return 'درس ${unit + 1} از کتاب ${book + 1}';
      case 'auto':
        return 'آزمون درس‌های ${min(unit, unitTo) + 1} تا ${max(unit, unitTo) + 1} (کتاب ${book + 1})';
      case 'exam':
        return 'آزمون کلاسی';
      case 'story':
        return 'داستان: ${Content.stories.firstWhere((s) => s.id == story).titleFa}';
      case 'speak':
        return 'تمرین تلفظ';
      case 'writing':
        return 'تکلیف نوشتاری';
      case 'grammar':
        return 'گرامر: ${kGrammar.firstWhere((g) => g.id == lesson).title}';
      case 'sticker':
        return stickers.firstWhere((s) => s[0] == sticker)[1];
    }
    return 'پیام صوتی استاد';
  }

  String? _validate() {
    if (type == 'voice' && voice == null) return 'پیام صوتی را ضبط کنید';
    if (type == 'exam' && questions.isEmpty) return 'حداقل یک سؤال اضافه کنید';
    if (type == 'speak' && (_data()['lines'] as List).isEmpty) return 'حداقل یک جمله بنویسید';
    if (type == 'writing' && prompt.text.trim().isEmpty && voice == null) return 'موضوع تکلیف را بنویسید یا ضبط کنید';
    return null;
  }

  Future<void> _send() async {
    final err = _validate();
    if (err != null) {
      toast(context, err);
      return;
    }
    setState(() => sending = true);
    final now = DateTime.now().millisecondsSinceEpoch;
    final asg = <String, dynamic>{
      'id': newId(),
      'type': type,
      'title': title.text.trim().isEmpty ? _defaultTitle() : title.text.trim(),
      'note': note.text.trim(),
      if (voice != null) 'voice': voice,
      'due': dueDays == 0 || type == 'sticker' ? 0 : now + dueDays * 86400000,
      'xp': type == 'sticker' ? 0 : xp,
      'at': now,
      'data': _data(),
    };
    final ok = await ClassSync.send(asg, targets.toList());
    if (!mounted) return;
    setState(() => sending = false);
    toast(context, ok ? 'ارسال شد ✓ دانش‌آموزان در همگام‌سازی بعدی دریافت می‌کنند' : 'ذخیره شد ولی ارسال نشد؛ بعداً از «ارسال دوباره» استفاده کنید');
    Navigator.pop(context);
  }

  Future<void> _addQuestion(String k) async {
    final q = TextEditingController();
    final o = List.generate(4, (_) => TextEditingController());
    final a = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_qTitles[k] ?? ''),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (k == 'mcq' || k == 'text') TextField(controller: q, maxLines: 2, decoration: const InputDecoration(labelText: 'متن سؤال (فارسی یا انگلیسی)')),
            if (k == 'mcq') ...[
              const SizedBox(height: 8),
              TextField(controller: o[0], decoration: const InputDecoration(labelText: '✅ گزینه درست')),
              for (var i = 1; i < 4; i++) ...[const SizedBox(height: 6), TextField(controller: o[i], decoration: InputDecoration(labelText: 'گزینه غلط $i'))],
            ],
            if (k == 'text') ...[
              const SizedBox(height: 8),
              TextField(controller: a, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'پاسخ‌های قابل قبول (با | جدا کنید)')),
            ],
            if (k == 'listen' || k == 'speak')
              TextField(controller: q, maxLines: 2, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'جمله انگلیسی')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('افزودن')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      if (k == 'mcq' && q.text.trim().isNotEmpty && o[0].text.trim().isNotEmpty) {
        questions.add({'k': 'mcq', 'q': q.text.trim(), 'o': o.map((e) => e.text.trim()).where((e) => e.isNotEmpty).toList()});
      } else if (k == 'text' && q.text.trim().isNotEmpty && a.text.trim().isNotEmpty) {
        questions.add({'k': 'text', 'q': q.text.trim(), 'a': a.text.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()});
      } else if ((k == 'listen' || k == 'speak') && q.text.trim().isNotEmpty) {
        questions.add({'k': k, 's': q.text.trim()});
      }
    });
  }

  Widget _chips<T>(List<T> values, T current, String Function(T) label, void Function(T) onPick) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final v in values) ChoiceChip(label: Text(label(v)), selected: v == current, onSelected: (_) => setState(() => onPick(v))),
      ]);

  Widget _dropdown<T>(String label, T value, List<T> values, String Function(T) text, void Function(T) onPick) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: values.contains(value) ? value : values.first,
              isExpanded: true,
              items: [for (final v in values) DropdownMenuItem<T>(value: v, child: Text(text(v), overflow: TextOverflow.ellipsis))],
              onChanged: (v) {
                if (v != null) setState(() => onPick(v));
              },
            ),
          ),
        ),
      );

  List<Widget> _typeForm() {
    final units = List<int>.generate(Vocab.unitCount(book), (i) => i);
    switch (type) {
      case 'unit':
      case 'auto':
        return [
          _dropdown<int>('کتاب', book, [0, 1, 2, 3, 4, 5], (b) => Vocab.bookTitles[b], (b) {
            book = b;
            unit = 0;
            unitTo = min(2, Vocab.unitCount(b) - 1);
          }),
          _dropdown<int>(type == 'unit' ? 'درس' : 'از درس', min(unit, units.length - 1), units, (u) => 'درس ${u + 1}', (u) => unit = u),
          if (type == 'auto') _dropdown<int>('تا درس', min(unitTo, units.length - 1), units, (u) => 'درس ${u + 1}', (u) => unitTo = u),
          const SizedBox(height: 8),
          const Text('تعداد سؤال:'),
          _chips<int>([8, 12, 20, 30], n, (v) => '$v', (v) => n = v),
          if (type == 'auto') ...[
            const SizedBox(height: 8),
            const Text('زمان آزمون:'),
            _chips<int>([0, 5, 10, 20], time, (v) => v == 0 ? 'بدون محدودیت' : '$v دقیقه', (v) => time = v),
          ],
        ];
      case 'exam':
        return [
          for (var i = 0; i < questions.length; i++)
            SoftCard(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_qIcons[questions[i]['k']] ?? ''} ${questions[i]['q'] ?? questions[i]['s']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(icon: const Icon(Icons.delete_outline, color: kBad), onPressed: () => setState(() => questions.removeAt(i))),
              ]),
            ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ActionChip(avatar: const Text('🔘'), label: const Text('چندگزینه‌ای'), onPressed: () => _addQuestion('mcq')),
            ActionChip(avatar: const Text('⌨️'), label: const Text('تایپی'), onPressed: () => _addQuestion('text')),
            ActionChip(avatar: const Text('🎧'), label: const Text('دیکته'), onPressed: () => _addQuestion('listen')),
            ActionChip(avatar: const Text('🎤'), label: const Text('گفتاری'), onPressed: () => _addQuestion('speak')),
            if (questions.isNotEmpty)
              ActionChip(
                avatar: const Icon(Icons.visibility_rounded, size: 18),
                label: const Text('پیش‌نمایش'),
                onPressed: () => push(context, QuizRunner(title: 'پیش‌نمایش آزمون', items: examItems(questions, Random()), skill: 'exam')),
              ),
          ]),
          const SizedBox(height: 8),
          const Text('زمان آزمون:'),
          _chips<int>([0, 5, 10, 15, 30], time, (v) => v == 0 ? 'بدون محدودیت' : '$v دقیقه', (v) => time = v),
        ];
      case 'story':
        return [_dropdown<String>('داستان', story, [for (final s in Content.stories) s.id], (id) {
          final s = Content.stories.firstWhere((x) => x.id == id);
          return '${s.titleFa} (${Store.levelName(s.level)})';
        }, (v) => story = v)];
      case 'grammar':
        return [_dropdown<String>('درس گرامر', lesson, [for (final g in kGrammar) g.id], (id) => kGrammar.firstWhere((g) => g.id == id).title, (v) => lesson = v)];
      case 'speak':
        return [
          TextField(controller: lines, maxLines: 6, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'هر جمله در یک خط', hintText: 'I would like a cup of tea.\nThe weather is lovely today.')),
          TextButton.icon(
            onPressed: () => setState(() => lines.text = (List.of(Content.shadow)..shuffle()).take(5).map((e) => e.en).join('\n')),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('پیشنهاد خودکار جمله'),
          ),
        ];
      case 'writing':
        return [
          TextField(controller: prompt, maxLines: 3, decoration: const InputDecoration(labelText: 'موضوع / دستور تکلیف', hintText: 'Write about your last holiday. Use the past simple.')),
          const SizedBox(height: 8),
          const Text('حداقل تعداد کلمات:'),
          _chips<int>([0, 20, 40, 80, 150], minWords, (v) => v == 0 ? 'آزاد' : '$v', (v) => minWords = v),
        ];
      case 'sticker':
        return [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in stickers)
              Pressable(
                onTap: () => setState(() => sticker = s[0]),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 74,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sticker == s[0] ? kAccent.withAlpha(60) : cardColor(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: sticker == s[0] ? kAccent : Colors.transparent, width: 2),
                  ),
                  child: Column(children: [
                    Text(s[0], style: const TextStyle(fontSize: 30)),
                    Text(s[1], textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
                  ]),
                ),
              ),
          ]),
        ];
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final roster = widget.roster.values.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('تکلیف / آزمون جدید')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const SectionTitle('۱. برای چه کسی؟'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChip(label: const Text('👥 همه دانش‌آموزان'), selected: targets.isEmpty, onSelected: (_) => setState(() => targets.clear())),
          for (final s in roster)
            FilterChip(
              label: Text('${s['avatar'] ?? ''} ${s['name'] ?? ''}'),
              selected: targets.contains(s['uid']),
              onSelected: (v) => setState(() => v ? targets.add(s['uid'] as String) : targets.remove(s['uid'])),
            ),
        ]),
        if (roster.isEmpty) const InfoBox('هنوز دانش‌آموزی ثبت نشده؛ تکلیف برای همه ارسال می‌شود و هر دانش‌آموز جدید هم آن را می‌بیند.', icon: Icons.info_outline_rounded, color: kSky),
        const SectionTitle('۲. نوع تکلیف'),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.05,
          children: [
            for (final t in asgTypes)
              Pressable(
                onTap: () => setState(() => type = t.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: type == t.id ? LinearGradient(colors: t.colors) : null,
                    color: type == t.id ? null : cardColor(context),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: softShadow(context, t.colors.first),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(t.icon, color: type == t.id ? Colors.white : t.colors.first, size: 28),
                    const SizedBox(height: 6),
                    Text(t.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: type == t.id ? Colors.white : null)),
                  ]),
                ),
              ),
          ],
        ),
        InfoBox(asgType(type).desc, icon: asgType(type).icon, color: asgType(type).colors.first),
        const SectionTitle('۳. محتوا'),
        ..._typeForm(),
        const SectionTitle('۴. پیام استاد'),
        TextField(controller: title, decoration: InputDecoration(labelText: 'عنوان (اختیاری)', hintText: _defaultTitle())),
        const SizedBox(height: 8),
        TextField(controller: note, maxLines: 3, decoration: const InputDecoration(labelText: 'یادداشت برای دانش‌آموز (اختیاری)')),
        const SizedBox(height: 8),
        VoiceRecorder(onChanged: (v) => setState(() => voice = v), hint: type == 'voice' ? 'پیام صوتی را ضبط کنید (الزامی)' : 'توضیح صوتی (اختیاری)'),
        if (type != 'sticker') ...[
          const SectionTitle('۵. مهلت و جایزه'),
          _chips<int>([0, 1, 3, 7, 14], dueDays, (v) => v == 0 ? 'بدون مهلت' : '$v روز', (v) => dueDays = v),
          const SizedBox(height: 8),
          _chips<int>([0, 10, 20, 50], xp, (v) => v == 0 ? 'بدون جایزه' : '+$v XP', (v) => xp = v),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: sending ? null : _send,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
          label: Text(targets.isEmpty ? 'ارسال برای همه' : 'ارسال برای ${targets.length} نفر'),
        ),
        const SizedBox(height: 30),
      ]),
    );
  }
}
