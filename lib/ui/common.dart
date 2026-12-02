import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import '../core/voice.dart';

// ================= Shavix "Velvet Dusk" design system (calm glass) =================
const kBrand = Color(0xFF8E72D6);
const kBrand2 = Color(0xFFB9A2EE);
const kPink = Color(0xFFE894BA);
const kAccent = Color(0xFFF2C38B);
const kGood = Color(0xFF5FC4A6);
const kBad = Color(0xFFE27D8E);
const kSky = Color(0xFF7FA6E3);
const kTeal = Color(0xFF5BB5AE);
const kOrange = Color(0xFFEE9F7E);
const kInk = Color(0xFF251C30);

const kAurora = [Color(0xFF6E58B8), Color(0xFF9A6BB4), Color(0xFFC97B9E)];
const kSunset = [Color(0xFFC9786A), Color(0xFFD9A06E)];
const kOcean = [Color(0xFF5A7FBF), Color(0xFF4E9C98)];
const kMint = [Color(0xFF4E9F88), Color(0xFF7DBFA3)];
const kRose = [Color(0xFFC46F92), Color(0xFFD48C88)];
const kNight = [Color(0xFF2A2038), Color(0xFF5E4A8E)];

/// Gradient palette per skill.
const skillColors = <String, List<Color>>{
  'listening': kOcean,
  'speaking': kSunset,
  'reading': [Color(0xFF4E9C98), Color(0xFF4E9F88)],
  'writing': kRose,
  'grammar': [Color(0xFF7C66C2), Color(0xFF5E4A8E)],
  'games': kSunset,
  'vocab': kAurora,
  'tprs': kNight,
};

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color cardColor(BuildContext c) => isDark(c) ? const Color(0xFF1E1826) : Colors.white;

/// Frosted-glass surface used by cards (lets the living sky shine through).
Color glassColor(BuildContext c) => isDark(c) ? const Color(0x1FFFFFFF) : const Color(0xC7FFFFFF);
Color glassBorder(BuildContext c) => isDark(c) ? const Color(0x24FFFFFF) : const Color(0x66FFFFFF);
Color softText(BuildContext c) => isDark(c) ? Colors.white60 : const Color(0xFF77708A);

List<BoxShadow> softShadow(BuildContext c, [Color? tint]) => isDark(c)
    ? const []
    : [BoxShadow(color: (tint ?? kBrand).withAlpha(28), blurRadius: 22, offset: const Offset(0, 8))];

/// English text (always left-to-right inside the RTL app).
class En extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? align;
  final int? maxLines;
  const En(this.text, {super.key, this.style, this.align, this.maxLines});
  @override
  Widget build(BuildContext context) => Text(text,
      textDirection: TextDirection.ltr,
      style: style,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: align ?? TextAlign.left);
}

class SpeakButton extends StatelessWidget {
  final String text;
  final double? rate;
  final double size;
  final Color? color;
  const SpeakButton(this.text, {super.key, this.rate, this.size = 24, this.color});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'پخش',
        iconSize: size,
        color: color ?? kBrand,
        icon: Icon(rate != null && rate! < 0.35 ? Icons.slow_motion_video_rounded : Icons.volume_up_rounded),
        onPressed: () => Voice.say(text, rate: rate),
      );
}

/// Pages that must use the whole window on desktop (live class, whiteboard).
mixin FullWidthPage {}

/// On wide desktop windows, normal pages are shown as a centred column
/// instead of being stretched across the whole monitor.
class DesktopFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const DesktopFrame({super.key, required this.child, this.maxWidth = 1040});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, cons) {
        if (cons.maxWidth <= maxWidth + 140) return child;
        final dark = isDark(context);
        return ColoredBox(
          color: dark ? const Color(0x33000000) : const Color(0x22FFFFFF),
          child: Center(
            child: Container(
              width: maxWidth,
              decoration: BoxDecoration(boxShadow: [BoxShadow(color: kBrand.withAlpha(dark ? 40 : 28), blurRadius: 48)]),
              child: child,
            ),
          ),
        );
      });
}

/// Centres [child] and limits its width (no effect on phones).
class MaxWidth extends StatelessWidget {
  final double width;
  final Widget child;
  const MaxWidth(this.width, {super.key, required this.child});
  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: child));
}

bool isWide(BuildContext c, [double w = 760]) => MediaQuery.sizeOf(c).width >= w;

/// Smooth fade + slide page transition.
Future<T?> push<T>(BuildContext c, Widget w) => Navigator.of(c).push<T>(PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, __, ___) => w is FullWidthPage ? w : DesktopFrame(child: w),
      transitionsBuilder: (_, a, __, child) {
        final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    ));

