import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../core/applog.dart';
import '../core/store.dart';
import '../data/vocab.dart';
import 'common.dart';

/// Picture memory for every word, in three layers:
///  1. a hand-picked symbol (offline, ~2500 words) shown as a 3D illustration
///  2. a unique "word aura": generative art seeded by the word itself, so
///     every word has its own colours and shape (offline, all 3600 words)
///  3. safe illustrations / a filtered Wikipedia photo on request, or the
///     learner's own picture – the strongest memory hook of all.
class WordVisuals {
  static final Map<String, String> _emoji = {};
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await rootBundle.loadString('assets/word_emoji.txt');
      for (final line in raw.split('\n')) {
        final i = line.indexOf('=');
        if (i <= 0) continue;
        _emoji[line.substring(0, i).trim()] = line.substring(i + 1).trim();
      }
    } catch (e) {
      AppLog.w('word emoji: $e');
    }
  }

  static String? emoji(Word w) => _emoji[w.id];
  static bool hasEmoji(Word w) => _emoji.containsKey(w.id);

  /// Deterministic aura colours for a word.
  static List<Color> aura(Word w) {
    final h = _hash(w.id);
    const sets = <List<Color>>[
      [Color(0xFF6E58B8), Color(0xFFC97B9E)],
      [Color(0xFF5A7FBF), Color(0xFF9A6BB4)],
      [Color(0xFF4E9C98), Color(0xFF5A7FBF)],
      [Color(0xFFC9786A), Color(0xFFC46F92)],
      [Color(0xFF7C66C2), Color(0xFF4E9F88)],
      [Color(0xFF9A6BB4), Color(0xFFD9A06E)],
      [Color(0xFF5E4A8E), Color(0xFFC97B9E)],
      [Color(0xFF4E9F88), Color(0xFFD48C88)],
    ];
    return sets[h % sets.length];
  }

  static int _hash(String s) {
    var h = 2166136261;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 16777619) & 0x7FFFFFFF;
    }
    return h;
  }
}

/// A downloaded picture for a word.
class WordImage {
  final File file;
  /// true = real photograph (cover); false = 3D illustration (transparent, contain)
  final bool photo;
  const WordImage(this.file, this.photo);
}

