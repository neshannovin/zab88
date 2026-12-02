// Shavix original learning content, written for Persian-speaking learners.
import 'types.dart';
import 'stories.dart';
export 'types.dart';

class Content {
  static const List<Story> stories = kStories;

  // Small glossary for frequent words used in stories (base forms).
  static const glossary = <String, String>{
    'the': '(حرف تعریف معین)', 'a': 'یک', 'an': 'یک', 'is': 'است', 'are': 'هستند', 'was': 'بود', 'were': 'بودند', 'be': 'بودن',
    'and': 'و', 'but': 'اما', 'or': 'یا', 'so': 'پس', 'because': 'چون', 'of': 'ـِ، از', 'in': 'در', 'on': 'روی', 'at': 'در، سرِ',
    'to': 'به', 'for': 'برای', 'with': 'با', 'from': 'از', 'by': 'توسط', 'near': 'نزدیک', 'up': 'بالا', 'down': 'پایین',
    'there': 'آنجا', 'this': 'این', 'that': 'آن، که', 'it': 'آن', 'he': 'او (مرد)', 'she': 'او (زن)', 'they': 'آن‌ها', 'we': 'ما',
    'i': 'من', 'you': 'تو، شما', 'him': 'او را (مرد)', 'her': 'او را، ـش (زن)', 'his': 'ـش (مرد)', 'their': 'ـشان', 'them': 'آن‌ها را',
    'my': 'ـم', 'your': 'ـت', 'not': 'نه', 'no': 'نه', 'yes': 'بله', 'very': 'خیلی', 'just': 'فقط', 'only': 'فقط', 'now': 'حالا',
    'one': 'یک', 'two': 'دو', 'three': 'سه', 'five': 'پنج', 'ten': 'ده', 'twelve': 'دوازده', 'thirty': 'سی', 'forty': 'چهل',
    'small': 'کوچک', 'big': 'بزرگ', 'cat': 'گربه', 'dog': 'سگ', 'name': 'اسم', 'day': 'روز', 'want': 'خواستن', 'run': 'دویدن',
    'tree': 'درخت', 'make': 'ساختن، درست کردن', 'like': 'مثل؛ دوست داشتن', 'lion': 'شیر', 'every': 'هر', 'student': 'دانش‌آموز',
    'love': 'دوست داشتن', 'school': 'مدرسه', 'friend': 'دوست', 'drink': 'نوشیدنی، نوشیدن', 'glass': 'لیوان', 'teacher': 'معلم',
    'come': 'آمدن', 'start': 'شروع کردن', 'say': 'گفتن', 'said': 'گفت', 'good': 'خوب', 'please': 'لطفاً', 'long': 'طولانی، دراز',
    'ago': 'پیش', 'girl': 'دختر', 'named': 'به نام', 'live': 'زندگی کردن', 'people': 'مردم', 'climb': 'بالا رفتن', 'old': 'قدیمی، پیر',
    'wall': 'دیوار', 'night': 'شب', 'find': 'پیدا کردن', 'found': 'پیدا کرد', 'read': 'خواندن', 'book': 'کتاب', 'lonely': 'تنها، دلتنگ',
    'decide': 'تصمیم گرفتن', 'become': 'شدن', 'became': 'شد', 'friday': 'جمعه', 'first': 'اول', 'told': 'گفت (به کسی)',
    'keep': 'نگه داشتن', 'finish': 'تمام کردن', 'road': 'جاده', 'hot': 'گرم', 'after': 'بعد از', 'kilometer': 'کیلومتر',
    'man': 'مرد', 'gave': 'داد', 'give': 'دادن', 'water': 'آب', 'smile': 'لبخند', 'new': 'جدید', 'best': 'بهترین', 'life': 'زندگی',
    'cold': 'سرد', 'work': 'کار کردن', 'few': 'چند، کم', 'winter': 'زمستان', 'hear': 'شنیدن', 'heard': 'شنید', 'child': 'بچه',
    'cry': 'گریه کردن', 'roof': 'پشت‌بام', 'boy': 'پسر', 'could': 'می‌توانست', 'quick': 'سریع', 'ladder': 'نردبان', 'father': 'پدر',
    'wealthy': 'ثروتمند', 'help': 'کمک کردن', 'open': 'باز کردن', 'shop': 'مغازه', 'business': 'کسب‌وکار',
    'began': 'شروع کرد', 'family': 'خانواده', 'tea': 'چای', 'leaves': 'برگ‌ها', 'bitter': 'تلخ', 'sent': 'فرستاد', 'sample': 'نمونه',
    'stop': 'متوقف کردن', 'use': 'استفاده کردن', 'today': 'امروز', 'sold': 'فروخته شد', 'all': 'همه', 'over': 'سراسر، بالای',
    'year': 'سال', 'garden': 'باغ', 'teenager': 'نوجوان', 'study': 'مطالعه کردن', 'way': 'راه', 'morning': 'صبح', 'fog': 'مه',
    'net': 'تور', 'liter': 'لیتر', 'elder': 'بزرگ‌تر', 'impossible': 'غیرممکن', 'idea': 'ایده', 'region': 'منطقه', 'country': 'کشور',
    'young': 'جوان', 'map': 'نقشه', 'wrong': 'اشتباه', 'almost': 'تقریباً', 'degree': 'درجه', 'sailor': 'ملوان', 'stay': 'ماندن',
    'watch': 'تماشا کردن', 'star': 'ستاره', 'seabird': 'پرنده دریایی', 'show': 'نشان دادن', 'direction': 'جهت', 'home': 'خانه',
    'qanat': 'قنات', 'organic': 'ارگانیک', 'pesticide': 'آفت‌کش', 'spring': 'بهار', 'grew': 'شد، رشد کرد',
    'went': 'رفت', 'go': 'رفتن', 'had': 'داشت', 'have': 'داشتن', 'has': 'دارد', 'do': 'انجام دادن', 'does': '(فعل کمکی)', 'did': '(گذشته do)',
    'can': 'توانستن', 'will': '(نشانه آینده)', 'would': '(نشانه شرطی)', 'should': 'باید', 'must': 'باید', 'how': 'چگونه', 'what': 'چه',
    'where': 'کجا', 'when': 'کی، وقتی', 'who': 'چه کسی', 'why': 'چرا', 'which': 'کدام', 'much': 'زیاد', 'many': 'زیاد (شمارش‌پذیر)',
    'some': 'مقداری', 'stars': 'ستاره‌ها', 'crew': 'خدمه', 'land': 'خشکی',
  };