/// Press-to-shrink micro-interaction.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap,
        child: MouseRegion(
          cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: AnimatedScale(scale: down ? widget.scale : 1, duration: const Duration(milliseconds: 120), child: widget.child),
        ),
      );
}

/// Staggered entrance animation.
class FadeIn extends StatefulWidget {
  final Widget child;
  final int index;
  const FadeIn({super.key, required this.child, this.index = 0});
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> {
  bool shown = false;
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 40 + 55 * min(widget.index, 12)), () {
      if (mounted) setState(() => shown = true);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOut,
        child: AnimatedSlide(
          offset: shown ? Offset.zero : const Offset(0, 0.08),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      );
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry margin;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.radius = 22, this.margin = const EdgeInsets.symmetric(vertical: 6)});
  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? glassColor(context),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: softShadow(context),
        border: Border.all(color: glassBorder(context)),
      ),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

class GradientBox extends StatelessWidget {
  final List<Color> colors;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  const GradientBox({super.key, required this.colors, required this.child, this.radius = 24, this.padding = const EdgeInsets.all(18), this.margin = const EdgeInsets.symmetric(vertical: 6), this.onTap});
  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors, begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [BoxShadow(color: colors.first.withAlpha(70), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(children: [
          // decorative aurora bubbles
          Positioned(top: -30, left: -20, child: _bubble(110, 26)),
          Positioned(bottom: -40, right: -10, child: _bubble(140, 18)),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withAlpha(34), Colors.white.withAlpha(0)],
                    stops: const [0, 0.55],
                  ),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ]),
      ),
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }

  Widget _bubble(double s, int a) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(a)));
}

/// Large gradient page header.
class HeroHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final List<Color> colors;
  final Widget? bottom;
  const HeroHeader({super.key, required this.title, this.subtitle, this.icon = Icons.auto_awesome_rounded, this.colors = kAurora, this.bottom});
  @override
  Widget build(BuildContext context) => GradientBox(
        colors: colors,
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Colors.white.withAlpha(45), borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                if (subtitle != null) Text(subtitle!, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
              ]),
            ),
          ]),
          if (bottom != null) ...[const SizedBox(height: 14), bottom!],
        ]),
      );
}

class MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;
  final String? badge;
  const MenuTile({super.key, required this.icon, required this.title, this.subtitle, this.color = kBrand, required this.onTap, this.trailing, this.badge});
  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!], begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: color.withAlpha(70), blurRadius: 12, offset: const Offset(0, 5))],
          ),
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
              if (badge != null) ...[const SizedBox(width: 6), Pill(badge!, color: kPink)],
            ]),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(subtitle!, style: TextStyle(fontSize: 12.5, color: softText(context), height: 1.45)),
            ],
          ]),
        ),
        trailing ??
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color.withAlpha(25), shape: BoxShape.circle),
              child: Icon(Icons.chevron_left_rounded, color: color, size: 20),
            ),
      ]),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final bool solid;
  const Pill(this.text, {super.key, this.color = kBrand, this.solid = true});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: solid ? color : color.withAlpha(30), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: solid ? Colors.white : color, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

class InfoBox extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  const InfoBox(this.text, {super.key, this.icon = Icons.lightbulb_outline_rounded, this.color = kAccent});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(isDark(context) ? 40 : 26),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withAlpha(60)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: color.withAlpha(45), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.7, fontSize: 13.5))),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Row(children: [
          Container(width: 5, height: 20, decoration: BoxDecoration(gradient: const LinearGradient(colors: kAurora), borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
          if (trailing != null) trailing!,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(gradient: LinearGradient(colors: [kBrand.withAlpha(40), kPink.withAlpha(40)]), shape: BoxShape.circle),
            child: Icon(icon, size: 46, color: kBrand),
          ),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: softText(context), height: 1.6)),
        ]),
      );
}

