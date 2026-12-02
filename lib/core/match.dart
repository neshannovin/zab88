import 'dart:math';

/// Text normalisation, fuzzy matching and word alignment used to grade
/// dictation, translation and pronunciation.
class TextMatch {
  static const _contractions = {
    "i'm": 'i am',
    "you're": 'you are',
    "he's": 'he is',
    "she's": 'she is',
    "it's": 'it is',
    "we're": 'we are',
    "they're": 'they are',
    "i've": 'i have',
    "you've": 'you have',
    "we've": 'we have',
    "they've": 'they have',
    "i'll": 'i will',
    "you'll": 'you will',
    "he'll": 'he will',
    "she'll": 'she will',
    "we'll": 'we will',
    "they'll": 'they will',
    "i'd": 'i would',
    "don't": 'do not',
    "doesn't": 'does not',
    "didn't": 'did not',
    "isn't": 'is not',
    "aren't": 'are not',
    "wasn't": 'was not',
    "weren't": 'were not',
    "can't": 'cannot',
    "won't": 'will not',
    "haven't": 'have not',
    "hasn't": 'has not',
    "couldn't": 'could not',
    "shouldn't": 'should not',
    "wouldn't": 'would not',
    "let's": 'let us',
    "that's": 'that is',
    "there's": 'there is',
    "what's": 'what is',
    "where's": 'where is',
    'ok': 'okay',
  };
  static const _numbers = {
    'zero': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4', 'five': '5',
    'six': '6', 'seven': '7', 'eight': '8', 'nine': '9', 'ten': '10',
  };

  static String normalize(String s) {
    var t = s.toLowerCase().replaceAll('’', "'").replaceAll('‘', "'");
    t = t.replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ');
    final out = <String>[];
    for (final w in t.split(RegExp(r'\s+'))) {
      if (w.isEmpty) continue;
      final c = _contractions[w];
      if (c != null) {
        out.addAll(c.split(' '));
      } else {
        out.add(_numbers[w] ?? w);
      }
    }
    return out.join(' ');
  }

  static List<String> words(String s) => normalize(s).split(' ').where((e) => e.isNotEmpty).toList();

  static int levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  /// 0..1 similarity of two strings on character level after normalisation.
  static double similarity(String a, String b) {
    final x = normalize(a), y = normalize(b);
    if (x.isEmpty && y.isEmpty) return 1;
    final d = levenshtein(x, y);
    return 1 - d / max(x.length, y.length);
  }

  /// Best similarity of [input] against any accepted answer.
  static double best(String input, List<String> accepted) {
    var b = 0.0;
    for (final a in accepted) {
      b = max(b, similarity(input, a));
    }
    return b;
  }

  static bool close(String a, String b) => a == b || (a.length > 3 && levenshtein(a, b) <= 1);

  /// For every word of [target] returns whether it was found (in order) in [heard].
  static List<bool> align(String target, String heard) {
    final t = words(target), h = words(heard);
    final n = t.length, m = h.length;
    final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        dp[i][j] = close(t[i], h[j]) ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1]);
      }
    }
    final res = List<bool>.filled(n, false);
    var i = 0, j = 0;
    while (i < n && j < m) {
      if (close(t[i], h[j])) {
        res[i] = true;
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return res;
  }

  static double alignScore(String target, String heard) {
    final a = align(target, heard);
    if (a.isEmpty) return 0;
    return a.where((e) => e).length / a.length;
  }
}