  // ------------------------------------------------------------------
  // Accent Doctor — the sounds Persian speakers find hardest
  // ------------------------------------------------------------------
  static const pairSets = <PairSet>[
    PairSet('wv', 'W یا V', 'در فارسی صدای /w/ نداریم و اغلب آن را «و» (/v/) می‌گوییم. برای W لب‌ها را مثل گفتن «او» گرد کن و دندان به لب نخورد؛ برای V دندان بالا لب پایین را لمس می‌کند.', [
      ['wine', 'vine'], ['west', 'vest'], ['wet', 'vet'], ['while', 'vile'], ['wary', 'vary'], ['worse', 'verse'], ['wail', 'veil'], ['went', 'vent'],
    ]),
    PairSet('th1', 'TH بی‌صدا /θ/', 'نوک زبان را کمی بین دندان‌ها بگذار و فوت کن. ایرانی‌ها معمولاً آن را «س» یا «ت» می‌گویند.', [
      ['think', 'sink'], ['thank', 'tank'], ['three', 'tree'], ['thin', 'tin'], ['path', 'pass'], ['both', 'boat'], ['thought', 'taught'], ['mouth', 'mouse'],
    ]),
    PairSet('th2', 'TH باصدا /ð/', 'همان حالت زبان بین دندان‌ها، اما با لرزش تارهای صوتی. آن را «د» یا «ز» نگو.', [
      ['they', 'day'], ['then', 'den'], ['though', 'dough'], ['breathe', 'breeze'], ['those', 'doze'], ['there', 'dare'], ['clothe', 'close'], ['bathe', 'bays'],
    ]),
    PairSet('ii', 'i کوتاه یا ee بلند', 'در فارسی کوتاه و بلندی «ای» معنا را عوض نمی‌کند، اما در انگلیسی می‌کند! /ɪ/ کوتاه و شل و نزدیک به «اِ» است؛ /iː/ بلند و کشیده با لبخند.', [
      ['ship', 'sheep'], ['live', 'leave'], ['sit', 'seat'], ['fill', 'feel'], ['bit', 'beat'], ['still', 'steal'], ['hit', 'heat'], ['chip', 'cheap'],
    ]),
    PairSet('uu', 'u کوتاه یا oo بلند', '/ʊ/ کوتاه و شل است (full)، /uː/ بلند و با لب‌های گرد (fool).', [
      ['full', 'fool'], ['pull', 'pool'], ['look', 'Luke'], ['could', 'cooed'], ['should', 'shooed'], ['foot', 'food'],
    ]),
    PairSet('ae', 'æ یا e', '/æ/ (bad) دهان بازتر از «اَ» فارسی و کمی به سمت «اِ»؛ /e/ (bed) همان «اِ» فارسی است.', [
      ['bad', 'bed'], ['man', 'men'], ['sat', 'set'], ['pan', 'pen'], ['had', 'head'], ['sad', 'said'], ['and', 'end'], ['bat', 'bet'],
    ]),
  ];

