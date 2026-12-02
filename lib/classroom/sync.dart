import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/store.dart';
import 'class_service.dart';

/// Assignment type metadata used by both teacher and student UIs.
class AsgType {
  final String id, title, desc;
  final IconData icon;
  final List<Color> colors;
  const AsgType(this.id, this.title, this.desc, this.icon, this.colors);
}

const asgTypes = <AsgType>[
  AsgType('voice', 'پیام صوتی', 'صدای استاد برای دانش‌آموز؛ دانش‌آموز می‌تواند با صدا جواب دهد', Icons.graphic_eq_rounded, [Color(0xFF8E72D6), Color(0xFFE894BA)]),
  AsgType('unit', 'درس واژگان', 'تمرین و آزمون یک درس از ۱۸۰ درس واژگان', Icons.style_rounded, [Color(0xFF7FA6E3), Color(0xFF5BB5AE)]),
  AsgType('auto', 'آزمون خودکار', 'آزمون ترکیبی از چند درس با تعداد سؤال دلخواه', Icons.bolt_rounded, [Color(0xFFEE9F7E), Color(0xFFF2C38B)]),
  AsgType('exam', 'آزمون سفارشی', 'سؤال‌های چندگزینه‌ای، تایپی، دیکته و گفتاری با زمان‌بندی', Icons.quiz_rounded, [Color(0xFFA68BE0), Color(0xFF8E72D6)]),
  AsgType('story', 'داستان TPRS', 'یکی از داستان‌ها همراه با پرسش چرخشی و بازگویی', Icons.auto_stories_rounded, [Color(0xFF2D2340), Color(0xFF8E72D6)]),
  AsgType('speak', 'تمرین تلفظ', 'جمله‌هایی که دانش‌آموز باید بلند بخواند و نمره بگیرد', Icons.record_voice_over_rounded, [Color(0xFFEE9F7E), Color(0xFFE894BA)]),
  AsgType('writing', 'تکلیف نوشتاری/شفاهی', 'موضوع نوشتن یا پاسخ صوتی؛ استاد نمره و بازخورد می‌دهد', Icons.edit_note_rounded, [Color(0xFFE894BA), Color(0xFFF2AFA4)]),
  AsgType('grammar', 'درس گرامر', 'یکی از درس‌های گرامر همراه با آزمونک', Icons.account_tree_rounded, [Color(0xFF5BB5AE), Color(0xFF5FC4A6)]),
  AsgType('sticker', 'استیکر تشویقی', 'یک نشان افتخار برای دیوار افتخارات دانش‌آموز', Icons.emoji_events_rounded, [Color(0xFFF2C38B), Color(0xFFEE9F7E)]),
];

AsgType asgType(String? id) => asgTypes.firstWhere((t) => t.id == id, orElse: () => asgTypes.first);

const stickers = <List<String>>[
  ['🌟', 'ستاره کلاس'],
  ['🏆', 'قهرمان هفته'],
  ['🔥', 'پرانرژی'],
  ['💎', 'الماس تلاش'],
  ['🎯', 'دقیق و هدفمند'],
  ['🚀', 'پیشرفت موشکی'],
  ['🎤', 'تلفظ عالی'],
  ['📚', 'کتاب‌خوان'],
  ['🧠', 'ذهن درخشان'],
  ['💐', 'آفرین!'],
];

String newId() {
  final r = Random.secure();
  return 'a${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${r.nextInt(46656).toRadixString(36)}';
}

class TeacherData {
  final Map<String, Map<String, dynamic>> roster; // uid -> profile
  final Map<String, Map<String, dynamic>> subs; // "uid/aid" -> submission
  TeacherData(this.roster, this.subs);
}

/// Offline-first sync over retained MQTT messages (published to every broker;
/// when brokers disagree the newest copy wins).
/// Topics:
///   roster/{room}/{uid}          student profile (retained)
///   inbox/{uid}/{aid}            assignment for one student (retained)
///   broadcast/{room}/{aid}       assignment for everybody (retained)
///   submit/{room}/{uid}/{aid}    student submission (retained)
///   feedback/{uid}/{aid}         teacher grade & feedback (retained)
class ClassSync {
  static String get root => ClassConfig.topicRoot;
  static String get room => Store.teacherMainRoom;
  static final ValueNotifier<bool> syncing = ValueNotifier<bool>(false);
  static Map<String, Map<String, dynamic>> roster = {};

