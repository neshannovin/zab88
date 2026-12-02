import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/applog.dart';
import '../core/platform.dart';
import '../core/store.dart';
import '../core/win_native.dart';
import '../ui/audio_doctor.dart';
import '../ui/common.dart';
import '../ui/mailbox.dart';
import 'board.dart';
import 'class_files.dart';
import 'class_service.dart';
import 'live_tools.dart';
import 'teacher_ui.dart';

class ClassLobby extends StatefulWidget {
  const ClassLobby({super.key});
  @override
  State<ClassLobby> createState() => _ClassLobbyState();
}

class _ClassLobbyState extends State<ClassLobby> {
  final nameCtrl = TextEditingController(text: Store.name);
  final codeCtrl = TextEditingController();
  String? notice;
  bool loadingNotice = true;

  @override
  void initState() {
    super.initState();
    _loadNotice();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadNotice() async {
    final n = await Notice.fetch(Store.teacherMainRoom);
    if (!mounted) return;
    setState(() {
      loadingNotice = false;
      notice = n?['text'] as String?;
    });
  }

  void _join(String room) {
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, 'لطفاً نامت را وارد کن تا استاد بشناسدت');
      return;
    }
    Store.name = name;
    push(context, ClassRoomPage(room: room, name: name, teacher: false, title: room == Store.teacherMainRoom ? 'کلاس استاد ${Store.teacherName}' : 'کلاس $room'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('کلاس آنلاین')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [kBrand, kBrand2]), borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              CircleAvatar(radius: 26, backgroundColor: Colors.white, child: Icon(Icons.school_rounded, color: kBrand, size: 30)),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('کلاس استاد ${Store.teacherName}', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('ویدیو، صدا، تخته هوشمند، نظرسنجی زنده و چت — بدون نیاز به ثبت‌نام', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(14)),
              child: Text(
                loadingNotice ? 'در حال دریافت اطلاعیه کلاس...' : (notice == null || notice!.isEmpty ? 'اطلاعیه‌ای ثبت نشده است.' : '\uD83D\uDCE2 $notice'),
                style: const TextStyle(color: Colors.white, height: 1.6),
              ),
            ),
          ]),
        ),
        if (Plat.isWindows && AppLog.failedPlugins.isNotEmpty)
          InfoBox(
              'برخی اجزای ویندوز روی این سیستم بارگذاری نشدند (احتمالاً به‌خاطر آنتی‌ویروس یا Smart App Control): ${AppLog.failedPlugins.map((e) => e.split(' ').first).join('، ')}. برنامه بدون آن‌ها کار می‌کند.',
              icon: Icons.warning_amber_rounded,
              color: kOrange),
        const SizedBox(height: 6),
        ValueListenableBuilder<int>(
          valueListenable: Store.tick,
          builder: (context, _, __) => MenuTile(
            icon: Icons.mark_email_unread_rounded,
            color: kPink,
            title: 'تکالیف و پیام‌های استاد',
            subtitle: Store.pendingCount > 0 ? '${Store.pendingCount} تکلیف منتظر توست' : 'تکالیف، آزمون‌ها، پیام صوتی و بازخوردها',
            badge: Store.pendingCount > 0 ? '${Store.pendingCount}' : null,
            onTap: () => push(context, const MailboxPage()),
          ),
        ),
        MenuTile(
          icon: Icons.draw_rounded,
          color: kTeal,
          title: 'تخته تمرین شخصی',
          subtitle: 'روی کاغذ خط‌دار انگلیسی خوش‌خطی تمرین کن یا یادداشت بکش',
          onTap: () => push(context, const BoardStudioPage(storeKey: 'wb_student', title: 'تخته تمرین من')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'نام نمایشی تو در کلاس', border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_rounded)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => _join(Store.teacherMainRoom),
          icon: const Icon(Icons.video_call_rounded),
          label: const Text('ورود به کلاس استاد', style: TextStyle(fontSize: 16)),
        ),
        const SectionTitle('ورود با کد کلاس'),
        Row(children: [
          Expanded(
            child: TextField(
              controller: codeCtrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(hintText: 'مثلاً 482913', border: OutlineInputBorder()),
              onSubmitted: (_) {
                final c = sanitizeRoom(codeCtrl.text);
                if (c.isNotEmpty) _join(c);
              },
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            onPressed: () {
              final c = sanitizeRoom(codeCtrl.text);
              if (c.isEmpty) {
                toast(context, 'کد کلاس را وارد کن');
                return;
              }
              _join(c);
            },
            child: const Text('ورود'),
          ),
        ]),
        const SizedBox(height: 12),
        InfoBox(
            Plat.isDesktop
                ? 'برای بهترین کیفیت: از هدست استفاده کن و با کابل یا Wi-Fi پایدار وصل شو. اگر صدا یا تصویر کار نکرد، در ویندوز به Settings › Privacy & security › Camera / Microphone برو و دسترسی «Desktop apps» را روشن کن.'
                : 'برای بهترین کیفیت: از هدفون استفاده کن، به Wi-Fi وصل شو و هنگام ورود اجازه دسترسی به دوربین و میکروفون را بده. تصویر و صدا مستقیم بین دستگاه‌ها رد و بدل می‌شود (P2P).',
            icon: Icons.headset_mic_rounded),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => push(context, Store.teacherLogged ? const TeacherHome() : const TeacherLogin()),
          icon: const Icon(Icons.admin_panel_settings_rounded),
          label: const Text('ورود استاد'),
        ),
      ]),
    );
  }
}

class TeacherLogin extends StatefulWidget {
  const TeacherLogin({super.key});
  @override
  State<TeacherLogin> createState() => _TeacherLoginState();
}

class _TeacherLoginState extends State<TeacherLogin> {
  final u = TextEditingController();
  final p = TextEditingController();
  bool hide = true;

  @override
  void dispose() {
    u.dispose();
    p.dispose();
    super.dispose();
  }