/// Pictures for words, safe by design:
///  * style 0 (default): Microsoft Fluent 3D illustration of the word's symbol
///    (MIT licensed, hand-drawn icon set – contains no photos of people)
///  * style 1: Google Noto illustration of the same symbol
///  * style 2: photo from Wikipedia – only on request ("عکس دیگر"), never for
///    words on the sensitive list and never when the article looks unsuitable
///  * or the learner's own picture.
/// Openverse / random image search is NOT used any more (it returned
/// inappropriate pictures). Everything is cached and then works offline.
class WordPhotos {
  static Directory? _dir;
  static final Map<String, Future<WordImage?>> _inflight = {};
  static final Map<String, WordImage?> _mem = {};
  static int _running = 0;
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);
  static const int styles = 3;

  /// Words that never get a real photo (body, violence, romance, drugs, ...).
  static const _sensitive = <String>{
    'naked', 'nude', 'bare', 'kiss', 'sex', 'sexual', 'romantic', 'romance', 'lover', 'love', 'seduce', 'breast', 'body', 'belly', 'chest',
    'bath', 'shower', 'bed', 'pillow', 'blanket', 'intimate', 'passion', 'lust', 'embrace', 'tempt', 'temptation', 'affair', 'affection', 'bride', 'groom',
    'marry', 'wedding', 'divorce', 'pregnant', 'birth', 'infant', 'gender', 'female', 'male', 'woman', 'man', 'girl', 'boy', 'model', 'pose', 'beauty',
    'beautiful', 'lovely', 'charm', 'attract', 'desire', 'flesh', 'skin', 'hip', 'lip', 'mouth', 'tongue', 'suck', 'lick', 'touch', 'strip', 'undress',
    'rape', 'abuse', 'harass', 'victim', 'corpse', 'dead', 'death', 'die', 'kill', 'murder', 'suicide', 'wound', 'blood', 'bleed', 'skull', 'skeleton',
    'torture', 'execute', 'execution', 'bomb', 'bullet', 'gun', 'weapon', 'sword', 'spear', 'war', 'battle', 'attack', 'violence', 'violent', 'riot',
    'drug', 'tobacco', 'alcohol', 'wine', 'beer', 'drunk', 'devil', 'sin', 'hell', 'evil', 'curse', 'witch', 'horror', 'terror', 'cruel', 'vomit',
    'disgusting', 'toilet', 'flush', 'sweat', 'itch', 'germ', 'disease', 'plague', 'surgery', 'funeral', 'coffin', 'tomb', 'grave', 'cemetery', 'slave',
    'prison', 'jail', 'criminal', 'kidnap', 'gamble', 'bet', 'idiot', 'stupid', 'insult', 'mock', 'shame', 'naughty', 'wicked', 'sneak', 'spoil', 'party',
  };

  /// Words in the article description that make a Wikipedia picture unsuitable.
  static const _badDesc = [
    'sex', 'porn', 'erotic', 'nud', 'naked', 'genital', 'fetish', 'adult', 'drug', 'cannabis', 'alcohol', 'violence', 'murder', 'killing', 'death',
    'torture', 'weapon', 'firearm', 'war ', 'massacre', 'suicide', 'corpse', 'gore', 'brothel', 'prostitut', 'band', 'album', 'song', 'film', 'singer',
    'rapper', 'actress', 'actor', 'model', 'television', 'novel', 'video game', 'magazine', 'wrestler', 'footballer', 'politician',
  ];

  static Future<Directory> _folder() async {
    final d = _dir;
    if (d != null) return d;
    final base = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    final dir = Directory('${base.path}${sep}word_art_v2');
    if (!await dir.exists()) await dir.create(recursive: true);
    // One-time clean-up of version 2.4 (Openverse photos): keep only the learner's own pictures.
    final old = Directory('${base.path}${sep}word_photos');
    if (await old.exists()) {
      try {
        await for (final e in old.list()) {
          final n = e.path.split(sep).last;
          if (e is File && n.endsWith('_mine.img')) await e.copy('${dir.path}$sep$n');
        }
        await old.delete(recursive: true);
      } catch (_) {}
      Store.p.remove('wp_none');
    }
    return _dir = dir;
  }

  static String _safe(String id) => id.replaceAll(RegExp(r'[^a-z0-9]'), '_');

  static Set<String> get _none => (Store.p.getStringList('wa_none') ?? const <String>[]).toSet();
  static void _markNone(String id, bool none) {
    final s = _none;
    none ? s.add(id) : s.remove(id);
    Store.p.setStringList('wa_none', s.toList());
  }

  static int style(Word w) => Store.p.getInt('wa_style_${w.id}') ?? 0;

  /// The learner chose "no picture" for this word.
  static bool hidden(Word w) => _none.contains(w.id);

  static bool photoAllowed(Word w) => !_sensitive.contains(w.id) && !_sensitive.contains(w.id.replaceAll(RegExp(r'(s|es|ed|ing)$'), ''));

  /// Cached picture (or the learner's own one), downloading it if needed.
  static Future<WordImage?> get(Word w, {bool download = true}) {
    if (_mem.containsKey(w.id)) return Future.value(_mem[w.id]);
    return _inflight[w.id] ??= _load(w, download).whenComplete(() => _inflight.remove(w.id));
  }

  static Future<WordImage?> _load(Word w, bool download) async {
    try {
      final dir = await _folder();
      final sep = Platform.pathSeparator;
      final mine = File('${dir.path}$sep${_safe(w.id)}_mine.img');
      if (await mine.exists()) return _mem[w.id] = WordImage(mine, true);
      if (hidden(w)) return _mem[w.id] = null;
      final st = style(w);
      // style 0/1 need a symbol; words without one start at the photo style
      final hasSym = WordVisuals.hasEmoji(w);
      if (!hasSym && st < 2) return _mem[w.id] = null;
      if (st == 2 && !photoAllowed(w)) return _mem[w.id] = null;
      final f = File('${dir.path}$sep${_safe(w.id)}_s$st.img');
      if (await f.exists() && await f.length() > 300) return _mem[w.id] = WordImage(f, st == 2);
      if (!download || !Store.wordPhotos) return null;
      while (_running >= 3) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      _running++;
      try {
        List<int>? bytes;
        if (st == 2) {
          bytes = await _wikiPhoto(w);
        } else {
          for (final url in _symbolUrls(WordVisuals.emoji(w)!, st)) {
            bytes = await _getBytes(url);
            if (bytes != null && bytes.length > 300) break;
            bytes = null;
          }
        }
        if (bytes == null) return _mem[w.id] = null;
        await f.writeAsBytes(bytes, flush: true);
        return _mem[w.id] = WordImage(f, st == 2);
      } finally {
        _running--;
      }
    } catch (e) {
      AppLog.w('word image ${w.id}: $e');
      return null;
    }
  }

  static String _hex(int r) => r.toRadixString(16);

  /// Candidate file names: as written, without FE0F, with FE0F.
  static List<String> _codes(String emoji, String sep) {
    final cps = emoji.runes.toList();
    final full = cps.map(_hex).join(sep);
    final bare = cps.where((c) => c != 0xFE0F).map(_hex).join(sep);
    final out = <String>{full, bare};
    if (!cps.contains(0xFE0F)) {
      out.add([_hex(cps.first), 'fe0f', ...cps.skip(1).map(_hex)].join(sep));
    }
    return out.toList();
  }

  static List<String> _symbolUrls(String emoji, int st) {
    if (st == 1) {
      return [for (final c in _codes(emoji, '_')) 'https://fonts.gstatic.com/s/e/notoemoji/latest/${c.replaceAll('_fe0f', '')}/512.webp'].toSet().toList();
    }
    final out = <String>[];
    for (final c in _codes(emoji, '-')) {
      out.add('https://cdn.jsdelivr.net/npm/@lobehub/fluent-emoji-3d@1.1.0/assets/$c.webp');
    }
    for (final c in _codes(emoji, '-')) {
      out.add('https://registry.npmmirror.com/@lobehub/fluent-emoji-3d/1.1.0/files/assets/$c.webp');
    }
    return out;
  }

  static Future<List<int>?> _wikiPhoto(Word w) async {
    if (!photoAllowed(w)) return null;
    final q = Uri.encodeComponent(w.en.trim());
    final j = await _getJson('https://en.wikipedia.org/api/rest_v1/page/summary/$q');
    if (j is! Map || j['type'] != 'standard') return null;
    final text = '${j['description'] ?? ''} ${j['extract'] ?? ''}'.toLowerCase();
    for (final b in _badDesc) {
      if (text.contains(b)) return null;
    }
    final t = j['thumbnail'];
    if (t is! Map || t['source'] is! String) return null;
    return _getBytes(t['source'] as String);
  }

  static HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 7)
    ..userAgent = 'Shavix/2.5 (English learning app)';

  static Future<Object?> _getJson(String url) async {
    final b = await _getBytes(url);
    if (b == null) return null;
    try {
      return jsonDecode(utf8.decode(b));
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>?> _getBytes(String url) async {
    final c = _client();
    try {
      final req = await c.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 8));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      final out = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 15))) {
        out.addAll(chunk);
        if (out.length > 3 * 1024 * 1024) return null;
      }
      return out;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  static Future<void> _clear(Word w) async {
    _mem.remove(w.id);
    final dir = await _folder();
    final pre = '${_safe(w.id)}_';
    await for (final e in dir.list()) {
      final n = e.path.split(Platform.pathSeparator).last;
      if (e is File && n.startsWith(pre)) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  }

  /// Next picture style for this word (3D → Noto → photo → 3D ...).
  static Future<String> next(Word w) async {
    await _clear(w);
    _markNone(w.id, false);
    var st = style(w);
    for (var k = 0; k < styles; k++) {
      st = (st + 1) % styles;
      if (st == 2 && !photoAllowed(w)) continue;
      if (st < 2 && !WordVisuals.hasEmoji(w)) continue;
      break;
    }
    Store.p.setInt('wa_style_${w.id}', st);
    changed.value++;
    return st == 2 ? 'عکس ویکی‌پدیا' : (st == 1 ? 'تصویر سبک Noto' : 'تصویر سه‌بعدی');
  }

  static Future<void> hide(Word w) async {
    await _clear(w);
    _markNone(w.id, true);
    changed.value++;
  }

  /// The learner's own picture (strongest memory hook).
  static Future<bool> pickMine(Word w) async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      if (picked.isEmpty) return false;
      final bytes = await picked.first.readAsBytes();
      await _clear(w);
      _markNone(w.id, false);
      final dir = await _folder();
      await File('${dir.path}${Platform.pathSeparator}${_safe(w.id)}_mine.img').writeAsBytes(bytes, flush: true);
      changed.value++;
      return true;
    } catch (e) {
      AppLog.w('pick photo: $e');
      return false;
    }
  }
}

