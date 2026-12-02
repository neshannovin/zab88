// Data types for Shavix learning content.

class StoryLine {
  final String en, fa;
  final String yn; // yes-question that contains [key] verbatim
  final String key; // correct element
  final String alt; // false alternative (for the "no" and "either/or" questions)
  final String wh; // wh-question whose answer is [key]
  final String x; // extra distractor for the wh-question
  const StoryLine(this.en, this.fa,
      {required this.yn, required this.key, required this.alt, required this.wh, required this.x});
}

class Mcq {
  final String q;
  final List<String> o; // first option is the correct one (shuffled at runtime)
  const Mcq(this.q, this.o);
}

class Story {
  final String id, title, titleFa;
  final int level;
  final List<List<String>> words; // [english, persian, gesture/memory tip]
  final List<StoryLine> lines;
  final List<Mcq> quiz;
  final List<String> retell; // keywords expected in a retelling
  const Story(this.id, this.title, this.titleFa, this.level, this.words, this.lines, this.quiz, this.retell);
  String get text => lines.map((l) => l.en).join(' ');
}

class Trap {
  final String right, wrong, wrong2, ex;
  const Trap(this.right, this.wrong, this.wrong2, this.ex);
}

class Translation {
  final String fa;
  final List<String> en;
  final int level;
  const Translation(this.fa, this.en, this.level);
}

class PairSet {
  final String id, title, tip;
  final List<List<String>> pairs;
  const PairSet(this.id, this.title, this.tip, this.pairs);
}

class SpeakItem {
  final String en, fa;
  final String? partner, partnerFa;
  const SpeakItem(this.en, this.fa, {this.partner, this.partnerFa});
}

class Roleplay {
  final String title, titleFa, scene;
  final List<SpeakItem> turns;
  const Roleplay(this.title, this.titleFa, this.scene, this.turns);
}