  static Map<String, dynamic> myProfile() => {
        'uid': Store.uid,
        'name': Store.name,
        'avatar': Store.avatar,
        'level': Store.level,
        'xp': Store.xp,
        'today': Store.todayXp,
        'streak': Store.streak,
        'learned': Store.learnedCount,
        'mastered': Store.masteredCount,
        'skills': Store.skillMap,
        'week': Store.week(),
        'seen': DateTime.now().millisecondsSinceEpoch,
      };

  // ---------------------------- student ----------------------------
  static Future<bool> studentSync() async {
    if (syncing.value) return false;
    if (Store.name.trim().isEmpty) return false;
    syncing.value = true;
    final mq = Mq();
    try {
      if (!await mq.connect()) return false;
      final uid = Store.uid;
      final got = <String, Map<String, dynamic>>{};
      final sub = mq.listen((t, d) {
        if (Mq.isNewer(d, got[t])) got[t] = d;
      });
      if (!Store.teacherLogged) mq.publish('$root/roster/$room/$uid', myProfile(), retain: true);
      mq.subscribe('$root/inbox/$uid/+');
      mq.subscribe('$root/broadcast/$room/+');
      mq.subscribe('$root/feedback/$uid/+');
      mq.subscribe('$root/roster/$room/+');
      await Future.delayed(const Duration(seconds: 5));
      await sub?.cancel();

      final inbox = Store.inbox;
      final fb = Store.feedback;
      final ros = <String, Map<String, dynamic>>{};
      got.forEach((t, d) {
        if (t.startsWith('$root/inbox/') || t.startsWith('$root/broadcast/')) {
          final id = d['id'];
          if (id is! String) return;
          if (d['deleted'] == true) {
            inbox.remove(id);
          } else {
            inbox[id] = d;
          }
        } else if (t.startsWith('$root/feedback/')) {
          final id = d['aid'];
          if (id is String) fb[id] = d;
        } else if (t.startsWith('$root/roster/')) {
          final u = d['uid'];
          if (u is String && (d['name'] as String? ?? '').isNotEmpty) ros[u] = d;
        }
      });
      Store.inbox = inbox;
      Store.feedback = fb;
      if (ros.isNotEmpty) roster = ros;
      Store.lastSync = DateTime.now().millisecondsSinceEpoch;
      Store.refresh();
      return true;
    } catch (e) {
      debugPrint('sync error $e');
      return false;
    } finally {
      mq.close();
      syncing.value = false;
    }
  }

  static Future<bool> submit(Map<String, dynamic> asg, Map<String, dynamic> result) async {
    final id = asg['id'] as String;
    final sub = <String, dynamic>{
      ...result,
      'aid': id,
      'uid': Store.uid,
      'name': Store.name,
      'avatar': Store.avatar,
      'title': asg['title'],
      'type': asg['type'],
      'at': DateTime.now().millisecondsSinceEpoch,
    };
    Store.saveMySub(id, sub);
    final bonus = (asg['xp'] as num?)?.toInt() ?? 0;
    if (bonus > 0) await Store.addXp(bonus, skill: 'exam');
    Store.bump('homework');
    Store.refresh();
    final mq = Mq();
    try {
      if (!await mq.connect()) return false;
      mq.publish('$root/submit/$room/${Store.uid}/$id', sub, retain: true);
      mq.publish('$root/roster/$room/${Store.uid}', myProfile(), retain: true);
      await mq.settle(jsonEncode(sub).length);
      return true;
    } catch (_) {
      return false;
    } finally {
      mq.close();
    }
  }