  static const clusterTip =
      'در فارسی هیچ کلمه‌ای با دو صامت شروع نمی‌شود؛ برای همین ناخودآگاه می‌گوییم «اِسکول» یا «اِستاپ». شروع کلمه را مستقیم با «س» بگو و هیچ مصوتی قبل یا بین صامت‌ها اضافه نکن.';
  static const clusters = [
    'school', 'street', 'sport', 'stop', 'speak', 'student', 'small', 'snow', 'star', 'study',
    'spring', 'strong', 'screen', 'splash', 'smile', 'snake', 'sleep', 'story', 'space', 'spray',
  ];

  /// [syllables separated by '-', stressed index]
  static const stress = <List<String>>[
    ['pho-to-graph', '0'], ['pho-to-gra-phy', '1'], ['ba-na-na', '1'], ['ho-tel', '1'], ['com-pu-ter', '1'],
    ['in-te-rest-ing', '0'], ['im-por-tant', '1'], ['com-for-ta-ble', '0'], ['ve-ge-ta-ble', '0'], ['de-ve-lop', '1'],
    ['en-gi-neer', '2'], ['Ja-pa-nese', '2'], ['e-co-no-my', '1'], ['e-co-no-mic', '2'], ['cho-co-late', '0'],
    ['ad-vice', '1'], ['ca-len-dar', '0'], ['po-lice', '1'], ['ho-ri-zon', '1'], ['fa-mi-ly', '0'],
  ];

  /// [verb, index of ending: 0=/t/ 1=/d/ 2=/ɪd/]
  static const edEndings = <List<String>>[
    ['walked', '0'], ['played', '1'], ['wanted', '2'], ['needed', '2'], ['laughed', '0'], ['cleaned', '1'], ['stopped', '0'],
    ['decided', '2'], ['watched', '0'], ['opened', '1'], ['finished', '0'], ['started', '2'], ['lived', '1'], ['kissed', '0'],
    ['called', '1'], ['visited', '2'], ['helped', '0'], ['rained', '1'], ['ended', '2'], ['washed', '0'],
  ];

  /// [word, silent letter]
  static const silent = <List<String>>[
    ['knife', 'k'], ['write', 'w'], ['island', 's'], ['hour', 'h'], ['listen', 't'], ['Wednesday', 'd'], ['doubt', 'b'],
    ['comb', 'b'], ['castle', 't'], ['honest', 'h'], ['knee', 'k'], ['wrong', 'w'], ['salmon', 'l'], ['half', 'l'],
    ['climb', 'b'], ['answer', 'w'], ['knowledge', 'k'], ['muscle', 'c'], ['receipt', 'p'], ['guitar', 'u'],
  ];

