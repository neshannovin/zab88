import 'dart:math';
import 'package:flutter/services.dart' show rootBundle;
import 'content.dart';

class Word {
  final String en;
  final String fa;
  final int book; // 0..5
  final int unit; // 0..
  const Word(this.en, this.fa, this.book, this.unit);
  String get id => en.toLowerCase();
}

class Vocab {
  static const int unitSize = 20;
  static final List<List<Word>> books = [];
  static final Map<String, Word> byId = {};
  static const bookTitles = [
    'کتاب ۱ — پایه (A1)',
    'کتاب ۲ — مقدماتی (A2)',
    'کتاب ۳ — متوسط (B1)',
    'کتاب ۴ — متوسط بالا (B1+)',
    'کتاب ۵ — پیشرفته (B2)',
    'کتاب ۶ — حرفه‌ای (C1)',
  ];

  static Future<void> load() async {
    books.clear();
    byId.clear();
    for (var b = 0; b < 6; b++) {
      final raw = await rootBundle.loadString('assets/fa/b${b + 1}.txt');
      final list = <Word>[];
      for (final line in raw.split('\n')) {
        final t = line.trim();
        final i = t.indexOf('=');
        if (i <= 0) continue;
        final en = t.substring(0, i).trim();
        final fa = t.substring(i + 1).trim();
        final w = Word(en, fa, b, list.length ~/ unitSize);
        list.add(w);
        byId.putIfAbsent(w.id, () => w);
      }
      books.add(list);
    }
  }

  static int unitCount(int b) => (books[b].length / unitSize).ceil();
  static List<Word> unit(int b, int u) {
    final l = books[b];
    final s = u * unitSize;
    return l.sublist(s, min(s + unitSize, l.length));
  }

  static List<Word> get all => books.expand((e) => e).toList();

  static Word random(Random r, {int? book}) {
    final l = book == null ? all : books[book];
    return l[r.nextInt(l.length)];
  }

  /// Persian meanings of random other words (for multiple choice distractors).
  static List<String> distractorsFa(Word w, int n, Random r) {
    final pool = books[w.book];
    final out = <String>{};
    var guard = 0;
    while (out.length < n && guard < 200) {
      guard++;
      final x = pool[r.nextInt(pool.length)];
      if (x.id != w.id && x.fa != w.fa) out.add(x.fa);
    }
    return out.toList();
  }

  static List<String> distractorsEn(Word w, int n, Random r) {
    final pool = books[w.book];
    final out = <String>{};
    var guard = 0;
    while (out.length < n && guard < 200) {
      guard++;
      final x = pool[r.nextInt(pool.length)];
      if (x.id != w.id) out.add(x.en);
    }
    return out.toList();
  }

  /// Dictionary lookup with light English stemming (walked -> walk, cities -> city ...)
  static String? lookup(String token) {
    var t = token.toLowerCase().replaceAll(RegExp(r"[^a-z'\-]"), '');
    if (t.isEmpty) return null;
    if (t.endsWith("'s")) t = t.substring(0, t.length - 2);
    final cands = <String>[t];
    void add(String s) {
      if (s.length > 1) cands.add(s);
    }

    if (t.endsWith('ies')) add('${t.substring(0, t.length - 3)}y');
    if (t.endsWith('ied')) add('${t.substring(0, t.length - 3)}y');
    if (t.endsWith('es')) add(t.substring(0, t.length - 2));
    if (t.endsWith('s')) add(t.substring(0, t.length - 1));
    if (t.endsWith('ed')) {
      add(t.substring(0, t.length - 2));
      add(t.substring(0, t.length - 1));
      if (t.length > 4 && t[t.length - 3] == t[t.length - 4]) add(t.substring(0, t.length - 3));
    }
    if (t.endsWith('ing')) {
      final s = t.substring(0, t.length - 3);
      add(s);
      add('${s}e');
      if (s.length > 2 && s[s.length - 1] == s[s.length - 2]) add(s.substring(0, s.length - 1));
    }
    if (t.endsWith('ly')) add(t.substring(0, t.length - 2));
    if (t.endsWith('er')) add(t.substring(0, t.length - 2));
    if (t.endsWith('est')) add(t.substring(0, t.length - 3));
    for (final c in cands) {
      final g = Content.glossary[c];
      if (g != null) return g;
      final w = byId[c];
      if (w != null) return w.fa;
    }
    return null;
  }

  /// true if [text] contains [word] in any simple inflected form.
  static bool textUses(String text, String word) {
    final w = word.toLowerCase();
    for (final tok in text.toLowerCase().split(RegExp(r"[^a-z'\-]+"))) {
      if (tok.isEmpty) continue;
      if (tok == w) return true;
      if (tok.startsWith(w) && tok.length - w.length <= 3) return true;
      if (w.endsWith('e') && tok.startsWith(w.substring(0, w.length - 1)) && tok.length - w.length <= 3) return true;
      if (w.endsWith('y') && tok.startsWith(w.substring(0, w.length - 1)) && tok.length - w.length <= 3) return true;
    }
    return false;
  }
}
