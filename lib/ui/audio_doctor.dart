import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../core/applog.dart';
import '../core/audio.dart';
import '../core/platform.dart';
import '../core/store.dart';
import '../core/voice.dart';
import '../core/win_native.dart';
import '../core/win_stt.dart';
import '../core/win_tts.dart';
import 'common.dart';

/// Windows: step-by-step check of speakers, voices, microphone and speech
/// recognition, with one-click fixes (engine choice, Windows settings).
class AudioDoctorPage extends StatefulWidget {
  const AudioDoctorPage({super.key});
  @override
  State<AudioDoctorPage> createState() => _AudioDoctorPageState();
}

class _AudioDoctorPageState extends State<AudioDoctorPage> {
  bool loading = true;
  bool native = false;
  String privacy = 'unknown';
  List<String> mics = [], outs = [];
  List<Map<String, dynamic>> voices = [];
  Map<String, dynamic> stt = {};
  String ttsReport = '';
  String sttReport = '';
  String recReport = '';
  int micLevel = 0;
  bool micTesting = false;
  bool sttTesting = false;
  bool ttsTesting = false;
  bool recTesting = false;
  String? recB64;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (sttTesting) Voice.stopListening();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    native = await WinNative.available();
    if (native) {
      privacy = await WinNative.micPrivacy();
      final d = await WinNative.map('devices');
      mics = [for (final e in (d['inputs'] as List? ?? const [])) '$e'];
      outs = [for (final e in (d['outputs'] as List? ?? const [])) '$e'];
      voices = await WinTts.voices();
      stt = await WinStt.info(refresh: true);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _tone() async {
    final ok = await WinNative.call('tone');
    if (mounted && ok != true) toast(context, 'پخش صدای آزمایشی ممکن نشد. بلندگوی پیش‌فرض ویندوز را بررسی کن.');
  }

  Future<void> _testTts() async {
    setState(() {
      ttsTesting = true;
      ttsReport = 'در حال پخش...';
    });
    final r = await WinTts.test();
    if (!mounted) return;
    setState(() {
      ttsTesting = false;
      ttsReport = r;
    });
  }

  Future<void> _micTest() async {
    final problem = await WinNative.micProblem();
    if (problem != null) {
      if (mounted) toast(context, problem);
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}${Platform.pathSeparator}shx_mictest.wav';
    final r = await WinNative.map('recStart', {'path': path, 'rate': 16000, 'format': 'pcm'});
    if (r['ok'] != true) {
      if (mounted) toast(context, 'میکروفون باز نشد: ${r['error'] ?? WinNative.lastError}');
      return;
    }
    setState(() {
      micTesting = true;
      micLevel = 0;
    });
    var peak = 0;
    for (var i = 0; i < 40 && mounted; i++) {
      await Future.delayed(const Duration(milliseconds: 125));
      final l = await WinNative.map('recLevel');
      final v = (l['level'] as int?) ?? 0;
      if (v > peak) peak = v;
      if (mounted) setState(() => micLevel = v);
    }
    await WinNative.call('recStop');
    if (!mounted) return;
    setState(() {
      micTesting = false;
      micLevel = 0;
    });
    toast(
        context,
        peak >= 4
            ? 'میکروفون کار می‌کند ✓ (بیشترین سطح صدا: $peak٪)'
            : 'صدایی از میکروفون نرسید. میکروفون پیش‌فرض را در Settings › System › Sound عوض کن، کلید Mute هدست را بررسی کن و دسترسی میکروفون را روشن کن.');
  }

  Future<void> _sttTest() async {
    if (sttTesting) {
      await Voice.stopListening();
      return;
    }
    setState(() {
      sttTesting = true;
      sttReport = 'بگو: «Hello, how are you today?»';
    });
    final ok = await Voice.listen((w, fin) {
      if (!mounted) return;
      setState(() => sttReport = '${fin ? '✓ ' : '… '}$w');
    }, listenFor: const Duration(seconds: 10), pauseFor: const Duration(seconds: 2));
    if (!ok) {
      if (mounted) {
        setState(() {
          sttTesting = false;
          sttReport = Voice.lastError;
        });
      }
      return;
    }
    void done() {
      if (!Voice.listening.value) {
        Voice.listening.removeListener(done);
        if (mounted) {
          setState(() {
            sttTesting = false;
            sttReport = '$sttReport\nموتور: ${Voice.winEngine == 'sapi' ? 'SAPI آفلاین (${WinStt.engineName})' : 'WinRT (آنلاین ویندوز)'}';
          });
        }
      }
    }

    Voice.listening.addListener(done);
  }

  Future<void> _recTest() async {
    if (recTesting) return;
    final ok = await VoiceNotes.start();
    if (!ok) {
      if (mounted) setState(() => recReport = VoiceNotes.lastError.isEmpty ? 'ضبط شروع نشد' : VoiceNotes.lastError);
      return;
    }
    setState(() {
      recTesting = true;
      recReport = '● در حال ضبط ۴ ثانیه... چیزی بگو';
      recB64 = null;
    });
    await Future.delayed(const Duration(seconds: 4));
    final b = await VoiceNotes.stop();
    if (!mounted) return;
    setState(() {
      recTesting = false;
      recB64 = b;
      recReport = b == null
          ? (VoiceNotes.lastError.isEmpty ? 'فایلی ضبط نشد' : VoiceNotes.lastError)
          : 'ضبط شد ✓ (${(b.length * 3 / 4 / 1024).round()} KB، موتور: ${Store.winRecNative ? 'ضبط بومی ویندوز' : 'Media Foundation'}) — دکمه پخش را بزن';
    });
  }

  String _report() {
    final b = StringBuffer()
      ..writeln('Shavix audio report ${DateTime.now().toIso8601String()}')
      ..writeln('Windows: ${Platform.operatingSystemVersion}')
      ..writeln('native module: $native ${native ? '' : WinNative.lastError}')
      ..writeln('mic privacy: $privacy')
      ..writeln('inputs: ${mics.join(' | ')}')
      ..writeln('outputs: ${outs.join(' | ')}')
      ..writeln('english voices: ${voices.map((v) => '${v['name']}${v['onecore'] == true ? ' (OneCore)' : ''}').join(' | ')}')
      ..writeln('recognizer: ${stt['available'] == true ? stt['name'] : 'none'}; all: ${(stt['all'] as List? ?? const []).map((e) => (e as Map)['name']).join(' | ')}')
      ..writeln('tts engine: ${WinTts.engine}; last: ${WinTts.lastEngine} ${WinTts.lastInfo}')
      ..writeln('stt engine: ${WinStt.engine}; last error: ${Voice.lastError}')
      ..writeln('record native: ${Store.winRecNative}; play native: ${Store.winPlayNative}')
      ..writeln('failed plugins: ${AppLog.failedPlugins.join(', ')}');
    return b.toString();
  }

  Widget _row(bool? ok, String title, String sub, {List<Widget> actions = const []}) {
    final c = ok == null ? kAccent : (ok ? kGood : kBad);
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ok == null ? Icons.help_outline_rounded : (ok ? Icons.check_circle_rounded : Icons.error_rounded), color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 3),
              SelectableText(sub, style: TextStyle(color: softText(context), fontSize: 12.5, height: 1.6)),
            ]),
          ),
        ]),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: actions),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!Plat.isWindows) {
      return Scaffold(appBar: AppBar(title: const Text('عیب‌یابی صدا')), body: const Center(child: Text('این صفحه مخصوص ویندوز است.')));
    }
    final recOk = stt['available'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('عیب‌یابی صدا و میکروفون'), actions: [
        IconButton(tooltip: 'بررسی دوباره', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
              _row(
                native,
                'ماژول صوتی ویندوز',
                native
                    ? 'فعال است: تلفظ، تشخیص گفتار آفلاین، ضبط و پخش مستقیم از خود ویندوز انجام می‌شود.'
                    : 'در این نسخه پیدا نشد (${WinNative.lastError}). برنامه را از آخرین خروجی GitHub دوباره نصب کن.',
              ),
              const SectionTitle('۱. بلندگو و تلفظ'),
              _row(
                outs.isNotEmpty,
                'بلندگو / هدفون',
                outs.isEmpty ? 'هیچ خروجی صوتی پیدا نشد.' : outs.join('\n'),
                actions: [
                  OutlinedButton.icon(onPressed: _tone, icon: const Icon(Icons.music_note_rounded), label: const Text('پخش بوق آزمایشی')),
                  TextButton(onPressed: WinNative.openSoundSettings, child: const Text('تنظیمات صدای ویندوز')),
                ],
              ),
              _row(
                voices.isNotEmpty,
                'صداهای انگلیسی ویندوز (${voices.length})',
                voices.isEmpty
                    ? 'هیچ صدای انگلیسی نصب نیست. Settings › Time & language › Speech › Add voices › English (United States) را نصب کن. تا آن موقع از موتور «صداهای جدید ویندوز» استفاده می‌شود.'
                    : voices.map((v) => '• ${v['name']}${v['onecore'] == true ? '  (OneCore)' : ''}').join('\n'),
                actions: [
                  TextButton(onPressed: WinNative.openSpeechSettings, child: const Text('افزودن صدا')),
                ],
              ),
              const WinVoicePanel(),
              if (ttsReport.isNotEmpty) Padding(padding: const EdgeInsets.all(6), child: SelectableText(ttsReport, textDirection: TextDirection.ltr)),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                    onPressed: ttsTesting ? null : _testTts, icon: const Icon(Icons.record_voice_over_rounded), label: const Text('آزمایش تلفظ')),
              ),
              const SectionTitle('۲. میکروفون'),
              _row(
                mics.isNotEmpty && privacy != 'denied',
                'میکروفون',
                [
                  if (mics.isEmpty) 'هیچ میکروفونی پیدا نشد.' else mics.join('\n'),
                  if (privacy == 'denied') '⚠ دسترسی میکروفون در تنظیمات حریم خصوصی ویندوز بسته است.',
                ].join('\n'),
                actions: [
                  FilledButton.tonalIcon(
                      onPressed: micTesting ? null : _micTest, icon: const Icon(Icons.graphic_eq_rounded), label: Text(micTesting ? 'حرف بزن...' : 'آزمایش میکروفون (۵ ثانیه)')),
                  TextButton(onPressed: WinNative.openMicSettings, child: const Text('دسترسی میکروفون')),
                ],
              ),
              if (micTesting)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: LinearProgressIndicator(value: (micLevel / 100).clamp(0.0, 1.0), minHeight: 12, borderRadius: BorderRadius.circular(8), color: kGood),
                ),
              _row(recB64 != null ? true : null, 'ضبط پیام صوتی', recReport.isEmpty ? 'یک ضبط آزمایشی ۴ ثانیه‌ای بگیر و پخش کن.' : recReport, actions: [
                FilledButton.tonalIcon(onPressed: recTesting ? null : _recTest, icon: const Icon(Icons.mic_rounded), label: const Text('ضبط آزمایشی')),
                if (recB64 != null)
                  OutlinedButton.icon(onPressed: () => VoiceNotes.play(recB64!, 'doctor_test'), icon: const Icon(Icons.play_arrow_rounded), label: const Text('پخش')),
                TextButton(
                  onPressed: () => setState(() {
                    Store.winRecNative = !Store.winRecNative;
                  }),
                  child: Text(Store.winRecNative ? 'موتور ضبط: بومی ویندوز (تغییر)' : 'موتور ضبط: Media Foundation (تغییر)'),
                ),
              ]),
              const SectionTitle('۳. تشخیص گفتار (اسپیکینگ)'),
              _row(
                recOk,
                'موتور تشخیص گفتار انگلیسی',
                recOk
                    ? 'نصب است: ${stt['name']} (آفلاین، بدون نیاز به اینترنت)'
                    : 'موتور آفلاین انگلیسی پیدا نشد. Settings › Time & language › Language & region › Add a language › English (United States) و در Options آن «Speech recognition» را نصب کن. تا آن موقع موتور آنلاین ویندوز امتحان می‌شود (Settings › Privacy › Speech › Online speech recognition باید روشن باشد).',
                actions: [
                  if (!recOk) TextButton(onPressed: WinNative.openLanguageSettings, child: const Text('تنظیمات زبان')),
                  TextButton(onPressed: () => WinNative.openUri('ms-settings:privacy-speech'), child: const Text('حریم خصوصی گفتار')),
                ],
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'auto', label: Text('خودکار')),
                  ButtonSegment(value: 'sapi', label: Text('آفلاین SAPI')),
                  ButtonSegment(value: 'winrt', label: Text('آنلاین ویندوز')),
                ],
                selected: {WinStt.engine},
                onSelectionChanged: (v) => setState(() {
                  WinStt.engine = v.first;
                  Voice.resetStt();
                }),
              ),
              const SizedBox(height: 8),
              Row(children: [
                FilledButton.icon(
                  onPressed: _sttTest,
                  icon: Icon(sttTesting ? Icons.stop_rounded : Icons.mic_rounded),
                  label: Text(sttTesting ? 'توقف' : 'آزمایش تشخیص گفتار'),
                ),
                const SizedBox(width: 10),
                Expanded(child: SelectableText(sttReport, style: const TextStyle(fontSize: 13))),
              ]),
              const SectionTitle('گزارش'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _report()));
                    toast(context, 'گزارش کپی شد؛ آن را برای پشتیبانی بفرست.');
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('کپی گزارش فنی'),
                ),
                OutlinedButton.icon(onPressed: () => Plat.openFolder(AppLog.dirPath), icon: const Icon(Icons.folder_open_rounded), label: const Text('پوشه لاگ')),
              ]),
            ]),
    );
  }
}