/// Picture of a word: aura + emoji, and the real photo when available.
class WordArt extends StatefulWidget {
  final Word word;
  final double size;
  final double? height;
  final double radius;
  final bool photo;
  const WordArt(this.word, {super.key, this.size = 96, this.height, this.radius = 24, this.photo = true});
  @override
  State<WordArt> createState() => _WordArtState();
}

class _WordArtState extends State<WordArt> {
  WordImage? file;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    WordPhotos.changed.addListener(_reload);
    _load();
  }

  @override
  void didUpdateWidget(WordArt old) {
    super.didUpdateWidget(old);
    if (old.word.id != widget.word.id) {
      file = null;
      _load();
    }
  }

  @override
  void dispose() {
    WordPhotos.changed.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    file = null;
    _load();
  }

  Future<void> _load() async {
    if (!widget.photo) return;
    final g = ++_gen;
    final f = await WordPhotos.get(widget.word);
    if (!mounted || g != _gen) return;
    setState(() => file = f);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final cols = WordVisuals.aura(w);
    final e = WordVisuals.emoji(w);
    final h = widget.height ?? widget.size;
    final img = file;
    final big = min(widget.size, h);
    return SizedBox(
      width: widget.size,
      height: h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: _AuraPainter(WordVisuals._hash(w.id), cols)),
          if (img == null)
            Center(
              child: e != null
                  ? Text(e, style: TextStyle(fontSize: big * 0.46))
                  : Text(w.en.characters.first.toUpperCase(),
                      style: TextStyle(color: Colors.white, fontSize: big * 0.46, fontWeight: FontWeight.w900, shadows: const [Shadow(blurRadius: 12, color: Colors.black26)])),
            )
          else if (!img.photo)
            // 3D illustration floating on the aura, with a soft shadow
            Center(
              child: Padding(
                padding: EdgeInsets.all(big * 0.12),
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withAlpha(45), blurRadius: big * 0.18, offset: Offset(0, big * 0.06))]),
                  child: Image.file(img.file, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => Text(e ?? '', style: TextStyle(fontSize: big * 0.46))),
                ),
              ),
            )
          else ...[
            Image.file(img.file, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, cols.last.withAlpha(110)]),
              ),
            ),
            if (e != null && widget.size >= 80)
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(200), borderRadius: BorderRadius.circular(12)),
                  child: Text(e, style: TextStyle(fontSize: widget.size * 0.13)),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