  // ------------------------------------------------------------------
  // "Finglish Trap" — typical errors caused by translating from Persian
  // ------------------------------------------------------------------
  static const traps = <Trap>[
    Trap('I agree with you.', 'I am agree with you.', 'I agreed to you.', '«agree» خودش فعل است و «am» نمی‌خواهد (ترجمه کلمه‌به‌کلمه «من موافق هستم»).'),
    Trap('He told me the truth.', 'He said me the truth.', 'He told to me the truth.', 'بعد از say مفعول شخصی نمی‌آید: say something / tell someone something.'),
    Trap("I called my sister, but she didn't answer.", "I called my sister, but he didn't answer.", "I called my sister, but it didn't answer.", '«او» در فارسی جنسیت ندارد؛ در انگلیسی برای زن she و برای مرد he.'),
    Trap('I am twenty years old.', 'I have twenty years old.', 'I have twenty years.', 'سن را با فعل be می‌گوییم نه have.'),
    Trap('Please explain this to me.', 'Please explain me this.', 'Please explain me about this.', 'explain مفعول شخصی مستقیم نمی‌گیرد: explain something to someone.'),
    Trap('We discussed the problem.', 'We discussed about the problem.', 'We discussed on the problem.', 'discuss حرف اضافه about نمی‌خواهد.'),
    Trap('She married a doctor.', 'She married with a doctor.', 'She married to a doctor.', 'marry someone (بدون with). اما: get married to someone.'),
    Trap('I have lived in Tehran for five years.', 'I am living in Tehran since five years.', 'I live in Tehran from five years.', 'برای کاری که از گذشته تا حالا ادامه دارد: حال کامل + for/since.'),
    Trap('Do you have any information?', 'Do you have any informations?', 'Do you have an information?', 'information غیرقابل شمارش است و s جمع نمی‌گیرد.'),
    Trap('I go to work by car.', 'I go to work with car.', 'I go to work with the car by.', 'وسیله نقلیه با by: by car, by bus.'),
    Trap('She is taller than me.', 'She is more taller than me.', 'She is tallest than me.', 'صفت کوتاه با -er؛ more اضافه نکن.'),
    Trap('Yesterday I went to the park.', 'Yesterday I go to the park.', 'Yesterday I goed to the park.', 'گذشته go می‌شود went.'),
    Trap('I am a student.', 'I am student.', 'I student.', 'قبل از اسم مفرد قابل شمارش a/an لازم است.'),
    Trap('Life is beautiful.', 'The life is beautiful.', 'A life is beautiful.', 'برای مفاهیم کلی the نمی‌آوریم.'),
    Trap("I didn't go to the party.", "I didn't went to the party.", 'I not went to the party.', "بعد از did/didn't فعل ساده می‌آید."),
    Trap("He doesn't like tea.", "He don't like tea.", 'He not like tea.', "برای he/she/it از doesn't استفاده کن."),
    Trap("I'm bored in this class.", "I'm boring in this class.", "I'm bore in this class.", 'bored یعنی «حوصله‌ام سر رفته»؛ boring یعنی «خسته‌کننده» (خود کلاس).'),
    Trap('Please turn on the light.', 'Please open the light.', 'Please make on the light.', '«چراغ را باز کن» ترجمه مستقیم است؛ درستش turn on است.'),
    Trap('Turn off the TV, please.', 'Close the TV, please.', 'Shut the TV, please.', 'دستگاه‌ها را turn off می‌کنیم نه close.'),
    Trap('She taught me English.', 'She learned me English.', 'She learned English me.', 'learn یعنی یاد گرفتن و teach یعنی یاد دادن.'),
    Trap('Can you take a photo of me?', 'Can you take a photo from me?', 'Can you get a photo from me?', '«عکس از من» = a photo of me.'),
    Trap("I'm waiting for you.", "I'm waiting you.", "I'm waiting to you.", 'wait همیشه با for می‌آید.'),
    Trap('Where do you live?', 'Where you live?', 'Where you are live?', 'در سؤال، فعل کمکی do/does لازم است.'),
    Trap('I can swim.', 'I can to swim.', 'I can swimming.', 'بعد از can فعل ساده بدون to می‌آید.'),
    Trap("I'll call you when I arrive.", "I'll call you when I will arrive.", 'I call you when I will arrive.', 'بعد از when برای آینده، حال ساده می‌آید.'),
    Trap('I missed the bus.', 'I lost the bus.', 'I lost my bus.', '«اتوبوس را از دست دادم» = miss. فعل lose یعنی گم کردن.'),
    Trap("Let's go shopping.", "Let's go to shopping.", "Let's go for shopping.", 'go + -ing بدون to: go shopping, go swimming.'),
    Trap("Sorry I'm late.", "Excuse me, I'm late.", "Pardon, I'm late.", 'برای عذرخواهی بعد از اشتباه sorry؛ excuse me برای جلب توجه است.'),
    Trap('It depends on you.', 'It depends to you.', 'It is depend on you.', 'depend همیشه با on می‌آید.'),
    Trap('He suggested that we leave early.', 'He suggested us to leave early.', 'He suggested to us leave early.', 'suggest با الگوی «مفعول + to» نمی‌آید؛ suggest that ... یا suggest leaving.'),
  ];

