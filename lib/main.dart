import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'classroom/class_ui.dart';
import 'classroom/sync.dart';
import 'core/applog.dart';
import 'core/store.dart';
import 'data/vocab.dart';
import 'ui/common.dart';
import 'ui/pages.dart';
import 'ui/vocab_ui.dart';
import 'ui/word_visual.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      AppLog.w('FlutterError: ${d.exceptionAsString()}\n${d.stack ?? ''}');
    };
    PlatformDispatcher.instance.onError = (e, st) {
      AppLog.w('Uncaught: $e\n$st');
      return true;
    };
    // Show a frame immediately (the Windows window appears only after the
    // first frame); heavy initialisation happens inside BootApp.
    runApp(const BootApp());
  }, (e, st) => AppLog.w('Zone error: $e\n$st'));
}

/// Start-up screen: initialises storage and content with timeouts and shows a
/// readable error (instead of an invisible window) if anything goes wrong.
class BootApp extends StatefulWidget {
  const BootApp({super.key});
  @override
  State<BootApp> createState() => _BootAppState();
}

class _BootAppState extends State<BootApp> {
  bool ready = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    setState(() => error = null);
    await AppLog.init();
    try {
      AppLog.w('boot: storage');
      await Store.init().timeout(const Duration(seconds: 15));
      AppLog.w('boot: vocabulary');
      await Vocab.load().timeout(const Duration(seconds: 20));
      await WordVisuals.load();
      AppLog.w('boot: ready');
      if (mounted) setState(() => ready = true);
    } catch (e, st) {
      AppLog.w('boot failed: $e\n$st');
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _resetData() async {
    // shared_preferences on Windows: %APPDATA%\<CompanyName>\<ProductName>\shared_preferences.json
    final base = Platform.environment['APPDATA'] ?? '';
    final sep = Platform.pathSeparator;
    for (final d in ['Shavix${sep}Shavix', 'com.shavix${sep}shavix', 'Shavix${sep}shavix']) {
      try {
        final f = File('$base$sep$d${sep}shared_preferences.json');
        if (await f.exists()) {
          await f.rename('${f.path}.bak');
          AppLog.w('settings reset: ${f.path}');
        }
      } catch (_) {}
    }
    _boot();
  }

  @override
  Widget build(BuildContext context) {
    if (ready) return const ShavixApp();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: LinearGradient(colors: kAurora, begin: Alignment.topRight, end: Alignment.bottomLeft)),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(color: Colors.white.withAlpha(45), borderRadius: BorderRadius.circular(30)),
                    child: const Center(child: Text('S', style: TextStyle(fontFamily: 'AppFont', color: Colors.white, fontSize: 56, fontWeight: FontWeight.w900))),
                  ),
                  const SizedBox(height: 14),
                  const Text('Shavix', style: TextStyle(fontFamily: 'AppFont', color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 18),
                  if (error == null)
                    const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                  else ...[
                    const Text('راه‌اندازی برنامه با خطا روبه‌رو شد', style: TextStyle(fontFamily: 'AppFont', color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: SelectableText(error!, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                    const SizedBox(height: 6),
                    SelectableText('Log: ${AppLog.dirPath}', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                      FilledButton.tonal(onPressed: _boot, child: const Text('تلاش دوباره', style: TextStyle(fontFamily: 'AppFont'))),
                      if (Platform.isWindows)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                          onPressed: _resetData,
                          child: const Text('بازنشانی تنظیمات و تلاش دوباره', style: TextStyle(fontFamily: 'AppFont')),
                        ),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ShavixApp extends StatelessWidget {
  const ShavixApp({super.key});

  ThemeData _theme(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: kBrand, brightness: b, primary: dark ? kBrand2 : kBrand, secondary: kPink);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b, fontFamily: 'AppFont');
    final radius = BorderRadius.circular(16);
    return base.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: dark ? const Color(0xFF1E1826) : const Color(0xFFFBF8FB),
      dialogTheme: DialogThemeData(backgroundColor: dark ? const Color(0xFF221B2B) : const Color(0xFFFCFAFD)),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: dark ? const Color(0xFF1E1826) : const Color(0xFFFBF8FB)),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: dark ? Colors.white : kInk,
        titleTextStyle: TextStyle(fontFamily: 'AppFont', fontSize: 20, fontWeight: FontWeight.w900, color: dark ? Colors.white : kInk),
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      textTheme: base.textTheme.apply(bodyColor: dark ? Colors.white : kInk, displayColor: dark ? Colors.white : kInk, fontFamily: 'AppFont'),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0x1FFFFFFF) : const Color(0xD9FFFFFF),
        border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: kBrand.withAlpha(35))),
        focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: kBrand, width: 2)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontFamily: 'AppFont', fontWeight: FontWeight.w800, fontSize: 15),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: kBrand.withAlpha(90), width: 1.5),
          textStyle: const TextStyle(fontFamily: 'AppFont', fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Store.dark,
      builder: (context, dark, _) => MaterialApp(
        title: 'Shavix',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fa'),
        supportedLocales: const [Locale('fa'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        scrollBehavior: const _AppScrollBehavior(),
        home: const Root(),
        builder: (context, child) => Stack(fit: StackFit.expand, children: [
          const Positioned.fill(child: AmbientBackdrop()),
          if (child != null) child,
        ]),
      ),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool onboarded = Store.onboarded;
  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: onboarded ? const Shell() : Onboarding(onDone: () => setState(() => onboarded = true)),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.delayed(const Duration(seconds: 3), () => ClassSync.studentSync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && DateTime.now().millisecondsSinceEpoch - Store.lastSync > 10 * 60000) {
      ClassSync.studentSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(goTab: (t) => setState(() => tab = t)),
      const VocabHome(),
      const SkillsPage(),
      const ClassLobby(),
      const ProfilePage(),
    ];
    return LayoutBuilder(builder: (context, cons) {
      if (cons.maxWidth >= 900) {
        // Windows / tablet layout: side rail + centred content column.
        return Scaffold(
          body: SafeArea(
            child: Row(children: [
              const SizedBox(width: 12),
              ShavixSideRail(index: tab, onTap: (i) => setState(() => tab = i)),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: IndexedStack(index: tab, children: pages),
                  ),
                ),
              ),
            ]),
          ),
        );
      }
      return Scaffold(
        extendBody: true,
        body: IndexedStack(index: tab, children: pages),
        bottomNavigationBar: ShavixNavBar(index: tab, onTap: (i) => setState(() => tab = i)),
      );
    });
  }
}