/// Windows: choose the speech engine / voice and test it (used in settings and the doctor page).
class WinVoicePanel extends StatefulWidget {
  const WinVoicePanel({super.key});
  @override
  State<WinVoicePanel> createState() => _WinVoicePanelState();
}

class _WinVoicePanelState extends State<WinVoicePanel> {
  String report = '';
  bool testing = false;
  List<Map<String, dynamic>> voices = [];

  @override
  void initState() {
    super.initState();
    WinTts.voices().then((v) {
      if (mounted) setState(() => voices = v);
    });
  }

  Future<void> _test() async {
    setState(() {
      testing = true;
      report = 'در حال پخش...';
    });
    final r = await WinTts.test();
    if (!mounted) return;
    setState(() {
      testing = false;
      report = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = voices.map((v) => '${v['id']}').toSet();
    final sel = ids.contains(WinTts.voiceId) ? WinTts.voiceId : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(height: 24),
      const Text('موتور صدای ویندوز', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'auto', label: Text('خودکار')),
          ButtonSegment(value: 'native', label: Text('SAPI ویندوز')),
          ButtonSegment(value: 'onecore', label: Text('صداهای جدید')),
        ],
        selected: {WinTts.engine},
        onSelectionChanged: (v) => setState(() => WinTts.engine = v.first),
      ),
      if (voices.isNotEmpty) ...[
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: sel,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'صدای انگلیسی'),
          items: [
            const DropdownMenuItem(value: '', child: Text('انتخاب خودکار (بهترین صدا برای لهجه)')),
            for (final v in voices)
              DropdownMenuItem(value: '${v['id']}', child: Text('${v['name']}${v['onecore'] == true ? '  (OneCore)' : ''}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => WinTts.voiceId = v ?? ''),
        ),
      ],
      const SizedBox(height: 8),
      Row(children: [
        FilledButton.tonalIcon(onPressed: testing ? null : _test, icon: const Icon(Icons.record_voice_over_rounded), label: const Text('آزمایش صدا')),
        const SizedBox(width: 10),
        Expanded(child: SelectableText(report, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11.5, color: softText(context)))),
      ]),
      const SizedBox(height: 6),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => push(context, const AudioDoctorPage()),
          icon: const Icon(Icons.medical_services_rounded),
          label: const Text('عیب‌یابی کامل صدا و میکروفون'),
        ),
      ),
    ]);
  }
}