  // ------------------------------------------------------------------
  // Persian -> English translation (writing)
  // ------------------------------------------------------------------
  static const translations = <Translation>[
    Translation('من هر روز صبح قهوه می‌نوشم.', ['I drink coffee every morning.'], 0),
    Translation('اسم شما چیست؟', ['What is your name?'], 0),
    Translation('من از سگ‌ها می‌ترسم.', ['I am afraid of dogs.', 'I am scared of dogs.'], 0),
    Translation('کتابخانه کجاست؟', ['Where is the library?'], 0),
    Translation('من با تو موافقم.', ['I agree with you.'], 0),
    Translation('او خیلی باهوش است.', ['She is very clever.', 'He is very clever.', 'She is very smart.', 'He is very smart.'], 0),
    Translation('منتظرت هستم.', ['I am waiting for you.'], 0),
    Translation('هوا امروز خیلی سرد است.', ['It is very cold today.', 'The weather is very cold today.'], 0),
    Translation('دیروز باران آمد.', ['It rained yesterday.', 'Yesterday it rained.'], 1),
    Translation('لطفاً چراغ را روشن کن.', ['Please turn on the light.', 'Please turn the light on.'], 1),
    Translation('قیمت این چند است؟', ['How much is this?', 'How much does this cost?'], 1),
    Translation('من بیست سال دارم.', ['I am twenty years old.', 'I am 20 years old.'], 1),
    Translation('اتوبوس را از دست دادم.', ['I missed the bus.'], 1),
    Translation('می‌توانی به من کمک کنی؟', ['Can you help me?', 'Could you help me?'], 1),
    Translation('بیا برویم خرید.', ["Let's go shopping."], 1),
    Translation('ما فردا به پارک می‌رویم.', ['We are going to the park tomorrow.', 'We will go to the park tomorrow.'], 1),
    Translation('او سعی کرد پنجره را باز کند.', ['He tried to open the window.', 'She tried to open the window.'], 1),
    Translation('خانه‌ام نزدیک دریاست.', ['My house is near the sea.', 'My home is near the sea.', 'My house is close to the sea.'], 1),
    Translation('من از سال ۲۰۱۵ اینجا زندگی می‌کنم.', ['I have lived here since 2015.', 'I have been living here since 2015.'], 2),
    Translation('او به من گفت که خسته است.', ['She told me that she was tired.', 'He told me that he was tired.', 'She told me she was tired.', 'He told me he was tired.'], 2),
    Translation('نمی‌دانم کجا زندگی می‌کند.', ["I don't know where she lives.", "I don't know where he lives."], 2),
    Translation('چه مدت است اینجا کار می‌کنی؟', ['How long have you worked here?', 'How long have you been working here?'], 2),
    Translation('اصلاً متوجه نشدم.', ["I didn't understand at all."], 2),
    Translation('این بهترین فیلمی است که تا به حال دیده‌ام.', ['This is the best movie I have ever seen.', 'This is the best film I have ever seen.', 'This is the best movie that I have ever seen.'], 2),
    Translation('کتاب توسط معلم نوشته شد.', ['The book was written by the teacher.'], 3),
    Translation('اگر وقت داشتم، به تو کمک می‌کردم.', ['If I had time, I would help you.'], 3),
    Translation('باید زودتر می‌رفتیم.', ['We should have left earlier.', 'We should have gone earlier.'], 3),
    Translation('کاش انگلیسی‌ام بهتر بود.', ['I wish my English were better.', 'I wish my English was better.'], 3),
    Translation('اگر او را دیده بودم، سلام می‌کردم.', ['If I had seen him, I would have said hello.', 'If I had seen her, I would have said hello.'], 4),
    Translation('به محض اینکه برسم، به تو زنگ می‌زنم.', ['As soon as I arrive, I will call you.', 'I will call you as soon as I arrive.'], 4),
  ];
  static const tileDistractors = ['is', 'the', 'to', 'did', 'have', 'at', 'was', 'a', 'do', 'on', 'will', 'from'];