/// Circular progress ring with rounded caps and gradient.
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final List<Color> colors;
  final Color track;
  final Widget? child;
  const ProgressRing({super.key, required this.value, this.size = 80, this.stroke = 9, this.colors = kAurora, this.track = const Color(0x22FFFFFF), this.child});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CustomPaint(
            painter: _RingPainter(v, stroke, colors, track),
            child: Center(child: child),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double v, stroke;
  final List<Color> colors;
  final Color track;
  _RingPainter(this.v, this.stroke, this.colors, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(r, 0, 2 * pi, false, bg);
    if (v <= 0) return;
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(colors: [...colors, colors.first], transform: const GradientRotation(-pi / 2)).createShader(rect);
    canvas.drawArc(r, -pi / 2, 2 * pi * v, false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.v != v;
}

/// Colored word chips: green = matched, red = missed.
class WordDiff extends StatelessWidget {
  final List<String> words;
  final List<bool> ok;
  const WordDiff(this.words, this.ok, {super.key});
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < words.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: (ok[i] ? kGood : kBad).withAlpha(36), borderRadius: BorderRadius.circular(10)),
              child: Text(words[i], style: TextStyle(color: ok[i] ? kGood : kBad, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
}

/// Burst of confetti (pure Flutter, no packages).
class Confetti extends StatefulWidget {
  const Confetti({super.key});
  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();
  final parts = List.generate(70, (i) {
    final r = Random(i * 7919);
    return [r.nextDouble(), r.nextDouble() * 0.6 + 0.4, r.nextDouble() * 2 - 1, r.nextInt(6).toDouble(), r.nextDouble()];
  });
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: _ConfettiPainter(c.value, parts), size: Size.infinite)),
      );
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  final List<List<double>> parts;
  _ConfettiPainter(this.t, this.parts);
  static const cols = [kBrand, kPink, kAccent, kGood, kSky, kOrange];
  @override
  void paint(Canvas canvas, Size size) {
    for (final p in parts) {
      final x = size.width * (0.5 + (p[0] - 0.5) * 1.4 * t) + p[2] * 40 * sin(t * 8 + p[4] * 6);
      final y = size.height * (-0.1 + t * p[1] * 1.3) + 30 * sin(t * 3 + p[4]);
      final paint = Paint()..color = cols[p[3].toInt()].withAlpha((255 * (1 - t * 0.7)).round().clamp(0, 255));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 10 * p[2]);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2, 8, 4), const Radius.circular(1)), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}

/// Shows a celebratory result dialog and awards XP.
Future<void> showResult(BuildContext context, {required int correct, required int total, required String skill, String? note}) async {
  final pct = total == 0 ? 0 : (correct * 100 / total).round();
  final xp = correct * 2 + (pct == 100 ? 5 : 0);
  await Store.addXp(xp, skill: skill);
  if (pct == 100) Store.bump('perfect');
  Store.bump('sessions');
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(28),
      child: Stack(children: [
        Container(
          decoration: BoxDecoration(color: cardColor(c), borderRadius: BorderRadius.circular(28)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GradientBox(
              colors: pct >= 80 ? kMint : (pct >= 50 ? kAurora : kSunset),
              margin: EdgeInsets.zero,
              radius: 28,
              child: SizedBox(
                width: double.infinity,
                child: Column(children: [
                  Text(pct >= 80 ? '🏆' : (pct >= 50 ? '👏' : '💪'), style: const TextStyle(fontSize: 48)),
                  Text(pct >= 80 ? 'فوق‌العاده بود!' : (pct >= 50 ? 'خوب بود!' : 'ادامه بده، داری یاد می‌گیری'),
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                ProgressRing(
                  value: pct / 100,
                  size: 96,
                  track: kBrand.withAlpha(25),
                  colors: pct >= 80 ? kMint : kAurora,
                  child: Text('$pct٪', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 10),
                Text('$correct از $total', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Pill('+$xp XP', color: kBrand),
                if (note != null) ...[const SizedBox(height: 12), Text(note, textAlign: TextAlign.center, style: TextStyle(color: softText(c), height: 1.6))],
                const SizedBox(height: 16),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(c), child: const Text('ادامه'))),
              ]),
            ),
          ]),
        ),
        if (pct >= 80) const Positioned.fill(child: Confetti()),
      ]),
    ),
  );
}

class MicButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final double size;
  const MicButton({super.key, required this.active, required this.onTap, this.size = 74});
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: active ? const [kBad, kPink] : kAurora),
            boxShadow: [BoxShadow(color: (active ? kBad : kBrand).withAlpha(100), blurRadius: active ? 30 : 14, spreadRadius: active ? 6 : 0)],
          ),
          child: Icon(active ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: size * 0.46),
        ),
      );
}

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
    content: Text(msg),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ));
}

/// Human friendly "time ago" in Persian.
String ago(int ms) {
  if (ms <= 0) return 'هرگز';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 2) return 'همین الان';
  if (d.inMinutes < 60) return '${d.inMinutes} دقیقه پیش';
  if (d.inHours < 24) return '${d.inHours} ساعت پیش';
  if (d.inDays < 30) return '${d.inDays} روز پیش';
  return '${d.inDays ~/ 30} ماه پیش';
}