  void _login() {
    if (u.text.trim().toLowerCase() == Store.teacherUser && p.text == Store.teacherPass) {
      Store.teacherLogged = true;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TeacherHome()));
    } else {
      toast(context, 'نام کاربری یا رمز عبور اشتباه است');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ورود استاد')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(20), children: [
              const Icon(Icons.lock_person_rounded, size: 80, color: kBrand),
              const SizedBox(height: 16),
              TextField(
                controller: u,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'نام کاربری', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: p,
                obscureText: hide,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'رمز عبور',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
                ),
                onSubmitted: (_) => _login(),
              ),
              const SizedBox(height: 18),
              FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: _login, child: const Text('ورود')),
            ]),
          ),
        ),
      );
}

/// Teacher: choose how the live class is held.
Future<ClassMode?> pickClassMode(BuildContext context, {ClassMode? current}) {
  final icons = {'video': Icons.videocam_rounded, 'lecture': Icons.co_present_rounded, 'audio': Icons.headset_mic_rounded};
  final colors = {'video': kAurora, 'lecture': kOcean, 'audio': kSunset};
  return showDialog<ClassMode>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(current == null ? 'شیوه برگزاری کلاس' : 'تغییر شیوه کلاس'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final m in ClassMode.all)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.pop(c, m),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: current?.id == m.id ? kBrand : Colors.grey.withAlpha(70), width: current?.id == m.id ? 2.5 : 1),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(gradient: LinearGradient(colors: colors[m.id]!), borderRadius: BorderRadius.circular(14)),
                        child: Icon(icons[m.id], color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(m.desc, style: TextStyle(fontSize: 12.5, height: 1.6, color: softText(c))),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 4, children: [
                            Pill('حداکثر ${m.maxPeople} نفر', color: kBrand, solid: false),
                            Pill(m.studentVideo ? 'دوربین دانش‌آموزان ✓' : 'بدون دوربین دانش‌آموز', color: kTeal, solid: false),
                            Pill(m.studentMicFree ? 'میکروفون آزاد' : 'صحبت با اجازه استاد', color: kOrange, solid: false),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text('تخته هوشمند، گفتگو، فایل‌ها، نظرسنجی و اشتراک صفحه در هر سه شیوه فعال‌اند. شیوه را وسط کلاس هم می‌توانید از «ابزارها» عوض کنید.',
                style: TextStyle(fontSize: 11.5, color: softText(c), height: 1.6)),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('انصراف'))],
    ),
  );
}

// =====================================================================
//  Live class room
// =====================================================================
const _bgDark = Color(0xFF140F18);
const _panel = Color(0xFF1E1726);

class ClassRoomPage extends StatefulWidget with FullWidthPage {
  final String room, name, title;
  final bool teacher;
  /// Teacher: how the class is held (students learn it from the teacher).
  final ClassMode? mode;
  const ClassRoomPage({super.key, required this.room, required this.name, required this.teacher, required this.title, this.mode});
  @override
  State<ClassRoomPage> createState() => _ClassRoomPageState();
}