  // ------------------------------------------------------------------
  // Placement test material
  // ------------------------------------------------------------------
  /// Pseudo-words for the yes/no vocabulary test (they catch guessing).
  static const pseudo = [
    'blorp', 'mardle', 'proctive', 'flandish', 'sporn', 'glimber', 'tarsion', 'crendle', 'vorlent', 'misterate',
    'fendrous', 'quorble', 'slinter', 'brosh', 'ambrial', 'nurgent', 'pellow', 'thrannish', 'condify', 'obstrate',
    'lantorize', 'gundle', 'frenzate', 'scrallow', 'deplument', 'harbish', 'trelve', 'mosticate', 'plurdent', 'visticle',
  ];

  /// [level, question, correct, wrong1, wrong2]
  static const grammar = <List<String>>[
    ['0', 'She ___ a teacher.', 'is', 'are', 'am'],
    ['0', 'I ___ coffee every morning.', 'drink', 'drinks', 'drinking'],
    ['0', 'There ___ two books on the table.', 'are', 'is', 'be'],
    ['1', 'Yesterday we ___ to the cinema.', 'went', 'go', 'have gone'],
    ['1', 'He is ___ than his brother.', 'taller', 'more tall', 'tallest'],
    ['1', 'She ___ TV when I called her.', 'was watching', 'watched', 'is watching'],
    ['2', 'I have lived here ___ 2015.', 'since', 'for', 'from'],
    ['2', 'If it rains tomorrow, we ___ at home.', 'will stay', 'would stay', 'stayed'],
    ['2', "I'm looking forward ___ you.", 'to seeing', 'to see', 'see'],
    ['3', 'This book ___ by millions of people.', 'has been read', 'has read', 'is reading'],
    ['3', 'If I ___ rich, I would travel the world.', 'were', 'am', 'will be'],
    ['3', 'She asked me where ___.', 'I lived', 'did I live', 'do I live'],
    ['4', 'By next year, she ___ her degree.', 'will have finished', 'will finish', 'finishes'],
    ['4', 'I wish I ___ harder at school.', 'had studied', 'studied', 'have studied'],
    ['4', 'Not only ___ late, but he also forgot the tickets.', 'was he', 'he was', 'he is'],
    ['5', 'Had I known, I ___ differently.', 'would have acted', 'would act', 'had acted'],
    ['5', 'Hardly ___ the house when it started to rain.', 'had we left', 'we had left', 'did we leave'],
    ['5', "It's high time we ___ action.", 'took', 'take', 'have taken'],
  ];

  /// [level, correct sentence, similar1, similar2]
  static const listening = <List<String>>[
    ['0', 'I live in a big house.', 'I leave in a big house.', 'I live in a pig house.'],
    ['1', 'She thinks it costs thirty dollars.', 'She thinks it costs thirteen dollars.', 'She sinks it costs thirty dollars.'],
    ['2', 'We should have left earlier.', 'We should leave earlier.', "We shouldn't have left earlier."],
    ['3', "He'd rather walk than wait for the bus.", "He'd rather work than wait for the bus.", "He'll rather walk then wait for the bus."],
    ['4', "The results weren't as bad as we'd expected.", 'The results were as bad as we expected.', "The results weren't that bad as we expect."],
    ['5', "Had it not been for her advice, I'd have given up.", "Had it not been for her advice, I'd have given it up.", "Hadn't it been her advice, I'd give up."],
  ];