  // ---------------------------- teacher ----------------------------
  static Future<TeacherData?> teacherFetch() async {
    final mq = Mq();
    try {
      if (!await mq.connect()) return null;
      final got = <String, Map<String, dynamic>>{};
      final sub = mq.listen((t, d) {
        if (Mq.isNewer(d, got[t])) got[t] = d;
      });
      mq.subscribe('$root/roster/$room/+');
      mq.subscribe('$root/submit/$room/#');
      await Future.delayed(const Duration(seconds: 6));
      await sub?.cancel();
      final ros = <String, Map<String, dynamic>>{};
      final subs = <String, Map<String, dynamic>>{};
      got.forEach((t, d) {
        if (t.startsWith('$root/roster/')) {
          final u = d['uid'];
          if (u is String && (d['name'] as String? ?? '').isNotEmpty) ros[u] = d;
        } else if (t.startsWith('$root/submit/')) {
          final u = d['uid'], a = d['aid'];
          if (u is String && a is String) subs['$u/$a'] = d;
        }
      });
      roster = ros;
      Store.setJmap('t_roster', ros);
      Store.setJmap('t_subs', subs);
      return TeacherData(ros, subs);
    } catch (_) {
      return null;
    } finally {
      mq.close();
    }
  }

  /// Last data fetched by the teacher (available offline).
  static TeacherData cachedTeacher() {
    Map<String, Map<String, dynamic>> conv(Map<String, dynamic> m) =>
        {for (final e in m.entries) e.key: Map<String, dynamic>.from(e.value as Map)};
    return TeacherData(conv(Store.jmap('t_roster')), conv(Store.jmap('t_subs')));
  }

  /// Sends [asg] to [targets] (empty list = every student).
  static Future<bool> send(Map<String, dynamic> asg, List<String> targets) async {
    asg['targets'] = targets;
    asg['to'] = targets.isEmpty ? 'all' : 'some';
    final s = Store.sent;
    s[asg['id'] as String] = asg;
    Store.sent = s;
    return _publishAsg(asg);
  }

  static Future<bool> _publishAsg(Map<String, dynamic> asg) async {
    final mq = Mq();
    try {
      if (!await mq.connect()) return false;
      final targets = List<String>.from((asg['targets'] as List?) ?? const []);
      final id = asg['id'];
      if (targets.isEmpty) {
        mq.publish('$root/broadcast/$room/$id', asg, retain: true);
      } else {
        for (final u in targets) {
          mq.publish('$root/inbox/$u/$id', asg, retain: true);
        }
      }
      await mq.settle(jsonEncode(asg).length * max(1, targets.length));
      return true;
    } catch (_) {
      return false;
    } finally {
      mq.close();
    }
  }

  static Future<bool> remove(String id) async {
    final s = Store.sent;
    final asg = s[id];
    s.remove(id);
    Store.sent = s;
    if (asg == null) return true;
    final marker = <String, dynamic>{'id': id, 'deleted': true, 'targets': (asg as Map)['targets']};
    return _publishAsg(marker);
  }

  /// Re-publishes every assignment (useful if a public broker lost retained data).
  static Future<int> republishAll() async {
    var n = 0;
    for (final v in Store.sent.values) {
      if (await _publishAsg(Map<String, dynamic>.from(v as Map))) n++;
    }
    return n;
  }

  static Future<bool> sendFeedback(String uid, String aid, Map<String, dynamic> fb) async {
    final data = {...fb, 'aid': aid, 'uid': uid, 'at': DateTime.now().millisecondsSinceEpoch};
    final local = Store.jmap('t_fb');
    local['$uid/$aid'] = data;
    Store.setJmap('t_fb', local);
    final mq = Mq();
    try {
      if (!await mq.connect()) return false;
      mq.publish('$root/feedback/$uid/$aid', data, retain: true);
      await mq.settle(jsonEncode(data).length);
      return true;
    } catch (_) {
      return false;
    } finally {
      mq.close();
    }
  }

  static Map<String, dynamic>? sentFeedback(String uid, String aid) {
    final v = Store.jmap('t_fb')['$uid/$aid'];
    return v == null ? null : Map<String, dynamic>.from(v as Map);
  }
}