class _ClassRoomPageState extends State<ClassRoomPage> {
  late final ClassSession s;
  bool _endShown = false;
  String? pinned; // peer id, or 'me'
  String? myStage; // local override (students)
  String _lastStage = 'video';
  int sideTab = 0; // 0 chat, 1 people, 2 files, 3 tools
  bool sideOpen = true;
  final chatCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    s = ClassSession(room: widget.room, name: widget.name, teacher: widget.teacher, mode: widget.mode);
    s.addListener(_changed);
    s.start();
  }

  void _changed() {
    final n = s.notice;
    if (n != null && mounted) {
      s.notice = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toast(context, n);
      });
    }
    if (s.ended && !_endShown && mounted) {
      _endShown = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('پایان کلاس'),
          content: Text(s.endedReason ?? ''),
          actions: [
            FilledButton(
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.pop(context);
                },
                child: const Text('باشه')),
          ],
        ),
      );
    }
  }

  @override
  void dispose() {
    chatCtrl.dispose();
    s.removeListener(_changed);
    s.leave().whenComplete(() => s.dispose());
    super.dispose();
  }

  String get stageMode => myStage ?? s.stage;

  void _toggleBoard() {
    final next = stageMode == 'board' ? 'video' : 'board';
    if (s.teacher) {
      s.setStage(next);
    } else {
      setState(() => myStage = next == s.stage ? null : next);
    }
  }

  // ------------------------------------------------------------ tiles
  Widget _tile({
    required String name,
    RTCVideoRenderer? r,
    required bool video,
    required bool mic,
    bool hand = false,
    bool isTeacher = false,
    bool mirror = false,
    bool contain = false,
    bool screen = false,
    String? state,
    VoidCallback? onTap,
    bool isPinned = false,
  }) {
    final t = Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF211A29),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hand ? kAccent : (isPinned ? kPink : (isTeacher ? kBrand2 : Colors.transparent)), width: 2.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(fit: StackFit.expand, children: [
        if (video && r != null)
          RTCVideoView(r, mirror: mirror, objectFit: contain ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
        else
          Center(
            child: CircleAvatar(
              radius: 30,
              backgroundColor: isTeacher ? kBrand : Colors.blueGrey,
              child: Text(name.isEmpty ? '?' : name.characters.first, style: const TextStyle(color: Colors.white, fontSize: 24)),
            ),
          ),
        Positioned(
          left: 6,
          right: 6,
          bottom: 6,
          child: Row(children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                child: Text('${isTeacher ? "\uD83D\uDC69\u200D\uD83C\uDFEB " : ""}${screen ? "\uD83D\uDDA5 " : ""}$name',
                    overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            ),
            const SizedBox(width: 4),
            if (!mic) const CircleAvatar(radius: 11, backgroundColor: kBad, child: Icon(Icons.mic_off, size: 13, color: Colors.white)),
            if (hand) const Padding(padding: EdgeInsets.only(left: 4), child: Text('✋', style: TextStyle(fontSize: 18))),
          ]),
        ),
        if (state != null && state != 'connected')
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
              child: Text(state, style: const TextStyle(color: Colors.white70, fontSize: 10)),
            ),
          ),
        if (isPinned)
          const Positioned(top: 6, left: 6, child: Icon(Icons.push_pin_rounded, color: kPink, size: 18)),
      ]),
    );
    if (onTap == null) return t;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: onTap, child: t));
  }

  Widget _meTile({bool big = false}) {
    if (s.sharing && big) {
      return _tile(name: '${s.name} (صفحه من)', r: s.screenRenderer, video: true, mic: s.mic, isTeacher: s.teacher, contain: true, screen: true);
    }
    return _tile(
      name: '${s.name} (من)',
      r: s.localRenderer,
      video: s.cam && s.local != null,
      mic: s.mic,
      hand: s.hand,
      isTeacher: s.teacher,
      mirror: true,
      screen: s.sharing,
      isPinned: pinned == 'me',
      onTap: () => setState(() => pinned = pinned == 'me' ? null : 'me'),
    );
  }

  Widget _peerTile(Peer p, {bool big = false}) => _tile(
        name: p.name,
        r: p.renderer,
        video: (p.cam || p.screen) && p.stream != null,
        mic: p.mic,
        hand: p.hand,
        isTeacher: p.isTeacher,
        state: p.state,
        contain: big && p.screen,
        screen: p.screen,
        isPinned: pinned == p.id,
        onTap: () => setState(() => pinned = pinned == p.id ? null : p.id),
      );

  /// Who should be large on the stage (null => gallery).
  String? _featuredId() {
    if (s.sharing) return 'me';
    final pres = s.presenter;
    if (pres != null) return pres.id;
    if (pinned != null && (pinned == 'me' || s.peers.containsKey(pinned))) return pinned;
    if (!s.teacher) {
      for (final p in s.peers.values) {
        if (p.isTeacher) return p.id;
      }
    }
    return null;
  }

  Widget _featured(String id) => id == 'me' ? _meTile(big: true) : _peerTile(s.peers[id]!, big: true);

  List<Widget> _stripTiles(String? exclude) => [
        if (exclude != 'me' || (s.sharing && exclude == 'me')) _meTile(),
        for (final p in s.peers.values)
          if (p.id != exclude) _peerTile(p),
      ];

  Widget _gallery(double width) {
    final tiles = <Widget>[_meTile(), for (final p in s.peers.values) _peerTile(p)];
    final n = tiles.length;
    var cols = width > 1100 ? (n <= 1 ? 1 : (n <= 4 ? 2 : (n <= 9 ? 3 : 4))) : (n <= 1 ? 1 : 2);
    cols = max(1, cols);
    final ratio = width > 700 ? 16 / 10 : (n <= 2 ? 1.3 : 0.9);
    return GridView.count(crossAxisCount: cols, childAspectRatio: ratio, padding: const EdgeInsets.all(4), children: tiles);
  }

  Widget _strip(String? exclude, double h) {
    final tiles = _stripTiles(exclude);
    if (tiles.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: h,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [for (final t in tiles) SizedBox(width: h * 1.45, child: t)],
      ),
    );
  }

  Widget _boardStage() => BoardView(
        board: s.board,
        dark: true,
        extra: [
          if (s.teacher || s.board.canDraw)
            Tooltip(
              message: 'درج تصویر روی تخته (برای همه)',
              child: IconButton(onPressed: () => _pickAndShare(toBoard: true), icon: const Icon(Icons.add_photo_alternate_rounded, color: Colors.white70)),
            ),
          ...(s.teacher
            ? [
                Tooltip(
                  message: s.board.allowAll ? 'همه می‌توانند بنویسند (لمس برای قفل)' : 'فقط استاد می‌نویسد (لمس برای آزاد کردن)',
                  child: IconButton(
                    onPressed: () => setState(() => s.board.setPermission(all: !s.board.allowAll)),
                    icon: Icon(s.board.allowAll ? Icons.lock_open_rounded : Icons.lock_rounded, color: s.board.allowAll ? kGood : Colors.white70),
                  ),
                ),
              ]
            : const <Widget>[]),
        ],
      );

  Widget _stage(double width, {required bool wide}) {
    final mode = stageMode;
    Widget main;
    Widget? strip;
    final f = _featuredId();
    if (mode == 'board') {
      main = _boardStage();
      strip = _strip(null, wide ? 112 : 92);
    } else if (f != null) {
      main = _featured(f);
      strip = _strip(f, wide ? 132 : 110);
    } else {
      main = _gallery(width);
    }
    return Column(children: [
      if (s.micWarning != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: kBad.withAlpha(60), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.mic_off_rounded, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(s.micWarning!, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.5))),
            TextButton(onPressed: WinNative.openMicSettings, child: const Text('باز کردن تنظیمات')),
            TextButton(onPressed: () => push(context, const AudioDoctorPage()), child: const Text('عیب‌یابی')),
          ]),
        ),
      if (!s.teacherPresent && s.connected)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: kAccent.withAlpha(50), borderRadius: BorderRadius.circular(12)),
          child: const Text('⏳ استاد هنوز وارد کلاس نشده‌اند. به محض ورود، تصویر ایشان اینجا نمایش داده می‌شود.', style: TextStyle(color: Colors.white)),
        ),
      Expanded(
        child: Stack(children: [
          Positioned.fill(child: main),
          Positioned.fill(child: LiveOverlay(tools: s.tools)),
        ]),
      ),
      if (strip != null) strip,
    ]);
  }

  // ------------------------------------------------------------ panels
  Widget _chatPanel({bool sheet = false}) {
    final locked = s.chatLocked && !s.teacher;
    return Column(children: [
      Expanded(
        child: s.chat.isEmpty
            ? const Center(child: Text('هنوز پیامی نیست', style: TextStyle(color: Colors.white38)))
            : ListView(reverse: true, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
                for (final m in s.chat.reversed)
                  Align(
                    alignment: m.mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.all(10),
                      constraints: const BoxConstraints(maxWidth: 280),
                      decoration: BoxDecoration(
                        color: m.mine ? kBrand.withAlpha(90) : (m.role == 'teacher' ? kAccent.withAlpha(70) : Colors.white.withAlpha(22)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${m.role == 'teacher' ? '\uD83D\uDC69\u200D\uD83C\uDFEB ' : ''}${m.name}  •  ${m.at.hour}:${m.at.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white70)),
                        SelectableText(m.text, style: const TextStyle(color: Colors.white)),
                      ]),
                    ),
                  ),
              ]),
      ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: chatCtrl,
              enabled: !locked,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: locked ? 'گفتگو توسط استاد بسته شده' : 'پیام...',
                hintStyle: const TextStyle(color: Colors.white38),
                fillColor: Colors.white.withAlpha(18),
                isDense: true,
              ),
              onSubmitted: (v) {
                s.sendChat(v);
                chatCtrl.clear();
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.send_rounded, color: kBrand2),
            onPressed: locked
                ? null
                : () {
                    s.sendChat(chatCtrl.text);
                    chatCtrl.clear();
                  },
          ),
        ]),
      ),
    ]);
  }

  Widget _peoplePanel() {
    final queue = s.handQueue;
    return ListView(padding: const EdgeInsets.all(10), children: [
      Text('شرکت‌کنندگان (${s.peers.length + 1})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
      const SizedBox(height: 8),
      if (s.teacher)
        Wrap(spacing: 6, runSpacing: 6, children: [
          ActionChip(avatar: const Icon(Icons.mic_off, size: 18), label: const Text('بی‌صدا کردن همه'), onPressed: s.muteAll),
          ActionChip(avatar: const Icon(Icons.videocam_off_rounded, size: 18), label: const Text('خاموشی دوربین‌ها'), onPressed: s.camsOffAll),
          ActionChip(avatar: const Text('✋'), label: const Text('پایین آوردن دست‌ها'), onPressed: s.lowerAll),
          ActionChip(
            avatar: Icon(s.locked ? Icons.lock : Icons.lock_open, size: 18),
            label: Text(s.locked ? 'کلاس قفل است' : 'قفل کردن کلاس'),
            onPressed: s.toggleLock,
          ),
          ActionChip(
            avatar: Icon(s.chatLocked ? Icons.speaker_notes_off_rounded : Icons.chat_rounded, size: 18),
            label: Text(s.chatLocked ? 'گفتگو بسته است' : 'بستن گفتگو'),
            onPressed: s.toggleChatLock,
          ),
        ]),
      if (queue.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('✋ صف نوبت', style: TextStyle(color: kAccent, fontWeight: FontWeight.w900)),
        for (var i = 0; i < queue.length; i++)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(color: kAccent.withAlpha(35), borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              dense: true,
              leading: CircleAvatar(radius: 13, backgroundColor: kAccent, child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: Colors.white))),
              title: Text(queue[i].name, style: const TextStyle(color: Colors.white)),
              subtitle: Text(ago(queue[i].handAt), style: const TextStyle(color: Colors.white54, fontSize: 11)),
              trailing: s.teacher
                  ? (s.mode.studentMicFree
                      ? TextButton(onPressed: () => s.lowerHand(queue[i].id), child: const Text('پاسخ داده شد'))
                      : FilledButton.tonal(onPressed: () => s.giveFloor(queue[i].id, true), child: const Text('اجازه صحبت')))
                  : null,
            ),
          ),
      ],
      const SizedBox(height: 8),
      ListTile(
        leading: const Icon(Icons.person, color: Colors.white70),
        title: Text('${s.name} (من)', style: const TextStyle(color: Colors.white)),
        trailing: Icon(s.mic ? Icons.mic : Icons.mic_off, color: Colors.white54),
      ),
      for (final p in s.peers.values)
        ListTile(
          leading: Icon(p.isTeacher ? Icons.school : Icons.person_outline, color: p.isTeacher ? kBrand2 : Colors.white70),
          title: Text('${p.name}${p.hand ? '  ✋' : ''}${p.screen ? '  \uD83D\uDDA5' : ''}', style: const TextStyle(color: Colors.white)),
          subtitle: Text(p.state, style: const TextStyle(color: Colors.white38, fontSize: 11)),
          trailing: s.teacher && !p.isTeacher
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: s.board.allowed.contains(p.id) ? 'گرفتن قلم تخته' : 'دادن قلم تخته',
                    icon: Icon(Icons.draw_rounded, color: s.board.allowAll || s.board.allowed.contains(p.id) ? kGood : Colors.white38),
                    onPressed: () => setState(() => s.board.togglePersonAllowed(p.id)),
                  ),
                  if (!s.mode.studentMicFree)
                    IconButton(
                      tooltip: p.floor ? 'پایان نوبت صحبت' : 'اجازه صحبت',
                      icon: Icon(Icons.record_voice_over_rounded, color: p.floor ? kGood : Colors.white38),
                      onPressed: () => s.giveFloor(p.id, !p.floor),
                    ),
                  IconButton(tooltip: 'بی‌صدا', icon: Icon(p.mic ? Icons.mic : Icons.mic_off, color: Colors.white70), onPressed: () => s.mutePeer(p.id)),
                  IconButton(tooltip: 'خارج کردن', icon: const Icon(Icons.person_remove, color: kBad), onPressed: () => s.kick(p.id)),
                ])
              : Icon(p.mic ? Icons.mic : Icons.mic_off, color: Colors.white54),
        ),
    ]);
  }

  // ------------------------------------------------------------ files
  Future<void> _pickAndShare({bool toBoard = false}) async {
    try {
      final picked = await FilePicker.pickFiles(type: toBoard ? FileType.image : FileType.any);
      if (picked.isEmpty) return;
      for (final pf in picked) {
        final bytes = await pf.readAsBytes();
        final (f, err) = await s.files.share(pf.name, bytes);
        if (!mounted) return;
        if (err != null || f == null) {
          toast(context, '${pf.name}: ${err ?? 'ارسال نشد'}');
          continue;
        }
        s.chat.add(ChatMsg(s.name, '\uD83D\uDCCE فایل فرستادی: ${f.name}', s.role, true));
        if (toBoard || (f.isImage && stageMode == 'board')) await _putOnBoard(f);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) toast(context, 'انتخاب فایل ممکن نشد: $e');
    }
  }

  Future<void> _putOnBoard(ClassFile f) async {
    final b = f.bytes;
    if (b == null) return;
    final img = BoardImages.get(f.id) ?? await BoardImages.register(f.id, b);
    if (img == null) {
      if (mounted) toast(context, 'این تصویر قابل نمایش نیست');
      return;
    }
    if (!s.board.canDraw) {
      if (mounted) toast(context, 'برای نوشتن روی تخته باید استاد اجازه بدهد');
      return;
    }
    s.board.addImage(f.id, img.width / img.height);
    if (s.teacher) {
      s.setStage('board');
    } else {
      setState(() => myStage = 'board');
    }
  }

  Future<void> _openFile(ClassFile f) async {
    try {
      final path = await s.files.save(f);
      if (path == null || !mounted) return;
      final opened = await Plat.openFile(path);
      if (mounted) toast(context, opened ? 'باز شد: ${f.name}' : 'ذخیره شد: $path');
    } catch (e) {
      if (mounted) toast(context, 'ذخیره نشد: $e');
    }
  }

  void _preview(ClassFile f) {
    final b = f.bytes;
    if (b == null) return;
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(24),
        child: Stack(children: [
          InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(b, fit: BoxFit.contain))),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton.filledTonal(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded)),
          ),
        ]),
      ),
    );
  }

  IconData _fileIcon(ClassFile f) {
    if (f.isImage) return Icons.image_rounded;
    if (f.isPdf) return Icons.picture_as_pdf_rounded;
    if (f.isAudio) return Icons.audiotrack_rounded;
    if (f.isDoc) return Icons.description_rounded;
    if (f.ext == 'zip' || f.ext == 'rar') return Icons.folder_zip_rounded;
    if (f.ext == 'mp4' || f.ext == 'mkv') return Icons.movie_rounded;
    return Icons.insert_drive_file_rounded;
  }

  Color _fileColor(ClassFile f) {
    if (f.isImage) return kTeal;
    if (f.isPdf) return kBad;
    if (f.isAudio) return kPink;
    if (f.isDoc) return kSky;
    return kBrand2;
  }

  Widget _fileTile(ClassFile f) {
    final mine = f.byId == s.myId;
    final receiving = !f.complete;
    final uploading = mine && f.upload < 1;
    final status = receiving
        ? (f.parts.isEmpty ? (f.requested ? 'در انتظار ارسال...' : 'دریافت نشده') : 'در حال دریافت ${(f.progress * 100).round()}٪')
        : (uploading ? 'در حال ارسال ${(f.upload * 100).round()}٪' : (f.savedPath != null ? 'ذخیره شده' : 'آماده'));
    final c = _fileColor(f);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white.withAlpha(14), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withAlpha(60))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: c.withAlpha(50), borderRadius: BorderRadius.circular(12)),
            child: f.isImage && f.complete
                ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(f.bytes!, fit: BoxFit.cover, cacheWidth: 120))
                : Icon(_fileIcon(f), color: c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              Text('${fileSizeLabel(f.size)} • ${mine ? 'من' : f.by} • $status', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ]),
          ),
        ]),
        if (receiving || uploading) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(value: receiving ? f.progress : f.upload, minHeight: 4, borderRadius: BorderRadius.circular(4), color: c, backgroundColor: Colors.white10),
        ],
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 2, alignment: WrapAlignment.end, children: [
          if (f.complete)
            TextButton.icon(onPressed: () => _openFile(f), icon: Icon(Plat.isWindows ? Icons.open_in_new_rounded : Icons.download_rounded, size: 18), label: Text(Plat.isWindows ? 'باز کردن' : 'ذخیره')),
          if (f.complete && f.isImage) TextButton.icon(onPressed: () => _preview(f), icon: const Icon(Icons.zoom_in_rounded, size: 18), label: const Text('نمایش')),
          if (f.complete && f.isImage && (s.teacher || s.board.canDraw))
            TextButton.icon(onPressed: () => _putOnBoard(f), icon: const Icon(Icons.draw_rounded, size: 18), label: const Text('روی تخته')),
          if (receiving)
            TextButton.icon(onPressed: () => s.files.request(f), icon: const Icon(Icons.refresh_rounded, size: 18), label: Text(f.parts.isEmpty ? 'دریافت' : 'دریافت دوباره')),
        ]),
      ]),
    );
  }

  Widget _filesPanel() => AnimatedBuilder(
        animation: s.files,
        builder: (context, _) {
          if (s.files.unseen > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) s.files.markSeen();
            });
          }
          final list = s.files.list;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _pickAndShare(),
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('ارسال فایل برای کلاس'),
                  ),
                ),
                if (Plat.isWindows) ...[
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'پوشه فایل‌های ذخیره‌شده',
                    onPressed: () async {
                      final d = await Plat.exportDir();
                      await Plat.openFolder('${d.path}\\Class files');
                    },
                    icon: const Icon(Icons.folder_open_rounded),
                  ),
                ],
              ]),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('PDF، تصویر، Word، PowerPoint، صدا و ... تا ۱۵ مگابایت. کسانی که دیرتر وارد شوند هم می‌توانند دریافت کنند.',
                  style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.5)),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('هنوز فایلی ارسال نشده', style: TextStyle(color: Colors.white38)))
                  : ListView(padding: const EdgeInsets.all(10), children: [for (final f in list) _fileTile(f)]),
            ),
          ]);
        },
      );

  Widget _toolCard(IconData ic, String title, String sub, List<Color> colors, VoidCallback onTap) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Icon(ic, color: Colors.white, size: 26),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
            ]),
          ]),
        ),
      );

  Future<void> _loadDraft() async {
    final raw = Store.p.getString('wb_draft');
    if (raw == null) {
      toast(context, 'تخته آماده‌ای پیدا نشد. از پنل استاد › کلاس زنده › «تخته هوشمند و آماده‌سازی درس» صفحات را آماده کنید.');
      return;
    }
    try {
      s.board.loadJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      s.setStage('board');
      toast(context, 'تخته آماده برای همه بارگذاری شد ✓');
    } catch (_) {
      toast(context, 'بارگذاری ممکن نشد');
    }
  }

  Future<void> _saveAttendance() async {
    try {
      final f = await Plat.saveBytes('Shavix_Attendance_${Plat.stamp()}.csv', utf8.encode(s.attendanceCsv()));
      if (!mounted) return;
      toast(context, 'حضور و غیاب ذخیره شد: ${f.path}');
      await Plat.openFolder(f.parent.path);
    } catch (e) {
      if (mounted) toast(context, 'ذخیره نشد: $e');
    }
  }

  Widget _toolsPanel() {
    final cards = <Widget>[
      _toolCard(Icons.tune_rounded, 'شیوه کلاس: ${s.mode.short}', 'تصویری، ارائه یا صوتی — همه خودکار دنبال می‌کنند', kNight, () async {
        final m = await pickClassMode(context, current: s.mode);
        if (m != null) await s.changeMode(m);
      }),
      _toolCard(Icons.how_to_vote_rounded, 'نظرسنجی / آزمونک', 'درست‌غلط، چهارگزینه‌ای، سنجش فهم', const [Color(0xFF8E72D6), Color(0xFFB98AD0)], () => showPollComposer(context, s.tools)),
      _toolCard(Icons.timer_rounded, 'تایمر کلاس', 'شمارش معکوس روی صفحه همه', kSunset, () => showTimerComposer(context, s.tools)),
      _toolCard(Icons.casino_rounded, 'انتخاب تصادفی', 'گردونه انتخاب دانش‌آموز', kMint, () {
        if (s.students.isEmpty) {
          toast(context, 'هنوز دانش‌آموزی در کلاس نیست');
          return;
        }
        s.tools.pickRandom(s.students);
      }),
      _toolCard(Icons.style_rounded, 'کارت واژه', 'نمایش و تلفظ خودکار برای همه', kRose, () => showCardComposer(context, s.tools)),
      _toolCard(stageMode == 'board' ? Icons.videocam_rounded : Icons.draw_rounded, stageMode == 'board' ? 'بازگشت به تصویر' : 'تخته برای همه', 'صحنه همه را عوض کن', kOcean, _toggleBoard),
      _toolCard(Icons.upload_file_rounded, 'تخته آماده', 'بارگذاری درسی که قبلاً آماده کرده‌اید', kNight, _loadDraft),
      _toolCard(Icons.fact_check_rounded, 'حضور و غیاب', 'ذخیره فایل CSV با ساعت ورود و خروج', const [Color(0xFF5BB5AE), Color(0xFF7FA6E3)], _saveAttendance),
      if (Plat.isDesktop)
        _toolCard(s.sharing ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded, s.sharing ? 'توقف اشتراک' : 'اشتراک صفحه', 'نمایش صفحه یا پنجره ویندوز', const [Color(0xFFEE9F7E), Color(0xFFE894BA)], _toggleShare),
    ];
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('جعبه ابزار استاد', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.25,
        children: cards,
      ),
      const SizedBox(height: 12),
      const Text('واکنش سریع', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      _reactionRow(),
      const SizedBox(height: 12),
      if (Plat.isDesktop)
        const Text('میان‌برها: Ctrl+M میکروفون • Ctrl+E دوربین • Ctrl+B تخته • Ctrl+Z / Ctrl+Y برگرداندن روی تخته',
            style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.6)),
    ]);
  }

  Widget _reactionRow() => Wrap(spacing: 4, runSpacing: 4, children: [
        for (final e in reactionEmojis)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => s.tools.react(e),
            child: Padding(padding: const EdgeInsets.all(6), child: Text(e, style: const TextStyle(fontSize: 24))),
          ),
      ]);

  void _sheet(Widget Function() builder, {double frac = 0.65}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(c).size.height * frac,
          child: AnimatedBuilder(animation: s, builder: (_, __) => builder()),
        ),
      ),
    ).whenComplete(() => s.markRead());
  }

  void _openReactions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (c) => SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: _reactionRow())),
    );
  }

  // ------------------------------------------------------------ desktop: screen share + devices
  Future<void> _toggleShare() async {
    if (s.sharing) {
      await s.stopShare();
      return;
    }
    final src = await showDialog<DesktopCapturerSource>(context: context, builder: (_) => const _ScreenPicker());
    if (src == null) return;
    final ok = await s.startShare(src);
    if (!mounted) return;
    toast(context, ok ? 'اشتراک صفحه شروع شد' : 'اشتراک صفحه ممکن نشد');
  }

  Future<void> _devices() async {
    await showDialog<void>(context: context, builder: (_) => _DeviceDialog(session: s));
  }

  // ------------------------------------------------------------ controls
  Widget _ctl(IconData ic, String label, VoidCallback f, {Color? bg, int badge = 0, String? tip}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Tooltip(
          message: tip ?? label,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              InkWell(
                onTap: f,
                customBorder: const CircleBorder(),
                child: CircleAvatar(radius: 24, backgroundColor: bg ?? Colors.white24, child: Icon(ic, color: Colors.white)),
              ),
              if (badge > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: CircleAvatar(radius: 10, backgroundColor: kBad, child: Text('$badge', style: const TextStyle(fontSize: 11, color: Colors.white))),
                ),
            ]),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
          ]),
        ),
      );

  Widget _controls({required bool wide}) {
    final board = stageMode == 'board';
    void side(int t) {
      if (wide) {
        setState(() {
          if (sideOpen && sideTab == t) {
            sideOpen = false;
          } else {
            sideOpen = true;
            sideTab = t;
          }
        });
        if (t == 0) s.markRead();
      } else {
        if (t == 0) {
          s.markRead();
          _sheet(() => _chatPanel(sheet: true));
        } else if (t == 1) {
          _sheet(_peoplePanel);
        } else if (t == 2) {
          _sheet(_filesPanel, frac: 0.75);
        } else {
          _sheet(_toolsPanel, frac: 0.8);
        }
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _ctl(s.mic ? Icons.mic : (s.micAllowed ? Icons.mic_off : Icons.lock_rounded), s.micAllowed || s.mic ? 'میکروفون' : 'با اجازه استاد', s.toggleMic,
              bg: s.mic ? null : kBad, tip: 'میکروفون (Ctrl+M)'),
          if (s.videoAllowed || s.cam)
            _ctl(s.cam ? Icons.videocam : Icons.videocam_off, 'دوربین', s.toggleCam, bg: s.cam ? null : kBad, tip: 'دوربین (Ctrl+E)'),
          if (Plat.isMobile) _ctl(Icons.cameraswitch_rounded, 'چرخش', s.switchCamera),
          if (Plat.isMobile) _ctl(s.speaker ? Icons.volume_up : Icons.hearing, s.speaker ? 'بلندگو' : 'گوشی', s.toggleSpeaker),
          if (Plat.isDesktop) _ctl(Icons.settings_input_component_rounded, 'دستگاه‌ها', _devices, tip: 'انتخاب دوربین، میکروفون و بلندگو'),
          if (Plat.isDesktop && s.teacher) _ctl(s.sharing ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded, s.sharing ? 'توقف اشتراک' : 'اشتراک صفحه', _toggleShare, bg: s.sharing ? kOrange : null),
          _ctl(board ? Icons.videocam_rounded : Icons.draw_rounded, board ? 'تصویر' : 'تخته', _toggleBoard, bg: board ? kTeal : null, tip: 'تخته هوشمند (Ctrl+B)'),
          if (!s.teacher) _ctl(Icons.back_hand_rounded, 'دست', s.toggleHand, bg: s.hand ? kAccent : null, tip: 'بالا بردن دست (Ctrl+H)'),
          _ctl(Icons.emoji_emotions_rounded, 'واکنش', _openReactions),
          _ctl(Icons.chat_rounded, 'گفتگو', () => side(0), badge: s.unread),
          _ctl(Icons.groups_rounded, 'افراد', () => side(1), badge: s.teacher ? s.handQueue.length : 0),
          _ctl(Icons.folder_copy_rounded, 'فایل‌ها', () => side(2), badge: s.files.unseen),
          if (s.teacher) _ctl(Icons.auto_awesome_rounded, 'ابزارها', () => side(3), bg: kBrand),
          if (s.teacher) _ctl(Icons.stop_circle_rounded, 'پایان برای همه', s.endForAll, bg: kBad),
          _ctl(Icons.call_end_rounded, 'خروج', () => Navigator.pop(context), bg: kBad),
        ]),
      ),
    );
  }

  Widget _sidebar() {
    final tabs = <List<dynamic>>[
      [Icons.chat_rounded, 'گفتگو'],
      [Icons.groups_rounded, 'افراد'],
      [Icons.folder_copy_rounded, 'فایل‌ها'],
      if (s.teacher) [Icons.auto_awesome_rounded, 'ابزارها'],
    ];
    final tab = sideTab.clamp(0, tabs.length - 1);
    if (tab == 0 && s.unread > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) s.markRead();
      });
    }
    return Container(
      width: 350,
      margin: const EdgeInsets.fromLTRB(8, 8, 0, 8),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => sideTab = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(gradient: tab == i ? const LinearGradient(colors: kAurora) : null, borderRadius: BorderRadius.circular(14)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(tabs[i][0] as IconData, size: 17, color: Colors.white),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(tabs[i][1] as String,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5)),
                      ),
                    ]),
                  ),
                ),
              ),
            IconButton(onPressed: () => setState(() => sideOpen = false), icon: const Icon(Icons.close_rounded, color: Colors.white54)),
          ]),
        ),
        Expanded(child: tab == 0 ? _chatPanel() : (tab == 1 ? _peoplePanel() : (tab == 2 ? _filesPanel() : _toolsPanel()))),
      ]),
    );
  }

  Widget _topBar() {
    final peers = s.peers.length + 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(children: [
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white)),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title, style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w800)),
            Text('$peers نفر • ${s.status}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white60)),
          ]),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(20)),
          child: Text(s.teacher || s.modeKnown ? 'کلاس ${s.mode.short}' : '...', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        _ClassClock(since: s.startedAt),
        if (s.room != Store.teacherMainRoom)
          IconButton(
            tooltip: 'کپی کد کلاس',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: s.room));
              toast(context, 'کد کلاس کپی شد: ${s.room}');
            },
            icon: const Icon(Icons.tag_rounded, color: Colors.white70),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        if (s.stage != _lastStage) {
          _lastStage = s.stage;
          myStage = null;
        }
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyM, control: true): s.toggleMic,
            const SingleActivator(LogicalKeyboardKey.keyE, control: true): s.toggleCam,
            const SingleActivator(LogicalKeyboardKey.keyB, control: true): _toggleBoard,
            const SingleActivator(LogicalKeyboardKey.keyH, control: true): () {
              if (!s.teacher) s.toggleHand();
            },
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true): s.board.undo,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true): s.board.redo,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: _bgDark,
              body: SafeArea(
                child: LayoutBuilder(builder: (context, cons) {
                  final wide = cons.maxWidth >= 1000;
                  final mainCol = Column(children: [
                    _topBar(),
                    Expanded(child: _stage(wide && sideOpen ? cons.maxWidth - 360 : cons.maxWidth, wide: wide)),
                    _controls(wide: wide),
                  ]);
                  if (!wide) return mainCol;
                  return Row(children: [
                    Expanded(child: mainCol),
                    if (sideOpen) _sidebar(),
                  ]);
                }),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ClassClock extends StatefulWidget {
  final int since;
  const _ClassClock({required this.since});
  @override
  State<_ClassClock> createState() => _ClassClockState();
}

class _ClassClockState extends State<_ClassClock> {
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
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
    final d = DateTime.now().millisecondsSinceEpoch - widget.since;
    final secs = d ~/ 1000;
    final h = secs ~/ 3600, m = (secs % 3600) ~/ 60, sec = secs % 60;
    final txt = '${h > 0 ? '$h:' : ''}${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: kBad.withAlpha(50), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.fiber_manual_record_rounded, color: kBad, size: 12),
        const SizedBox(width: 4),
        Text(txt, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

/// Windows/macOS screen & window picker.
class _ScreenPicker extends StatefulWidget {
  const _ScreenPicker();
  @override
  State<_ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<_ScreenPicker> {
  List<DesktopCapturerSource> sources = [];
  bool loading = true;
  SourceType type = SourceType.Screen;
  DesktopCapturerSource? selected;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final l = await desktopCapturer.getSources(types: [type], thumbnailSize: ThumbnailSize(320, 180));
      if (!mounted) return;
      setState(() {
        sources = l;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('چه چیزی نمایش داده شود؟'),
      content: SizedBox(
        width: 640,
        height: 420,
        child: Column(children: [
          SegmentedButton<SourceType>(
            segments: const [
              ButtonSegment(value: SourceType.Screen, icon: Icon(Icons.desktop_windows_rounded), label: Text('کل صفحه')),
              ButtonSegment(value: SourceType.Window, icon: Icon(Icons.web_asset_rounded), label: Text('یک پنجره')),
            ],
            selected: {type},
            onSelectionChanged: (v) {
              type = v.first;
              selected = null;
              _load();
            },
          ),
          const SizedBox(height: 12),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : (error != null
                    ? Center(child: Text('فهرست صفحه‌ها در دسترس نیست:\n$error', textAlign: TextAlign.center))
                    : GridView.count(
                        crossAxisCount: type == SourceType.Screen ? 2 : 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.3,
                        children: [
                          for (final src in sources)
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() => selected = src),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: selected?.id == src.id ? kBrand : Colors.grey.withAlpha(80), width: selected?.id == src.id ? 3 : 1),
                                ),
                                child: Column(children: [
                                  Expanded(
                                    child: src.thumbnail != null
                                        ? Image.memory(src.thumbnail!, gaplessPlayback: true, fit: BoxFit.contain)
                                        : Icon(type == SourceType.Screen ? Icons.monitor_rounded : Icons.web_asset_rounded, size: 48, color: kBrand),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(src.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                                ]),
                              ),
                            ),
                        ],
                      )),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton.icon(
          onPressed: selected == null ? null : () => Navigator.pop(context, selected),
          icon: const Icon(Icons.screen_share_rounded),
          label: const Text('شروع اشتراک'),
        ),
      ],
    );
  }
}

/// Camera / microphone / speaker selection (desktop).
class _DeviceDialog extends StatefulWidget {
  final ClassSession session;
  const _DeviceDialog({required this.session});
  @override
  State<_DeviceDialog> createState() => _DeviceDialogState();
}

class _DeviceDialogState extends State<_DeviceDialog> {
  List<MediaDeviceInfo> cams = [], mics = [], outs = [];
  bool loading = true;
  String? cam, mic, out;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.session;
    final c = await s.devices('videoinput');
    final m = await s.devices('audioinput');
    final o = await s.devices('audiooutput');
    if (!mounted) return;
    setState(() {
      cams = c;
      mics = m;
      outs = o;
      loading = false;
    });
  }

  Widget _section(String title, IconData ic, List<MediaDeviceInfo> list, String? sel, Future<void> Function(String id) onPick) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Row(children: [Icon(ic, size: 18, color: kBrand), const SizedBox(width: 6), Text(title, style: const TextStyle(fontWeight: FontWeight.w800))]),
      ),
      if (list.isEmpty)
        Text(
            ic == Icons.videocam_rounded
                ? 'دوربینی پیدا نشد'
                : 'فهرست دستگاه‌های صوتی بعد از روشن شدن میکروفون کامل می‌شود. اگر خالی ماند، دستگاه پیش‌فرض ویندوز (Settings › System › Sound) استفاده می‌شود.',
            style: TextStyle(color: softText(context), fontSize: 12, height: 1.5)),
      for (final d in list)
        RadioListTile<String>(
          dense: true,
          value: d.deviceId,
          groupValue: sel,
          title: Text(d.label.isEmpty ? d.deviceId : d.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          onChanged: (v) async {
            if (v == null) return;
            await onPick(v);
          },
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return AlertDialog(
      title: const Text('دستگاه‌های صوتی و تصویری'),
      content: SizedBox(
        width: 480,
        child: loading
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _section('دوربین', Icons.videocam_rounded, cams, cam, (id) async {
                    final ok = await s.selectCamera(id);
                    if (!mounted) return;
                    setState(() => cam = id);
                    if (!ok) toast(context, 'این دوربین در دسترس نیست');
                  }),
                  _section('میکروفون', Icons.mic_rounded, mics, mic, (id) async {
                    await s.selectMic(id);
                    if (mounted) setState(() => mic = id);
                  }),
                  _section('بلندگو / هدفون', Icons.headphones_rounded, outs, out, (id) async {
                    await s.selectSpeaker(id);
                    if (mounted) setState(() => out = id);
                  }),
                ]),
              ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
    );
  }
}
