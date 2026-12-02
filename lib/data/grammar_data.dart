// Grammar mini-lessons written for Persian speakers: each compares with Persian.

class GExample {
  final String en, fa;
  const GExample(this.en, this.fa);
}

class GLesson {
  final String id, title, titleEn, emoji;
  final int level;
  final List<String> points; // Persian explanation bullets
  final List<GExample> examples;
  final String persianTrap; // the typical error of Persian speakers
  final List<List<String>> quiz; // [question, correct, wrong1, wrong2]
  const GLesson(this.id, this.title, this.titleEn, this.emoji, this.level, this.points, this.examples, this.persianTrap, this.quiz);
}

const kGrammar = <GLesson>[
  GLesson('g1', 'فعل to be (am / is / are)', 'The verb "to be"', '🧩', 0, [
    'در فارسی «است» را گاهی حذف می‌کنیم («من خسته»)، اما در انگلیسی فعل to be همیشه لازم است.',
    'I ← am  |  he / she / it ← is  |  you / we / they ← are',
    'منفی: بعد از فعل not می‌آید: She is not (isn\'t) here.',
    'سؤالی: جای فعل و فاعل عوض می‌شود: Are you ready?',
  ], [
    GExample('I am a teacher.', 'من معلم هستم.'),
    GExample('They are at home.', 'آن‌ها خانه هستند.'),
    GExample('Is she your sister?', 'آیا او خواهرت است؟'),
  ], 'خطای رایج: «I tired.» یا «He happy.» ← درستش: I am tired. / He is happy.', [
    ['My parents ___ teachers.', 'are', 'is', 'am'],
    ['___ he your brother?', 'Is', 'Are', 'Am'],
    ['I ___ hungry right now.', 'am', 'is', 'are'],
    ['The weather ___ cold today.', 'is', 'are', 'be'],
    ['We ___ not late.', 'are', 'is', 'am'],
  ]),
  GLesson('g2', 'حال ساده و s سوم شخص', 'Present Simple', '⏰', 0, [
    'برای عادت‌ها، حقایق و کارهای تکراری: I drink tea every day.',
    'برای he / she / it به فعل s یا es اضافه کن: She works, He watches.',
    'منفی و سؤالی با do / does؛ بعد از does فعل دیگر s نمی‌گیرد: Does she work?',
    'در فارسی شناسه فعل («می‌روَد») این نقش را دارد؛ s انگلیسی همان «ـَد» است!',
  ], [
    GExample('He lives in Shiraz.', 'او در شیراز زندگی می‌کند.'),
    GExample('I don\'t like coffee.', 'من قهوه دوست ندارم.'),
    GExample('Does your mother cook?', 'آیا مادرت آشپزی می‌کند؟'),
  ], 'خطای رایج: «He go to school.» یا «Does she works?»', [
    ['She ___ to work by bus.', 'goes', 'go', 'going'],
    ['___ your father speak English?', 'Does', 'Do', 'Is'],
    ['They ___ in Tabriz.', 'live', 'lives', 'living'],
    ['He doesn\'t ___ meat.', 'eat', 'eats', 'ate'],
    ['Water ___ at 100 degrees.', 'boils', 'boil', 'is boil'],
  ]),
  GLesson('g3', 'حروف تعریف a / an / the', 'Articles', '🔤', 0, [
    'فارسی حرف تعریف ندارد و برای همین این مبحث برای ما سخت است.',
    'a / an برای اسم مفرد قابل شمارش که برای اولین بار گفته می‌شود: a book, an apple (قبل از صدای مصوت an).',
    'the برای چیزی که معلوم و مشخص است: the book on the table.',
    'برای مفاهیم کلی و جمع کلی، حرف تعریف نمی‌آید: Life is short. Dogs are friendly.',
  ], [
    GExample('I saw a cat. The cat was black.', 'یک گربه دیدم. آن گربه سیاه بود.'),
    GExample('She is an engineer.', 'او مهندس است.'),
    GExample('Music makes me happy.', 'موسیقی خوشحالم می‌کند.'),
  ], 'خطای رایج: «I am student.» یا «The life is beautiful.»', [
    ['I have ___ idea!', 'an', 'a', 'the'],
    ['She bought ___ new car yesterday.', 'a', 'an', '(nothing)'],
    ['___ sun rises in the east.', 'The', 'A', '(nothing)'],
    ['He is ___ honest man.', 'an', 'a', 'the'],
    ['I love ___ music.', '(nothing)', 'the', 'a'],
  ]),
  GLesson('g4', 'in / on / at', 'Prepositions of time & place', '📍', 1, [
    'at برای نقطه و ساعت: at 7 o\'clock, at the door, at night.',
    'on برای روز و تاریخ و سطح: on Monday, on May 5th, on the table.',
    'in برای ماه، سال، فصل و فضای بسته: in July, in 2025, in winter, in the room.',
    'در فارسی همه این‌ها «در» است؛ پس باید الگوها را حفظ کنی.',
  ], [
    GExample('The class starts at 6 pm on Saturday.', 'کلاس شنبه ساعت ۶ عصر شروع می‌شود.'),
    GExample('I was born in 2005.', 'من در سال ۲۰۰۵ به دنیا آمدم.'),
    GExample('Your keys are on the table.', 'کلیدهایت روی میز است.'),
  ], 'خطای رایج: «in Monday» یا «at 2010»', [
    ['See you ___ Friday!', 'on', 'in', 'at'],
    ['The movie starts ___ 8:30.', 'at', 'on', 'in'],
    ['We go skiing ___ winter.', 'in', 'on', 'at'],
    ['He is waiting ___ the bus stop.', 'at', 'in', 'on'],
    ['My birthday is ___ March 21st.', 'on', 'in', 'at'],
  ]),
  GLesson('g5', 'گذشته ساده', 'Past Simple', '⏪', 1, [
    'برای کاری که در زمان مشخصی در گذشته تمام شده: I visited Isfahan last year.',
    'فعل‌های باقاعده ed می‌گیرند؛ بی‌قاعده‌ها را باید حفظ کرد: go → went, see → saw.',
    'منفی و سؤالی با did، و بعد از did فعل ساده می‌آید: Did you go? / I didn\'t go.',
  ], [
    GExample('We watched a film last night.', 'دیشب یک فیلم دیدیم.'),
    GExample('She didn\'t call me.', 'او به من زنگ نزد.'),
    GExample('Did you see Ali yesterday?', 'دیروز علی را دیدی؟'),
  ], 'خطای رایج: «I didn\'t went» یا «Did you saw?»', [
    ['Yesterday I ___ my grandmother.', 'visited', 'visit', 'visiting'],
    ['She ___ to Mashhad last week.', 'went', 'goes', 'go'],
    ['Did you ___ the news?', 'hear', 'heard', 'hears'],
    ['They didn\'t ___ the answer.', 'know', 'knew', 'knows'],
    ['I ___ a strange noise last night.', 'heard', 'hear', 'have hear'],
  ]),
  GLesson('g6', 'حال کامل', 'Present Perfect', '🔗', 2, [
    'have / has + اسم مفعول (p.p.): I have finished.',
    'برای تجربه‌ها (بدون زمان مشخص): Have you ever been to Kish?',
    'برای کاری که از گذشته شروع شده و هنوز ادامه دارد، با for و since.',
    'فارسی‌زبان‌ها اینجا اغلب حال ساده می‌گویند («دو سال است اینجا زندگی می‌کنم» ← I have lived here for two years).',
  ], [
    GExample('I have lived here for ten years.', 'ده سال است که اینجا زندگی می‌کنم.'),
    GExample('She has never seen snow.', 'او هرگز برف ندیده است.'),
    GExample('Have you finished your homework?', 'تکالیفت را تمام کرده‌ای؟'),
  ], 'خطای رایج: «I live here since 2015.» ← I have lived here since 2015.', [
    ['I ___ this book three times.', 'have read', 'read', 'has read'],
    ['She has worked here ___ 2019.', 'since', 'for', 'from'],
    ['Have you ever ___ sushi?', 'eaten', 'ate', 'eat'],
    ['We have known each other ___ five years.', 'for', 'since', 'during'],
    ['He ___ just arrived.', 'has', 'have', 'is'],
  ]),
  GLesson('g7', 'مقایسه صفات', 'Comparatives & Superlatives', '📊', 1, [
    'صفت کوتاه: er / est ← tall, taller, the tallest.',
    'صفت بلند: more / the most ← beautiful, more beautiful, the most beautiful.',
    'بی‌قاعده: good → better → the best  |  bad → worse → the worst.',
    'هیچ‌وقت more و er را با هم نیاور: more taller ✗',
  ], [
    GExample('Tehran is bigger than Rasht.', 'تهران از رشت بزرگ‌تر است.'),
    GExample('This is the most interesting book.', 'این جالب‌ترین کتاب است.'),
    GExample('Her English is better than mine.', 'انگلیسی او از من بهتر است.'),
  ], 'خطای رایج: «more better» یا «the most tallest»', [
    ['Ali is ___ than Reza.', 'taller', 'more tall', 'tallest'],
    ['This is the ___ day of my life.', 'best', 'goodest', 'better'],
    ['Math is ___ than history for me.', 'more difficult', 'difficulter', 'most difficult'],
    ['Today is ___ than yesterday.', 'worse', 'badder', 'more bad'],
    ['It\'s the ___ city in Iran.', 'largest', 'larger', 'most large'],
  ]),
  GLesson('g8', 'جملات شرطی', 'Conditionals', '🔀', 3, [
    'نوع ۱ (احتمال واقعی): If + حال ساده، will + فعل ← If it rains, I will stay home.',
    'نوع ۲ (خیالی در حال): If + گذشته ساده، would + فعل ← If I had money, I would travel.',
    'نوع ۳ (خیالی در گذشته): If + had p.p.، would have p.p. ← If I had studied, I would have passed.',
    'بعد از if در نوع ۱ هرگز will نیاور.',
  ], [
    GExample('If you heat ice, it melts.', 'اگر یخ را گرم کنی، ذوب می‌شود.'),
    GExample('If I were you, I would apologize.', 'اگر جای تو بودم، عذرخواهی می‌کردم.'),
    GExample('If she had called, I would have come.', 'اگر زنگ زده بود، می‌آمدم.'),
  ], 'خطای رایج: «If it will rain, ...»', [
    ['If it ___ tomorrow, we will cancel the trip.', 'rains', 'will rain', 'rained'],
    ['If I ___ rich, I would buy a house.', 'were', 'am', 'will be'],
    ['If he had left earlier, he ___ the train.', 'would have caught', 'would catch', 'will catch'],
    ['I would help you if I ___ time.', 'had', 'have', 'will have'],
    ['If you mix red and blue, you ___ purple.', 'get', 'got', 'would got'],
  ]),
  GLesson('g9', 'مجهول', 'The Passive', '🔄', 3, [
    'be + اسم مفعول: The letter was written by Sara.',
    'وقتی انجام‌دهنده مهم یا معلوم نیست، از مجهول استفاده می‌کنیم.',
    'زمان جمله را با فعل be نشان بده: is made / was made / has been made / will be made.',
  ], [
    GExample('Persian carpets are sold all over the world.', 'فرش ایرانی در سراسر جهان فروخته می‌شود.'),
    GExample('The bridge was built in 1602.', 'پل در سال ۱۶۰۲ ساخته شد.'),
    GExample('The results will be announced tomorrow.', 'نتایج فردا اعلام می‌شود.'),
  ], 'خطای رایج: «The book was wrote» ← was written', [
    ['This house ___ in 1990.', 'was built', 'built', 'is build'],
    ['English ___ in many countries.', 'is spoken', 'speaks', 'is speak'],
    ['The thief ___ by the police yesterday.', 'was caught', 'caught', 'is caught'],
    ['The work ___ finished by Friday.', 'will be', 'will', 'is be'],
    ['My phone has ___ stolen!', 'been', 'be', 'being'],
  ]),
  GLesson('g10', 'نقل قول غیرمستقیم', 'Reported Speech', '💬', 4, [
    'زمان فعل یک قدم به عقب می‌رود: "I am tired" ← She said (that) she was tired.',
    'say بدون مفعول شخصی؛ tell با مفعول: He told me / He said (to me).',
    'سؤال در نقل قول ترتیب خبری دارد: She asked where I lived. (نه where did I live)',
  ], [
    GExample('He said that he was busy.', 'گفت که سرش شلوغ است.'),
    GExample('She told me she would come.', 'به من گفت که می‌آید.'),
    GExample('They asked if I could help.', 'پرسیدند که آیا می‌توانم کمک کنم.'),
  ], 'خطای رایج: «He said me...» یا «She asked where did I go»', [
    ['She ___ me that she was leaving.', 'told', 'said', 'spoke'],
    ['He said he ___ tired.', 'was', 'is being', 'were'],
    ['They asked me where ___.', 'I worked', 'did I work', 'do I work'],
    ['"I will call you." ← She said she ___ call me.', 'would', 'will', 'shall'],
    ['He asked ___ I liked the film.', 'if', 'that', 'what if'],
  ]),
];