  // ------------------------------------------------------------------
  // Speaking
  // ------------------------------------------------------------------
  static const shadow = <SpeakItem>[
    SpeakItem('Nice to meet you.', 'از آشنایی با شما خوشوقتم.'),
    SpeakItem('Could you say that again, please?', 'می‌شود لطفاً دوباره بگویید؟'),
    SpeakItem("I'm not sure I understand.", 'مطمئن نیستم متوجه شده باشم.'),
    SpeakItem('What do you do for a living?', 'شغلتان چیست؟'),
    SpeakItem("I'd like a cup of tea, please.", 'یک فنجان چای می‌خواهم، لطفاً.'),
    SpeakItem('How long does it take to get there?', 'رسیدن به آنجا چقدر طول می‌کشد؟'),
    SpeakItem("I've been learning English for two years.", 'دو سال است که انگلیسی یاد می‌گیرم.'),
    SpeakItem('Thanks a lot. I really appreciate it.', 'خیلی ممنون. واقعاً قدردانی می‌کنم.'),
    SpeakItem("Sorry, I didn't catch your name.", 'ببخشید، اسمتان را متوجه نشدم.'),
    SpeakItem('Would you mind opening the window?', 'ممکن است پنجره را باز کنید؟'),
    SpeakItem('Three thin thieves thought a thousand thoughts.', 'تمرین TH: سه دزد لاغر هزار فکر کردند.'),
    SpeakItem('We went west in a very wet van.', 'تمرین W و V: با یک ون خیلی خیس به غرب رفتیم.'),
    SpeakItem('The sheep is on the ship.', 'تمرین i کوتاه و بلند: گوسفند روی کشتی است.'),
    SpeakItem('Students should start studying in spring.', 'تمرین خوشه صامت: دانشجوها باید از بهار مطالعه را شروع کنند.'),
    SpeakItem('If I had known, I would have told you.', 'اگر می‌دانستم، به تو می‌گفتم.'),
    SpeakItem("It's not what you say, it's how you say it.", 'مهم نیست چه می‌گویی، مهم این است چطور می‌گویی.'),
    SpeakItem('Practice makes progress, not perfection.', 'تمرین باعث پیشرفت می‌شود، نه بی‌نقصی.'),
    SpeakItem('Let me think about it and get back to you.', 'بگذار درباره‌اش فکر کنم و بعد خبرت کنم.'),
  ];

  static const roleplays = <Roleplay>[
    Roleplay('At the Café', 'در کافه', 'تو مشتری هستی و می‌خواهی سفارش بدهی.', [
      SpeakItem('Hi! Can I have a latte, please?', 'سلام! یک لاته می‌خواهم لطفاً.', partner: 'Hi there! What can I get for you?', partnerFa: 'سلام! چه میل دارید؟'),
      SpeakItem('Medium, please.', 'متوسط، لطفاً.', partner: 'Sure. What size would you like?', partnerFa: 'حتماً. چه اندازه‌ای؟'),
      SpeakItem('Yes, a piece of chocolate cake.', 'بله، یک تکه کیک شکلاتی.', partner: 'Anything else?', partnerFa: 'چیز دیگری؟'),
      SpeakItem('For here, please.', 'همین‌جا میل می‌کنم.', partner: 'For here or to go?', partnerFa: 'اینجا میل می‌کنید یا می‌برید؟'),
      SpeakItem('Can I pay by card?', 'می‌توانم با کارت پرداخت کنم؟', partner: "That's eight dollars fifty.", partnerFa: 'می‌شود هشت دلار و پنجاه سنت.'),
      SpeakItem('Thank you. Have a nice day!', 'ممنون. روز خوبی داشته باشید!', partner: 'Of course. Here is your receipt.', partnerFa: 'البته. این هم رسیدتان.'),
    ]),
    Roleplay("At the Doctor's", 'در مطب پزشک', 'تو بیمار هستی و علائمت را توضیح می‌دهی.', [
      SpeakItem('I have a headache and a sore throat.', 'سردرد و گلودرد دارم.', partner: 'Good morning. What seems to be the problem?', partnerFa: 'صبح بخیر. مشکل چیست؟'),
      SpeakItem('Since yesterday morning.', 'از دیروز صبح.', partner: 'How long have you had these symptoms?', partnerFa: 'از کی این علائم را دارید؟'),
      SpeakItem('Yes, I have a slight fever.', 'بله، کمی تب دارم.', partner: 'Do you have a fever?', partnerFa: 'تب دارید؟'),
      SpeakItem("No, I'm not allergic to anything.", 'نه، به چیزی حساسیت ندارم.', partner: 'Are you allergic to any medicine?', partnerFa: 'به دارویی حساسیت دارید؟'),
      SpeakItem('How often should I take it?', 'هر چند وقت یک بار باید بخورم؟', partner: "I'll prescribe you some medicine.", partnerFa: 'برایتان دارو تجویز می‌کنم.'),
      SpeakItem('Thank you, doctor.', 'ممنون، دکتر.', partner: 'Twice a day, after meals. Get some rest.', partnerFa: 'روزی دو بار، بعد از غذا. استراحت کنید.'),
    ]),
    Roleplay('Airport Check-in', 'پذیرش فرودگاه', 'تو مسافر هستی و برای پرواز پذیرش می‌شوی.', [
      SpeakItem('Here you are.', 'بفرمایید.', partner: 'Good evening. May I see your passport, please?', partnerFa: 'عصر بخیر. پاسپورتتان را ببینم لطفاً؟'),
      SpeakItem('Just one suitcase.', 'فقط یک چمدان.', partner: 'How many bags are you checking in?', partnerFa: 'چند چمدان تحویل می‌دهید؟'),
      SpeakItem('A window seat, please.', 'صندلی کنار پنجره، لطفاً.', partner: 'Would you like a window or an aisle seat?', partnerFa: 'صندلی کنار پنجره یا راهرو؟'),
      SpeakItem('Yes, I packed it myself.', 'بله، خودم بستمش.', partner: 'Did you pack your bag yourself?', partnerFa: 'چمدان را خودتان بستید؟'),
      SpeakItem('Which gate is it?', 'کدام گیت است؟', partner: 'Here is your boarding pass. Boarding starts at nine.', partnerFa: 'این کارت پرواز شماست. سوار شدن ساعت نه شروع می‌شود.'),
      SpeakItem('Thanks for your help.', 'ممنون از کمکتان.', partner: 'Gate twelve. Have a pleasant flight.', partnerFa: 'گیت دوازده. پرواز خوبی داشته باشید.'),
    ]),
    Roleplay('Job Interview', 'مصاحبه کاری', 'تو برای یک شغل مصاحبه می‌شوی.', [
      SpeakItem('Thank you for having me.', 'ممنون که دعوتم کردید.', partner: 'Welcome. Please have a seat.', partnerFa: 'خوش آمدید. لطفاً بنشینید.'),
      SpeakItem("I'm a software engineer with three years of experience.", 'مهندس نرم‌افزار با سه سال سابقه هستم.', partner: 'Could you tell me a little about yourself?', partnerFa: 'کمی درباره خودتان بگویید؟'),
      SpeakItem("I'm a fast learner and I work well in a team.", 'سریع یاد می‌گیرم و در تیم خوب کار می‌کنم.', partner: 'What are your main strengths?', partnerFa: 'نقاط قوت اصلی شما چیست؟'),
      SpeakItem('Sometimes I focus too much on details.', 'گاهی بیش از حد روی جزئیات تمرکز می‌کنم.', partner: 'And what about your weaknesses?', partnerFa: 'و نقاط ضعفتان؟'),
      SpeakItem("Because I admire your company's projects.", 'چون پروژه‌های شرکت شما را تحسین می‌کنم.', partner: 'Why do you want to work here?', partnerFa: 'چرا می‌خواهید اینجا کار کنید؟'),
      SpeakItem('Yes, what does a typical day look like?', 'بله، یک روز کاری معمولی چطور است؟', partner: 'Do you have any questions for us?', partnerFa: 'سؤالی از ما دارید؟'),
    ]),
  ];