/// Mouse / trackpad drag scrolling on Windows, like a touch screen.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };
}

/// Desktop / tablet side navigation (used when the window is wide).
class ShavixSideRail extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const ShavixSideRail({super.key, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      width: 104,
      margin: const EdgeInsets.fromLTRB(0, 12, 12, 12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xB31E1826) : const Color(0xD9FFFFFF),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: kBrand.withAlpha(40), blurRadius: 26, offset: const Offset(0, 10))],
      ),
      child: Column(children: [
        const SizedBox(height: 18),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(gradient: const LinearGradient(colors: kAurora), borderRadius: BorderRadius.circular(18)),
          child: const Center(child: Text('S', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900))),
        ),
        const SizedBox(height: 6),
        Text('Shavix', style: TextStyle(fontWeight: FontWeight.w900, color: dark ? Colors.white : kInk)),
        const SizedBox(height: 18),
        for (var i = 0; i < ShavixNavBar.items.length; i++)
          ValueListenableBuilder<int>(
            valueListenable: Store.tick,
            builder: (context, _, __) {
              final sel = i == index;
              final badge = i == 3 ? Store.pendingCount : 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 84,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: sel ? const LinearGradient(colors: kAurora) : null,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(children: [
                      Badge(
                        isLabelVisible: badge > 0,
                        label: Text('$badge'),
                        child: Icon(ShavixNavBar.items[i][0] as IconData, color: sel ? Colors.white : softText(context)),
                      ),
                      const SizedBox(height: 4),
                      Text(ShavixNavBar.items[i][1] as String,
                          style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.w900 : FontWeight.w500, color: sel ? Colors.white : softText(context))),
                    ]),
                  ),
                ),
              );
            },
          ),
        const Spacer(),
        IconButton(
          tooltip: 'حالت تیره / روشن',
          onPressed: () => Store.setDark(!Store.dark.value),
          icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: softText(context)),
        ),
        const SizedBox(height: 12),
      ]),
    );
  }
}

/// Floating glass-like navigation bar with an animated gradient pill.
class ShavixNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const ShavixNavBar({super.key, required this.index, required this.onTap});

  static const items = <List<dynamic>>[
    [Icons.home_rounded, 'خانه'],
    [Icons.style_rounded, 'واژگان'],
    [Icons.extension_rounded, 'مهارت‌ها'],
    [Icons.video_call_rounded, 'کلاس'],
    [Icons.person_rounded, 'من'],
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        height: 68,
        decoration: BoxDecoration(
          color: isDark(context) ? const Color(0xB31E1826) : const Color(0xD9FFFFFF),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [BoxShadow(color: kBrand.withAlpha(45), blurRadius: 26, offset: const Offset(0, 10))],
        ),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: ValueListenableBuilder<int>(
                  valueListenable: Store.tick,
                  builder: (context, _, __) {
                    final sel = i == index;
                    final badge = i == 3 ? Store.pendingCount : 0;
                    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Stack(clipBehavior: Clip.none, children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          padding: EdgeInsets.symmetric(horizontal: sel ? 16 : 8, vertical: 6),
                          decoration: BoxDecoration(
                            gradient: sel ? const LinearGradient(colors: kAurora) : null,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(items[i][0] as IconData, color: sel ? Colors.white : softText(context), size: 24),
                        ),
                        if (badge > 0)
                          Positioned(
                            top: -4,
                            right: -2,
                            child: CircleAvatar(radius: 9, backgroundColor: kBad, child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 10))),
                          ),
                      ]),
                      const SizedBox(height: 3),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontFamily: 'AppFont',
                          fontSize: 11,
                          fontWeight: sel ? FontWeight.w900 : FontWeight.w500,
                          color: sel ? kBrand : softText(context),
                        ),
                        child: Text(items[i][1] as String),
                      ),
                    ]);
                  },
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
