import 'dart:async';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import 'common.dart';

/// A chat-style voice note bubble with a decorative waveform.
class VoiceBubble extends StatelessWidget {
  final String b64;
  final String id;
  final String label;
  final List<Color> colors;
  const VoiceBubble({super.key, required this.b64, required this.id, this.label = 'پیام صوتی', this.colors = kAurora});

  @override
  Widget build(BuildContext context) {
    final secs = VoiceNotes.approxSeconds(b64);
    final seed = id.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) % 100000);
    return ValueListenableBuilder<String?>(
      valueListenable: VoiceNotes.playing,
      builder: (context, playing, _) {
        final on = playing == id;
        return Pressable(
          onTap: () => VoiceNotes.play(b64, id),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: colors),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(22),
                topRight: Radius.circular(22),
                bottomLeft: Radius.circular(22),
                bottomRight: Radius.circular(6),
              ),
              boxShadow: [BoxShadow(color: colors.first.withAlpha(70), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Row(children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: Colors.white,
                child: Icon(on ? Icons.pause_rounded : Icons.play_arrow_rounded, color: colors.first, size: 28),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    height: 28,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      for (var i = 0; i < 26; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: Duration(milliseconds: 300 + (i % 5) * 60),
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            height: on ? 6.0 + ((seed * (i + 3) * 7) % 22) : 4.0 + ((seed * (i + 1)) % 14),
                            decoration: BoxDecoration(color: Colors.white.withAlpha(on ? 255 : 170), borderRadius: BorderRadius.circular(3)),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 2),
                  Text('$label • ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Tap to record, tap to stop. Shows a timer and a preview bubble.
class VoiceRecorder extends StatefulWidget {
  final void Function(String? b64) onChanged;
  final String hint;
  const VoiceRecorder({super.key, required this.onChanged, this.hint = 'برای ضبط پیام صوتی لمس کن'});
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  bool rec = false;
  int secs = 0;
  Timer? t;
  String? b64;
  final String recId = 'rec_${DateTime.now().microsecondsSinceEpoch}';

  @override
  void dispose() {
    t?.cancel();
    if (rec) VoiceNotes.cancel();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (rec) {
      t?.cancel();
      final r = await VoiceNotes.stop();
      if (!mounted) return;
      setState(() {
        rec = false;
        b64 = r;
      });
      widget.onChanged(r);
      if (r == null) {
        toast(context, VoiceNotes.lastError.isNotEmpty ? VoiceNotes.lastError : 'ضبط انجام نشد. اجازه میکروفون را بررسی کن.');
      }
      return;
    }
    final ok = await VoiceNotes.start();
    if (!mounted) return;
    if (!ok) {
      toast(context, VoiceNotes.lastError.isNotEmpty ? VoiceNotes.lastError : 'دسترسی به میکروفون داده نشد');
      return;
    }
    setState(() {
      rec = true;
      secs = 0;
    });
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => secs++);
      if (secs >= VoiceNotes.maxSeconds) _toggle();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          MicButton(active: rec, onTap: _toggle, size: 54),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              rec
                  ? '● در حال ضبط... ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}  (حداکثر ${VoiceNotes.maxSeconds} ثانیه)'
                  : (b64 == null ? widget.hint : 'ضبط شد ✓ — برای ضبط دوباره لمس کن'),
              style: TextStyle(color: rec ? kBad : null, fontWeight: rec ? FontWeight.bold : null),
            ),
          ),
          if (b64 != null && !rec)
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline_rounded, color: kBad),
              onPressed: () {
                setState(() => b64 = null);
                widget.onChanged(null);
              },
            ),
        ]),
        if (b64 != null && !rec) VoiceBubble(b64: b64!, id: recId, label: 'پیش‌نمایش'),
      ]),
    );
  }
}