  /// 60-second talk topics: [persian, english]
  static const talks = <List<String>>[
    ['خودت را معرفی کن', 'Introduce yourself.'],
    ['یک روز معمولی‌ات را توصیف کن', 'Describe a typical day in your life.'],
    ['شهر یا روستایت را توصیف کن', 'Describe your city or village.'],
    ['غذای مورد علاقه‌ات و طرز تهیه‌اش', 'Talk about your favorite food and how to make it.'],
    ['بهترین سفری که رفته‌ای', 'Talk about the best trip you have ever had.'],
    ['یک فیلم یا کتاب که دوست داری', 'Describe a movie or book you love.'],
    ['شغل رویایی‌ات', 'What is your dream job and why?'],
    ['نوروز را برای یک خارجی توضیح بده', 'Explain Nowruz to a foreigner.'],
    ['مزایا و معایب شبکه‌های اجتماعی', 'Pros and cons of social media.'],
    ['اگر یک میلیارد دلار داشتی چه می‌کردی؟', 'What would you do with a billion dollars?'],
    ['شخصی که بیشترین تأثیر را بر تو داشته', 'Talk about a person who influenced you most.'],
    ['شهرها در ۵۰ سال آینده', 'What will cities look like in fifty years?'],
    ['آیا هوش مصنوعی شغل‌ها را از بین می‌برد؟', 'Will artificial intelligence destroy jobs?'],
    ['یک عادت خوب که می‌خواهی بسازی', 'A good habit you want to build.'],
    ['چالش‌های یادگیری زبان', 'The challenges of learning a new language.'],
    ['مشکلات محیط زیستی کشورت', 'Environmental problems in your country.'],
  ];
}