/// Remaining-time label for due dates.
String dueLabel(int due) {
  if (due <= 0) return 'بدون مهلت';
  final d = DateTime.fromMillisecondsSinceEpoch(due).difference(DateTime.now());
  if (d.isNegative) return 'مهلت تمام شده';
  if (d.inHours < 24) return '${d.inHours} ساعت مانده';
  return '${d.inDays} روز مانده';
}


// ============================ Living sky ============================
/// Calm, slowly breathing aurora behind every page. Its colours follow the
/// time of day: dawn (peach / rose), day (lavender / sky), dusk (orchid /
/// amber) and night (indigo / plum). Cheap to draw: radial gradients only,
/// redrawn ~12 times per second, and it can be switched off in settings.
class AmbientBackdrop extends StatefulWidget {
  const AmbientBackdrop({super.key});
  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop> {
  Timer? _t;
  double phase = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 85), (_) {
      if (!Store.ambient.value) return;
      if (mounted) setState(() => phase += 0.0035);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return RepaintBoundary(
      child: CustomPaint(painter: _SkyPainter(phase: phase, dark: dark, palette: skyPalette(DateTime.now().hour, dark)), size: Size.infinite),
    );
  }
}

/// [base top, base bottom, glow 1, glow 2, glow 3]
List<Color> skyPalette(int hour, bool dark) {
  if (dark) {
    if (hour >= 5 && hour < 11) return const [Color(0xFF17111C), Color(0xFF1F1520), Color(0xFFB0707E), Color(0xFF7A5B9E), Color(0xFFC79A7A)];
    if (hour >= 11 && hour < 17) return const [Color(0xFF13111D), Color(0xFF1A1626), Color(0xFF7466B8), Color(0xFF4F7FA8), Color(0xFF9A72B0)];
    if (hour >= 17 && hour < 21) return const [Color(0xFF160F19), Color(0xFF221522), Color(0xFFA0638F), Color(0xFFC08A62), Color(0xFF6B4F9A)];
    return const [Color(0xFF0E0C16), Color(0xFF151223), Color(0xFF4B3F8C), Color(0xFF7A4A82), Color(0xFF2F5A7A)];
  }
  if (hour >= 5 && hour < 11) return const [Color(0xFFFBF4F2), Color(0xFFF6EEF4), Color(0xFFF5C9C0), Color(0xFFE5D2F0), Color(0xFFF7DDBF)];
  if (hour >= 11 && hour < 17) return const [Color(0xFFF7F5FB), Color(0xFFF1EEF8), Color(0xFFD9D0F3), Color(0xFFCFE3F2), Color(0xFFEBD6EE)];
  if (hour >= 17 && hour < 21) return const [Color(0xFFFAF2F4), Color(0xFFF3EAF2), Color(0xFFEBC6DA), Color(0xFFF4D7B8), Color(0xFFD8CBEE)];
  return const [Color(0xFFF2F0F8), Color(0xFFEAE7F3), Color(0xFFCBC6EC), Color(0xFFE0CBE6), Color(0xFFC6D7EA)];
}

class _SkyPainter extends CustomPainter {
  final double phase;
  final bool dark;
  final List<Color> palette;
  _SkyPainter({required this.phase, required this.dark, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [palette[0], palette[1]]).createShader(r));
    final m = max(size.width, size.height);
    void glow(Color c, double cx, double cy, double rad, int a) {
      final center = Offset(cx * size.width, cy * size.height);
      final rr = rad * m;
      canvas.drawCircle(
        center,
        rr,
        Paint()..shader = RadialGradient(colors: [c.withAlpha(a), c.withAlpha(0)]).createShader(Rect.fromCircle(center: center, radius: rr)),
      );
    }

    final a = dark ? 95 : 150;
    glow(palette[2], 0.15 + 0.10 * sin(phase * 1.3), 0.12 + 0.06 * cos(phase), 0.55 + 0.04 * sin(phase * 2), a);
    glow(palette[3], 0.88 + 0.08 * cos(phase * 0.9), 0.40 + 0.10 * sin(phase * 0.7), 0.50 + 0.05 * cos(phase * 1.7), a);
    glow(palette[4], 0.35 + 0.12 * sin(phase * 0.6 + 2), 0.95 + 0.05 * cos(phase * 1.1), 0.60, (a * 0.8).round());
  }

  @override
  bool shouldRepaint(_SkyPainter o) => o.phase != phase || o.dark != dark || o.palette != palette;
}