/// Generative "aura": soft orbs and a ring placed by the word's hash.
class _AuraPainter extends CustomPainter {
  final int seed;
  final List<Color> cols;
  _AuraPainter(this.seed, this.cols);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = LinearGradient(colors: cols, begin: Alignment.topRight, end: Alignment.bottomLeft).createShader(r));
    final rnd = Random(seed);
    final m = max(size.width, size.height);
    for (var i = 0; i < 3; i++) {
      final c = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final rad = m * (0.25 + rnd.nextDouble() * 0.35);
      canvas.drawCircle(
          c, rad, Paint()..shader = RadialGradient(colors: [Colors.white.withAlpha(70), Colors.white.withAlpha(0)]).createShader(Rect.fromCircle(center: c, radius: rad)));
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, m * 0.012)
      ..color = Colors.white.withAlpha(45);
    final c = Offset(size.width * (0.2 + rnd.nextDouble() * 0.6), size.height * (0.2 + rnd.nextDouble() * 0.6));
    canvas.drawCircle(c, m * (0.3 + rnd.nextDouble() * 0.2), ring);
    canvas.drawCircle(c, m * (0.12 + rnd.nextDouble() * 0.1), ring);
  }

  @override
  bool shouldRepaint(_AuraPainter o) => o.seed != seed;
}

/// Buttons under a word picture: another photo / my own picture / no photo.
class WordPhotoActions extends StatelessWidget {
  final Word word;
  const WordPhotoActions(this.word, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
        TextButton.icon(
          onPressed: () async {
            if (!Store.wordPhotos) Store.wordPhotos = true;
            final l = await WordPhotos.next(word);
            if (context.mounted) toast(context, 'سبک تصویر: $l');
          },
          icon: const Icon(Icons.image_search_rounded, size: 18),
          label: const Text('تصویر دیگر'),
        ),
        TextButton.icon(
          onPressed: () async {
            final ok = await WordPhotos.pickMine(word);
            if (context.mounted && ok) toast(context, 'تصویر خودت برای «${word.en}» ذخیره شد \uD83E\uDDE0');
          },
          icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
          label: const Text('تصویر خودم'),
        ),
        TextButton.icon(
          onPressed: () => WordPhotos.hide(word),
          icon: const Icon(Icons.hide_image_rounded, size: 18),
          label: const Text('بدون تصویر'),
        ),
      ]);
}
