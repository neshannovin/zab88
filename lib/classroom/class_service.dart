import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import '../core/applog.dart';
import '../core/platform.dart';
import '../core/win_native.dart';
import 'board.dart';
import 'class_files.dart';
import 'live_tools.dart';

/// ------------------------------------------------------------------------
/// Online class configuration.
/// Signaling uses free public MQTT brokers; media flows peer-to-peer (WebRTC)
/// directly between devices, so video/audio quality does not depend on a server.
///
/// Every client connects to ALL brokers at the same time (TCP 1883 and, if that
/// port is blocked, secure WebSocket on 443-like ports), publishes to all of
/// them and removes duplicates. So two people always meet, even when one
/// broker is unreachable from one of the networks.
/// ------------------------------------------------------------------------
class MqEndpoint {
  final String host;
  final int port;
  final bool ws;
  const MqEndpoint(this.host, this.port, {this.ws = false});
}

class ClassConfig {
  /// One entry per broker: endpoints are tried in order until one connects.
  static const brokers = <List<MqEndpoint>>[
    [MqEndpoint('broker.emqx.io', 1883), MqEndpoint('wss://broker.emqx.io/mqtt', 8084, ws: true)],
    [MqEndpoint('broker.hivemq.com', 1883), MqEndpoint('wss://broker.hivemq.com/mqtt', 8884, ws: true)],
    [MqEndpoint('test.mosquitto.org', 1883), MqEndpoint('wss://test.mosquitto.org', 8081, ws: true)],
  ];
  /// Change this key to create a private namespace for your school.
  static const classKey = 'k9yq7m';
  static const topicRoot = 'shavix/v2/$classKey';
  static final Map<String, dynamic> iceServers = {
    'iceServers': [
      {
        'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302']
      },
      {'urls': 'stun:stun.cloudflare.com:3478'},
      {'urls': 'stun:global.stun.twilio.com:3478'},
      {
        'urls': ['turn:openrelay.metered.ca:80', 'turn:openrelay.metered.ca:443', 'turn:openrelay.metered.ca:443?transport=tcp'],
        'username': 'openrelayproject',
        'credential': 'openrelayproject'
      },
    ],
    'sdpSemantics': 'unified-plan',
  };
}

/// How a live class is held. Chosen by the teacher when the class starts and
/// changeable during the class (everyone follows automatically).
class ClassMode {
  final String id, title, short, desc;
  final int maxPeople;
  /// students send camera video
  final bool studentVideo;
  /// students may unmute freely (false = only with the teacher's permission)
  final bool studentMicFree;
  /// the teacher sends camera video
  final bool teacherVideo;
  const ClassMode(this.id, this.title, this.short, this.desc,
      {required this.maxPeople, required this.studentVideo, required this.studentMicFree, required this.teacherVideo});

  static const video = ClassMode(
    'video',
    'کلاس تصویری (گفت‌وگوی کامل)',
    'تصویری',
    'همه با دوربین و میکروفون؛ مثل کلاس حضوری. کیفیت تصویر خودکار با تعداد نفرات تنظیم می‌شود. مناسب کلاس خصوصی و گروه‌های کوچک (حداکثر ۸ نفر).',
    maxPeople: 8,
    studentVideo: true,
    studentMicFree: true,
    teacherVideo: true,
  );
  static const lecture = ClassMode(
    'lecture',
    'کلاس ارائه (استاد تدریس می‌کند)',
    'ارائه',
    'فقط تصویر و صدای استاد (یا صفحه و تخته او) پخش می‌شود. میکروفون دانش‌آموزان بسته است و هر کس دست بلند کند، استاد با «اجازه صحبت» میکروفونش را باز می‌کند. مصرف اینترنت کم؛ مناسب کلاس‌های پرجمعیت (حداکثر ۲۰ نفر).',
    maxPeople: 20,
    studentVideo: false,
    studentMicFree: false,
    teacherVideo: true,
  );
  static const audio = ClassMode(
    'audio',
    'کلاس صوتی + تخته',
    'صوتی',
    'بدون دوربین؛ فقط صدا، تخته هوشمند، گفتگو، فایل و ابزارها. استاد می‌تواند صفحه‌اش را به اشتراک بگذارد. کمترین مصرف اینترنت؛ مناسب اینترنت ضعیف یا موبایل (حداکثر ۱۵ نفر).',
    maxPeople: 15,
    studentVideo: false,
    studentMicFree: true,
    teacherVideo: false,
  );
  static const all = [video, lecture, audio];
  static ClassMode of(String? id) => all.firstWhere((m) => m.id == id, orElse: () => video);
}

String randomId([int n = 10]) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
}

String sanitizeRoom(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '');

class _MqMsg {
  final String topic;
  final Map<String, dynamic> data;
  _MqMsg(this.topic, this.data);
}

/// MQTT connection to every configured broker at once (see [ClassConfig]).
class Mq {
  final String id = 'shx_${randomId(12)}';
  final List<MqttServerClient> _clients = [];
  final List<String> _subs = [];
  final StreamController<_MqMsg> _ctrl = StreamController<_MqMsg>.broadcast();
  final Set<String> _seen = <String>{};
  final Queue<String> _seenOrder = Queue<String>();
  bool _closed = false;
  int _pending = 0;

  /// Connected brokers (for status display).
  List<String> get brokers => [for (final c in _clients) c.server];
  bool get isConnected => _clients.any((c) => c.connectionStatus?.state == MqttConnectionState.connected);

  /// Newest-first comparison of two messages of the same retained topic.
  static bool isNewer(Map<String, dynamic> a, Map<String, dynamic>? b) {
    if (b == null) return true;
    final ta = (a['_ts'] as num?)?.toInt() ?? 0;
    final tb = (b['_ts'] as num?)?.toInt() ?? 0;
    return ta >= tb;
  }

  Future<bool> connect({String? willTopic, String? willMsg, Duration grace = const Duration(milliseconds: 1800)}) async {
    final first = Completer<bool>();
    _pending = ClassConfig.brokers.length;
    for (final b in ClassConfig.brokers) {
      _connectBroker(b, willTopic, willMsg).then((c) {
        _pending--;
        if (c != null) {
          if (_closed) {
            try {
              c.disconnect();
            } catch (_) {}
          } else {
            _attach(c);
            if (!first.isCompleted) first.complete(true);
          }
        }
        if (_pending <= 0 && !first.isCompleted) first.complete(false);
      });
    }
    final ok = await first.future;
    if (ok) {
      // Let the other brokers join too, so that publishes reach all of them.
      final until = DateTime.now().add(grace);
      while (_pending > 0 && DateTime.now().isBefore(until)) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }
    return ok;
  }

  Future<MqttServerClient?> _connectBroker(List<MqEndpoint> eps, String? willTopic, String? willMsg) async {
    for (final ep in eps) {
      if (_closed) return null;
      final c = MqttServerClient.withPort(ep.host, id, ep.port);
      c.keepAlivePeriod = 20;
      c.connectTimeoutPeriod = 6000;
      c.logging(on: false);
      c.setProtocolV311();
      c.autoReconnect = true;
      c.resubscribeOnAutoReconnect = true;
      if (ep.ws) {
        c.useWebSocket = true;
        c.websocketProtocols = MqttClientConstants.protocolsSingleDefault;
      }
      var msg = MqttConnectMessage().withClientIdentifier(id).startClean();
      if (willTopic != null && willMsg != null) {
        msg = msg.withWillTopic(willTopic).withWillMessage(willMsg).withWillQos(MqttQos.atMostOnce);
      }
      c.connectionMessage = msg;
      try {
        await c.connect().timeout(const Duration(seconds: 9));
        if (c.connectionStatus?.state == MqttConnectionState.connected) return c;
      } catch (_) {}
      try {
        c.disconnect();
      } catch (_) {}
    }
    return null;
  }

  void _attach(MqttServerClient c) {
    _clients.add(c);
    c.updates?.listen((List<MqttReceivedMessage<MqttMessage?>>? list) {
      if (list == null) return;
      for (final m in list) {
        final p = m.payload;
        if (p is! MqttPublishMessage) continue;
        try {
          final dynamic raw = p.payload.message;
          final bytes = List<int>.from(raw as Iterable);
          if (bytes.isEmpty) continue;
          final d = jsonDecode(utf8.decode(bytes));
          if (d is! Map<String, dynamic>) continue;
          final mid = d['_m'];
          if (mid is String) {
            final key = '${m.topic}|$mid';
            if (_seen.contains(key)) continue;
            _seen.add(key);
            _seenOrder.add(key);
            if (_seenOrder.length > 6000) _seen.remove(_seenOrder.removeFirst());
          }
          _ctrl.add(_MqMsg(m.topic, d));
        } catch (_) {}
      }
    });
    for (final t in _subs) {
      try {
        c.subscribe(t, MqttQos.atLeastOnce);
      } catch (_) {}
    }
  }

  void publish(String topic, Map<String, dynamic> data, {bool retain = false}) {
    if (_clients.isEmpty) return;
    final full = <String, dynamic>{...data, '_m': randomId(10), '_ts': DateTime.now().millisecondsSinceEpoch};
    final text = jsonEncode(full);
    for (final c in _clients) {
      if (c.connectionStatus?.state != MqttConnectionState.connected) continue;
      final b = MqttClientPayloadBuilder();
      b.addUTF8String(text);
      try {
        c.publishMessage(topic, MqttQos.atLeastOnce, b.payload!, retain: retain);
      } catch (_) {}
    }
  }

  /// Deletes a retained message.
  void clearRetained(String topic) {
    for (final c in _clients) {
      try {
        c.publishMessage(topic, MqttQos.atLeastOnce, MqttClientPayloadBuilder().payload!, retain: true);
      } catch (_) {}
    }
  }

  StreamSubscription? listen(void Function(String topic, Map<String, dynamic> data) f) {
    return _ctrl.stream.listen((m) => f(m.topic, m.data));
  }

  void subscribe(String topic) {
    if (!_subs.contains(topic)) _subs.add(topic);
    for (final c in _clients) {
      try {
        c.subscribe(topic, MqttQos.atLeastOnce);
      } catch (_) {}
    }
  }

  /// Waits until outgoing messages are flushed (bigger payloads need longer).
  Future<void> settle([int bytes = 0]) => Future.delayed(Duration(milliseconds: 1200 + bytes ~/ 200));

  void close() {
    _closed = true;
    for (final c in _clients) {
      try {
        c.autoReconnect = false;
        c.disconnect();
      } catch (_) {}
    }
    _clients.clear();
  }
}

/// Class announcement (retained message): next session time + note from the teacher.
class Notice {
  static String topic(String room) => '${ClassConfig.topicRoot}/notice/$room';

  static Future<Map<String, dynamic>?> fetch(String room) async {
    final mq = Mq();
    if (!await mq.connect(grace: const Duration(milliseconds: 600))) return null;
    Map<String, dynamic>? best;
    final sub = mq.listen((t, d) {
      if (Mq.isNewer(d, best)) best = d;
    });
    mq.subscribe(topic(room));
    await Future.delayed(const Duration(milliseconds: 2500));
    await sub?.cancel();
    mq.close();
    return best;
  }

  static Future<bool> post(String room, String text) async {
    final mq = Mq();
    if (!await mq.connect()) return false;
    mq.publish(topic(room), {'text': text, 'at': DateTime.now().millisecondsSinceEpoch}, retain: true);
    await Future.delayed(const Duration(milliseconds: 1500));
    mq.close();
    return true;
  }
}

class Peer {
  final String id;
  String name;
  String role;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  bool rendererReady = false;
  MediaStream? stream;
  bool mic = true, cam = true, hand = false, screen = false, floor = false;
  int handAt = 0;
  bool remoteSet = false;
  final pending = <RTCIceCandidate>[];
  String state = 'connecting';
  final int joinedAt = DateTime.now().millisecondsSinceEpoch;
  int lastSeen = DateTime.now().millisecondsSinceEpoch;

  /// Connection generation: a new peer connection is built when it changes.
  int gen = 0;
  /// When the current offer was sent (offerer side) / connection started.
  int negotiatedAt = 0;
  /// When the connection entered disconnected/failed (0 = healthy).
  int troubleSince = 0;
  bool iceRestarted = false;
  /// A (re)connection is queued / in progress.
  bool building = false;
  /// Our outgoing senders on this connection (null = no slot for that kind).
  RTCRtpSender? audioSender, videoSender;

  Peer(this.id, this.name, this.role);
  bool get isTeacher => role == 'teacher';
}

class ChatMsg {
  final String name, text, role;
  final bool mine;
  final DateTime at;
  ChatMsg(this.name, this.text, this.role, this.mine) : at = DateTime.now();
}

class AttendanceRow {
  final String id;
  String name;
  final String role;
  final int joined;
  int left = 0;
  AttendanceRow(this.id, this.name, this.role, this.joined);
  int get minutes => (((left == 0 ? DateTime.now().millisecondsSinceEpoch : left) - joined) / 60000).round();
}

/// A live class session (mesh WebRTC: every participant connects to every other).
/// Besides audio/video it carries a synced smart board and live teaching tools.
///
/// Negotiation rules (no "glare" is possible):
///  * of every pair, only the participant with the smaller id creates offers;
///  * the offerer always negotiates one audio and one video slot (send+receive),
///    so cameras / screen sharing are switched later with replaceTrack only;
///  * if the answerer needs a slot it did not have, the connection is rebuilt
///    (new generation) instead of renegotiated.
class ClassSession extends ChangeNotifier {
  final String room;
  final String name;
  final bool teacher;
  final String myId = randomId();
  final Mq mq = Mq();
  StreamSubscription? _sub;

  late final Board board;
  late final LiveTools tools;
  late final ClassFiles files;

  ClassMode mode;
  /// students: true when the class mode is known (from the teacher)
  bool modeKnown;
  /// lecture mode: the teacher allowed me to speak
  bool floor = false;

  MediaStream? local;
  MediaStream? _slotStream;
  MediaStream? screenStream;
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer screenRenderer = RTCVideoRenderer();
  final Map<String, Peer> peers = {};
  final List<ChatMsg> chat = [];
  final Map<String, AttendanceRow> attendance = {};
  final int startedAt = DateTime.now().millisecondsSinceEpoch;
  int unread = 0;
  bool mic = true, cam = true, speaker = true, hand = false;
  bool sharing = false;
  /// false when the WebRTC module could not be loaded on this machine:
  /// the class still works (board, chat, tools) without audio/video.
  bool mediaOk = true;
  bool locked = false;
  bool chatLocked = false;
  /// Short message for the UI (toast), cleared by the UI after showing.
  String? notice;
  /// Windows microphone problem (privacy switch / no device), if any.
  String? micWarning;

  /// 'video' or 'board' – what the teacher wants everyone to look at.
  String stage = 'video';
  String status = 'در حال آماده‌سازی دوربین و میکروفون...';
  bool connected = false;
  bool ended = false;
  String? endedReason;
  bool _disposed = false;
  Timer? _ping;
  Timer? _watch;
  Future<void> _sig = Future<void>.value();

  ClassSession({required String room, required this.name, required this.teacher, ClassMode? mode})
      : room = sanitizeRoom(room),
        mode = mode ?? ClassMode.video,
        modeKnown = teacher {
    board = Board(myId: myId, myName: name, teacher: teacher, live: true);
    board.sender = (m) => _send('all', {...m, ..._lite});
    tools = LiveTools(myId: myId, myName: name, teacher: teacher);
    tools.sender = (m) => _send('all', {...m, ..._lite});
    files = ClassFiles(myId: myId, myName: name, teacher: teacher);
    files.sender = (to, m) => to == null ? _send('all', {...m, ..._lite}) : _sendTo(to, {...m, ..._lite});
    files.isPresent = (id) => peers.containsKey(id);
  }

  String get base => '${ClassConfig.topicRoot}/room/$room';
  String get role => teacher ? 'teacher' : 'student';
  bool get teacherPresent => teacher || peers.values.any((p) => p.isTeacher);
  Map<String, dynamic> get _lite => {'from': myId, 'name': name, 'role': role};
  Map<String, dynamic> get me => {
        'from': myId,
        'name': name,
        'role': role,
        'mic': mic,
        'cam': cam && _camTrack != null,
        'hand': hand,
        'scr': sharing,
        'floor': floor,
        if (teacher) 'mode': mode.id,
      };

  /// May I send camera video in the current mode?
  bool get videoAllowed => teacher ? (mode.teacherVideo || mode.id == 'video') : mode.studentVideo;
  /// May I unmute in the current mode?
  bool get micAllowed => teacher || mode.studentMicFree || floor;

  /// Raised hands, first come first served.
  List<Peer> get handQueue => peers.values.where((p) => p.hand).toList()..sort((a, b) => a.handAt.compareTo(b.handAt));

  /// Students currently connected (id -> name).
  Map<String, String> get students => {for (final p in peers.values) if (!p.isTeacher) p.id: p.name};

  Peer? get presenter {
    for (final p in peers.values) {
      if (p.screen) return p;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool _isOfferer(String peerId) => myId.compareTo(peerId) < 0;

  MediaStreamTrack? get _micTrack {
    final a = local?.getAudioTracks() ?? const <MediaStreamTrack>[];
    return a.isEmpty ? null : a.first;
  }

  MediaStreamTrack? get _camTrack {
    final v = local?.getVideoTracks() ?? const <MediaStreamTrack>[];
    return v.isEmpty ? null : v.first;
  }

  /// What we send in the video slot right now (screen beats camera).
  MediaStreamTrack? get _outVideo {
    final scr = screenStream;
    if (sharing && scr != null && scr.getVideoTracks().isNotEmpty) return scr.getVideoTracks().first;
    return _camTrack;
  }

  // ------------------------------------------------------------ start
  Future<void> start() async {
    try {
      await localRenderer.initialize();
      await screenRenderer.initialize();
    } catch (e) {
      mediaOk = false;
      AppLog.w('webrtc unavailable: $e');
    }
    if (Plat.isWindows) {
      micWarning = await WinNative.micProblem();
    }
    status = 'در حال اتصال به سرور کلاس...';
    _notify();
    final ok = await mq.connect(willTopic: '$base/all', willMsg: jsonEncode({'t': 'bye', 'from': myId}));
    if (!ok) {
      status = 'اتصال برقرار نشد. اینترنت را بررسی کن و دوباره وارد شو.';
      _notify();
      return;
    }
    _sub = mq.listen(_onMessage);
    mq.subscribe('$base/all');
    mq.subscribe('$base/to/$myId');
    mq.subscribe('$base/mode');
    if (teacher) {
      _publishMode();
    } else {
      // learn the class mode from the teacher (retained) before opening the camera
      status = 'در حال دریافت شیوه کلاس...';
      _notify();
      for (var i = 0; i < 30 && !modeKnown && !ended; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }
    if (mediaOk) await _openMedia();
    connected = true;
    _send('all', {'t': 'hello', ...me});
    status = _readyStatus();
    _ping = Timer.periodic(const Duration(seconds: 20), (_) => _send('all', {'t': 'ping', ...me}));
    _watch = Timer.periodic(const Duration(seconds: 4), (_) => _watchdog());
    _notify();
  }

  String _readyStatus() {
    if (!mediaOk) return 'ماژول تصویر و صدا روی این سیستم بارگذاری نشد؛ تخته، گفتگو و ابزارها فعال‌اند.';
    if (micWarning != null) return micWarning!;
    final where = 'شیوه: ${mode.short} • ${mq.brokers.length} سرور';
    if (teacher) return 'کلاس شروع شد ($where). منتظر ورود دانش‌آموزان...';
    if (!modeKnown) return 'وارد کلاس شدی. منتظر ورود استاد...';
    return 'وارد کلاس شدی ($where).';
  }

  void _publishMode() {
    mq.publish('$base/mode', {'t': 'mode', 'mode': mode.id, ..._lite}, retain: true);
  }

  Map<String, dynamic> _videoConstraints() {
    final big = mode.id != 'video';
    // lecture: only the teacher sends video -> higher quality is affordable
    return Plat.isDesktop
        ? {
            'width': {'ideal': big ? 1280 : 960},
            'height': {'ideal': big ? 720 : 540},
            'frameRate': {'ideal': big ? 24 : 20},
          }
        : {
            'facingMode': 'user',
            'width': {'ideal': 640},
            'height': {'ideal': 480},
            'frameRate': {'ideal': 20},
          };
  }

  Future<void> _openMedia() async {
    final wantVideo = videoAllowed;
    try {
      local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': wantVideo ? _videoConstraints() : false,
      });
    } catch (e) {
      AppLog.w('getUserMedia(audio+video): $e');
      try {
        local = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
      } catch (e2) {
        AppLog.w('getUserMedia(audio): $e2');
        status = Plat.isWindows
            ? (micWarning ?? 'دسترسی به میکروفون/دوربین ممکن نشد. در ویندوز: Settings › Privacy › Microphone/Camera را روشن کن.')
            : 'دسترسی به میکروفون/دوربین داده نشد. از تنظیمات گوشی اجازه بده.';
        _notify();
      }
    }
    cam = _camTrack != null;
    if (!micAllowed) {
      mic = false;
      _micTrack?.enabled = false;
    }
    try {
      if (local != null) localRenderer.srcObject = local;
    } catch (_) {}
    if (Plat.isMobile) {
      try {
        await Helper.setSpeakerphoneOn(true);
      } catch (_) {}
    }
  }

  /// Stream id used for our send slots (keeps the remote side's stream stable).
  Future<MediaStream> _ms() async {
    final l = local;
    if (l != null) return l;
    return _slotStream ??= await createLocalMediaStream('shx_$myId');
  }

  // ------------------------------------------------------------ messaging
  void _send(String to, Map<String, dynamic> data) => mq.publish('$base/$to', data);
  void _sendTo(String peerId, Map<String, dynamic> data) => _send('to/$peerId', {...data, 'from': myId});

  /// Signaling messages are processed strictly one after another.
  void _serial(Future<void> Function() f) {
    _sig = _sig.then((_) => f()).catchError((Object e) {
      AppLog.w('signal error: $e');
    });
  }

  // ------------------------------------------------------------ peers
  Peer _ensurePeer(String id, String pname, String prole) {
    final existing = peers[id];
    if (existing != null) return existing;
    final p = Peer(id, pname, prole);
    peers[id] = p;
    attendance[id] = AttendanceRow(id, pname, prole, p.joinedAt);
    if (teacher && prole != 'teacher') {
      Future.delayed(const Duration(milliseconds: 1800), () => _syncNewcomer(id));
    }
    if (teacher) _tuneAll();
    _notify();
    return p;
  }

  /// Creates a fresh RTCPeerConnection for [p] (closing the previous one).
  Future<RTCPeerConnection?> _newPc(Peer p) async {
    final old = p.pc;
    p.pc = null;
    p.remoteSet = false;
    p.pending.clear();
    p.audioSender = null;
    p.videoSender = null;
    p.troubleSince = 0;
    p.iceRestarted = false;
    p.state = 'connecting';
    p.negotiatedAt = DateTime.now().millisecondsSinceEpoch;
    if (old != null) {
      try {
        await old.close();
      } catch (_) {}
    }
    if (!mediaOk) return null;
    if (!p.rendererReady) {
      try {
        await p.renderer.initialize();
        p.rendererReady = true;
      } catch (e) {
        AppLog.w('renderer init: $e');
      }
    }
    final pc = await createPeerConnection(ClassConfig.iceServers);
    p.pc = pc;
    final gen = p.gen;
    pc.onIceCandidate = (RTCIceCandidate c) {
      if (c.candidate == null || p.pc != pc) return;
      _sendTo(p.id, {'t': 'ice', 'cand': c.candidate, 'mid': c.sdpMid, 'idx': c.sdpMLineIndex, 'g': gen});
    };
    pc.onTrack = (RTCTrackEvent e) {
      if (p.pc != pc) return;
      if (e.streams.isNotEmpty) {
        p.stream = e.streams[0];
        try {
          p.renderer.srcObject = p.stream;
        } catch (_) {}
        _notify();
      }
    };
    pc.onConnectionState = (RTCPeerConnectionState s) {
      if (p.pc != pc) return;
      p.state = s.toString().split('.').last.replaceAll('RTCPeerConnectionState', '').toLowerCase();
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        p.troubleSince = 0;
        p.iceRestarted = false;
        _tune(p);
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        if (p.troubleSince == 0) p.troubleSince = DateTime.now().millisecondsSinceEpoch;
      }
      _notify();
    };
    return pc;
  }

  /// Offerer: new connection with one audio + one video slot, then offer.
  Future<void> _offerNew(Peer p) async {
    if (!mediaOk || ended) return;
    p.gen++;
    final pc = await _newPc(p);
    if (pc == null) return;
    final ms = await _ms();
    final a = _micTrack;
    if (a != null) {
      p.audioSender = await pc.addTrack(a, ms);
    } else {
      final t = await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeAudio, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv, streams: [ms]));
      p.audioSender = t.sender;
    }
    final v = _outVideo;
    if (v != null) {
      p.videoSender = await pc.addTrack(v, sharing && screenStream != null ? screenStream! : ms);
    } else {
      final t = await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv, streams: [ms]));
      p.videoSender = t.sender;
    }
    await _sendOffer(p);
  }

  Future<void> _sendOffer(Peer p, {bool restart = false}) async {
    final pc = p.pc;
    if (pc == null) return;
    final offer = await pc.createOffer(restart ? {'iceRestart': true} : {});
    await pc.setLocalDescription(offer);
    p.negotiatedAt = DateTime.now().millisecondsSinceEpoch;
    _sendTo(p.id, {'t': 'offer', 'sdp': offer.sdp, 'g': p.gen, ...me});
  }

  /// Answerer: (re)build the connection for an incoming offer of generation [g].
  Future<void> _answer(Peer p, String sdp, int g) async {
    final pc0 = p.pc;
    if (pc0 == null || g != p.gen) {
      if (g < p.gen && pc0 != null) return; // stale offer
      p.gen = g;
      final pc = await _newPc(p);
      if (pc == null) return;
      final ms = await _ms();
      final a = _micTrack;
      if (a != null) p.audioSender = await pc.addTrack(a, ms);
      final v = _outVideo;
      if (v != null) p.videoSender = await pc.addTrack(v, sharing && screenStream != null ? screenStream! : ms);
    }
    final pc = p.pc!;
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    p.remoteSet = true;
    await _flush(p);
    final ans = await pc.createAnswer({});
    await pc.setLocalDescription(ans);
    p.negotiatedAt = DateTime.now().millisecondsSinceEpoch;
    _sendTo(p.id, {'t': 'answer', 'sdp': ans.sdp, 'g': p.gen, ...me});
  }

  /// Queues a brand-new connection (offerer side), at most one at a time.
  void _queueOffer(Peer p) {
    if (p.building) return;
    p.building = true;
    _serial(() async {
      try {
        if (peers.containsKey(p.id)) await _offerNew(p);
      } finally {
        p.building = false;
      }
    });
  }

  /// Rebuild the connection with [p] (any side may ask; the offerer does it).
  void _rebuild(Peer p) {
    if (_isOfferer(p.id)) {
      _queueOffer(p);
    } else {
      _sendTo(p.id, {'t': 'rebuild', ...me});
    }
  }

  /// Teacher -> late joiner: board pages, current tools, stage and permissions.
  void _syncNewcomer(String id) {
    if (ended || !peers.containsKey(id)) return;
    board.sendFull((m) => _sendTo(id, {...m, ..._lite}));
    for (final m in tools.snapshot()) {
      _sendTo(id, {...m, ..._lite});
    }
    files.sendMetaTo(id);
    _sendTo(id, {'t': 'stage', 'mode': stage, 'chatLocked': chatLocked, ..._lite});
    _sendTo(id, {'t': 'mode', 'mode': mode.id, ..._lite});
  }

  Future<void> _flush(Peer p) async {
    final pc = p.pc;
    if (pc == null) return;
    for (final c in p.pending) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
    p.pending.clear();
  }

  void _applyState(Peer p, Map<String, dynamic> d) {
    p.lastSeen = DateTime.now().millisecondsSinceEpoch;
    if (d['name'] is String) {
      p.name = d['name'] as String;
      attendance[p.id]?.name = p.name;
    }
    if (d['mic'] is bool) p.mic = d['mic'] as bool;
    if (d['cam'] is bool) p.cam = d['cam'] as bool;
    if (d['scr'] is bool) p.screen = d['scr'] as bool;
    if (d['floor'] is bool) p.floor = d['floor'] as bool;
    if (d['hand'] is bool) {
      final h = d['hand'] as bool;
      if (h && !p.hand) p.handAt = DateTime.now().millisecondsSinceEpoch;
      p.hand = h;
    }
    if (!teacher && p.isTeacher && d['mode'] is String && d['mode'] != mode.id) {
      _applyMode(ClassMode.of(d['mode'] as String));
    }
  }

  /// A participant became known (hello / here / ping): make sure we are connected.
  Future<void> _meet(String from, String pname, String prole, Map<String, dynamic> d, {required bool reply}) async {
    final isNew = !peers.containsKey(from);
    if (isNew && peers.length + 1 >= mode.maxPeople && !(prole == 'teacher')) {
      if (teacher) _sendTo(from, {'t': 'full', 'max': mode.maxPeople, ..._lite});
      return;
    }
    final p = _ensurePeer(from, pname, prole);
    _applyState(p, d);
    if (p.pc != null || !mediaOk) return;
    if (_isOfferer(from)) {
      await _offerNew(p);
    } else if (reply) {
      _sendTo(from, {'t': 'here', ...me});
    }
  }

  // ------------------------------------------------------------ incoming
  Future<void> _onMessage(String topic, Map<String, dynamic> d) async {
    if (topic == '$base/mode') {
      if (!teacher && d['mode'] is String) {
        final m = ClassMode.of(d['mode'] as String);
        if (!modeKnown) {
          mode = m;
          modeKnown = true;
        } else if (m.id != mode.id) {
          _applyMode(m);
        }
        _notify();
      }
      return;
    }
    final from = d['from'];
    if (from is! String || from == myId || ended) return;
    final t = d['t'];
    final pname = (d['name'] as String?) ?? 'مهمان';
    final prole = (d['role'] as String?) ?? 'student';
    final fromTeacher = prole == 'teacher';
    peers[from]?.lastSeen = DateTime.now().millisecondsSinceEpoch;

    // High-frequency messages are handled by their own notifiers.
    if (t == 'wb') {
      board.apply(d, from: from, fromName: pname, fromTeacher: fromTeacher);
      return;
    }
    if (t == 'fmeta' || t == 'fchunk' || t == 'freq') {
      final wasNew = t == 'fmeta' && !files.files.containsKey(d['id']);
      files.apply(d, from: from, fromName: pname);
      if (wasNew && files.files.containsKey(d['id'])) {
        chat.add(ChatMsg(pname, '\uD83D\uDCCE فایل فرستاد: ${files.files[d['id']]!.name}', prole, false));
        unread++;
        _notify();
      }
      return;
    }
    if (tools.apply(d, from: from, fromName: pname, fromTeacher: fromTeacher)) return;

    switch (t) {
      case 'hello':
        if (locked && teacher) {
          _sendTo(from, {'t': 'locked'});
          return;
        }
        _serial(() => _meet(from, pname, prole, d, reply: true));
        break;
      case 'here':
        _serial(() => _meet(from, pname, prole, d, reply: false));
        break;
      case 'ping':
        final p = peers[from];
        if (p == null) {
          _serial(() => _meet(from, pname, prole, d, reply: true));
        } else {
          _applyState(p, d);
        }
        break;
      case 'offer':
        _serial(() async {
          final known = peers.containsKey(from);
          if (!known && peers.length + 1 >= mode.maxPeople && prole != 'teacher') return;
          final p = _ensurePeer(from, pname, prole);
          _applyState(p, d);
          if (_isOfferer(from)) {
            // Should not happen (the smaller id offers). Answer only if we have nothing yet.
            if (p.pc != null && p.remoteSet) return;
          }
          await _answer(p, d['sdp'] as String, (d['g'] as num?)?.toInt() ?? 1);
        });
        break;
      case 'answer':
        _serial(() async {
          final p = peers[from];
          if (p == null || p.pc == null) return;
          if (((d['g'] as num?)?.toInt() ?? p.gen) != p.gen) return;
          _applyState(p, d);
          final st = p.pc!.signalingState;
          if (st != RTCSignalingState.RTCSignalingStateHaveLocalOffer) return;
          await p.pc!.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
          p.remoteSet = true;
          await _flush(p);
        });
        break;
      case 'ice':
        _serial(() async {
          final p = peers[from];
          if (p == null) return;
          final g = (d['g'] as num?)?.toInt();
          if (g != null && g != p.gen) return;
          final c = RTCIceCandidate(d['cand'] as String?, d['mid'] as String?, (d['idx'] as num?)?.toInt());
          if (p.remoteSet && p.pc != null) {
            try {
              await p.pc!.addCandidate(c);
            } catch (_) {}
          } else {
            p.pending.add(c);
          }
        });
        break;
      case 'rebuild':
        final p = peers[from];
        if (p != null && _isOfferer(from)) _queueOffer(p);
        break;
      case 'state':
        final p = peers[from];
        if (p != null) _applyState(p, d);
        break;
      case 'chat':
        chat.add(ChatMsg(pname, (d['text'] as String?) ?? '', prole, false));
        unread++;
        break;
      case 'stage':
        if (!fromTeacher) return;
        final m = d['mode'];
        if (m is String) stage = m;
        if (d['chatLocked'] is bool) chatLocked = d['chatLocked'] as bool;
        break;
      case 'mode':
        if (!fromTeacher || teacher) return;
        final m = ClassMode.of(d['mode'] as String?);
        if (!modeKnown) {
          mode = m;
          modeKnown = true;
        } else if (m.id != mode.id) {
          _applyMode(m);
        }
        break;
      case 'bye':
        await _removePeer(from);
        break;
      case 'locked':
        await _end('کلاس توسط استاد قفل شده است.');
        break;
      case 'full':
        await _end('ظرفیت این کلاس (${d['max'] ?? ''} نفر) تکمیل است.');
        break;
      case 'cmd':
        if (!fromTeacher) return;
        final c = d['c'];
        final target = d['target'];
        if (target != null && target != myId) return;
        if (c == 'mute') {
          if (mic) toggleMic();
        } else if (c == 'camoff') {
          if (cam) toggleCam();
        } else if (c == 'lower') {
          if (hand) toggleHand();
        } else if (c == 'floor') {
          _setFloor(d['on'] == true);
        } else if (c == 'end') {
          await _end('استاد کلاس را به پایان رساند.');
        } else if (c == 'kick') {
          await _end('استاد شما را از کلاس خارج کرد.');
        }
        break;
    }
    _notify();
  }

  // ------------------------------------------------------------ health
  void _watchdog() {
    if (ended || !connected) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final p in peers.values.toList()) {
      // gone without "bye" (crash, network loss)
      if (now - p.lastSeen > 75000) {
        _removePeer(p.id);
        continue;
      }
      if (!mediaOk) continue;
      final pc = p.pc;
      if (pc == null) {
        if (_isOfferer(p.id)) _queueOffer(p);
        continue;
      }
      if (!_isOfferer(p.id)) continue;
      // offer not answered
      if (!p.remoteSet && p.negotiatedAt > 0 && now - p.negotiatedAt > 12000) {
        _queueOffer(p);
        continue;
      }
      if (p.troubleSince > 0) {
        final bad = now - p.troubleSince;
        if (bad > 6000 && !p.iceRestarted) {
          p.iceRestarted = true;
          _serial(() => _sendOffer(p, restart: true));
        } else if (bad > 22000) {
          _queueOffer(p);
        }
      }
    }
  }

  Future<void> _removePeer(String id) async {
    final p = peers.remove(id);
    if (p == null) return;
    attendance[id]?.left = DateTime.now().millisecondsSinceEpoch;
    board.lasers.remove(id);
    try {
      await p.pc?.close();
    } catch (_) {}
    try {
      p.renderer.srcObject = null;
      if (p.rendererReady) await p.renderer.dispose();
    } catch (_) {}
    if (teacher) _tuneAll();
    _notify();
  }

  // ------------------------------------------------------------ quality
  /// Video bitrate per connection, from the mode and number of participants.
  int get _videoKbps {
    final n = max(1, peers.length);
    if (sharing) return (2400 / n).clamp(350, 1500).round();
    if (mode.id == 'video') return (1600 / n).clamp(150, 900).round();
    return (2600 / n).clamp(220, 1200).round();
  }

  Future<void> _tune(Peer p) async {
    final s = p.videoSender;
    if (s == null) return;
    try {
      final params = s.parameters;
      final enc = params.encodings;
      if (enc == null || enc.isEmpty) {
        params.encodings = [RTCRtpEncoding(maxBitrate: _videoKbps * 1000)];
      } else {
        for (final e in enc) {
          e.maxBitrate = _videoKbps * 1000;
        }
      }
      await s.setParameters(params);
    } catch (e) {
      debugPrint('tune: $e');
    }
  }

  void _tuneAll() {
    for (final p in peers.values) {
      _tune(p);
    }
  }

  // ------------------------------------------------------------ video slot
  /// Puts [track] into our video slot on every connection (rebuilds where needed).
  Future<void> _setVideoOut(MediaStreamTrack? track) async {
    for (final p in peers.values.toList()) {
      if (p.pc == null) continue;
      final s = p.videoSender;
      if (s != null) {
        try {
          await s.replaceTrack(track);
          continue;
        } catch (e) {
          debugPrint('replaceTrack: $e');
        }
      }
      if (track != null) _rebuild(p);
    }
    _tuneAll();
  }

  Future<void> _setAudioOut(MediaStreamTrack? track) async {
    for (final p in peers.values.toList()) {
      if (p.pc == null) continue;
      final s = p.audioSender;
      if (s != null) {
        try {
          await s.replaceTrack(track);
          continue;
        } catch (_) {}
      }
      if (track != null) _rebuild(p);
    }
  }

  /// Opens the camera (if allowed) and starts sending it.
  Future<bool> _startCamera() async {
    if (!mediaOk || !videoAllowed) return false;
    if (_camTrack != null) return true;
    try {
      final s = await navigator.mediaDevices.getUserMedia({'audio': false, 'video': _videoConstraints()});
      if (s.getVideoTracks().isEmpty) return false;
      final vt = s.getVideoTracks().first;
      final l = local;
      if (l != null) {
        await l.addTrack(vt);
      } else {
        local = s;
      }
      localRenderer.srcObject = local;
      if (!sharing) await _setVideoOut(vt);
      return true;
    } catch (e) {
      AppLog.w('camera: $e');
      return false;
    }
  }

  Future<void> _stopCamera() async {
    final l = local;
    final v = _camTrack;
    if (l == null || v == null) return;
    if (!sharing) await _setVideoOut(null);
    try {
      await l.removeTrack(v);
      await v.stop();
    } catch (_) {}
    try {
      localRenderer.srcObject = l;
    } catch (_) {}
  }

  Future<void> _ensureMic() async {
    if (_micTrack != null || !mediaOk) return;
    try {
      final s = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false
      });
      final at = s.getAudioTracks().isEmpty ? null : s.getAudioTracks().first;
      if (at == null) return;
      final l = local;
      if (l != null) {
        await l.addTrack(at);
      } else {
        local = s;
        localRenderer.srcObject = s;
      }
      await _setAudioOut(at);
    } catch (e) {
      AppLog.w('microphone: $e');
    }
  }

  // ------------------------------------------------------------ mode
  /// Teacher: change how the class is held (everyone follows).
  Future<void> changeMode(ClassMode m) async {
    if (!teacher || m.id == mode.id) return;
    await _applyMode(m);
    _publishMode();
    _send('all', {'t': 'mode', 'mode': m.id, ..._lite});
    _broadcastState();
  }

  Future<void> _applyMode(ClassMode m) async {
    final before = mode;
    mode = m;
    modeKnown = true;
    if (!videoAllowed && _camTrack != null) {
      await _stopCamera();
      cam = false;
    }
    if (!teacher) {
      if (!micAllowed && mic) {
        mic = false;
        _micTrack?.enabled = false;
      }
      if (m.id == 'lecture') {
        floor = false;
      }
      if (before.id != m.id) {
        notice = m.id == 'video'
            ? 'استاد کلاس را «تصویری» کرد؛ می‌توانی دوربینت را روشن کنی.'
            : (m.id == 'lecture' ? 'کلاس «ارائه» شد: برای صحبت دست بلند کن تا استاد اجازه بدهد.' : 'کلاس «صوتی» شد: دوربین‌ها خاموش شدند.');
      }
    } else if (videoAllowed && _camTrack == null && m.id != before.id) {
      cam = await _startCamera();
    }
    status = _readyStatus();
    _tuneAll();
    _broadcastState();
    _notify();
  }

  void _setFloor(bool on) {
    floor = on;
    if (on) {
      if (hand) hand = false;
      if (!mic) {
        _ensureMic().then((_) {
          mic = true;
          _micTrack?.enabled = true;
          _broadcastState();
          _notify();
        });
      }
      notice = 'استاد به تو اجازه صحبت داد \uD83C\uDFA4 — میکروفونت روشن شد.';
    } else {
      if (!mode.studentMicFree && mic) {
        mic = false;
        _micTrack?.enabled = false;
      }
      notice = 'نوبت صحبت تو تمام شد.';
    }
    _broadcastState();
    _notify();
  }

  /// Teacher (lecture mode): give / take the floor.
  void giveFloor(String id, bool on) {
    _send('all', {'t': 'cmd', 'c': 'floor', 'on': on, 'target': id, ...me});
    final p = peers[id];
    if (p != null) {
      p.floor = on;
      if (on) p.hand = false;
    }
    _notify();
  }

  // ------------------------------------------------------------ controls
  void _broadcastState() => _send('all', {'t': 'state', ...me});

  void toggleMic() {
    if (!mic && !micAllowed) {
      notice = 'در کلاس «ارائه» برای صحبت باید دست بلند کنی تا استاد اجازه بدهد.';
      _notify();
      return;
    }
    if (!mic && _micTrack == null) {
      _ensureMic().then((_) {
        mic = _micTrack != null;
        if (!mic) notice = micWarning ?? 'میکروفون در دسترس نیست.';
        _broadcastState();
        _notify();
      });
      return;
    }
    mic = !mic;
    for (final t in local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = mic;
    }
    _broadcastState();
    _notify();
  }

  void toggleCam() {
    if (!cam && !videoAllowed) {
      notice = mode.id == 'audio' ? 'این کلاس «صوتی» است و دوربین خاموش است.' : 'در کلاس «ارائه» فقط تصویر استاد پخش می‌شود.';
      _notify();
      return;
    }
    if (!cam && _camTrack == null) {
      _startCamera().then((ok) {
        cam = ok;
        if (!ok) notice = 'دوربین در دسترس نیست.';
        _broadcastState();
        _notify();
      });
      return;
    }
    cam = !cam;
    for (final t in local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = cam;
    }
    _broadcastState();
    _notify();
  }

  void toggleHand() {
    hand = !hand;
    _broadcastState();
    _notify();
  }

  Future<void> switchCamera() async {
    final v = local?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (v.isNotEmpty) {
      try {
        await Helper.switchCamera(v.first);
      } catch (_) {}
    }
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    try {
      await Helper.setSpeakerphoneOn(speaker);
    } catch (_) {}
    _notify();
  }

  // ------------------------------------------------------------ devices (desktop)
  Future<List<MediaDeviceInfo>> devices(String kind) async {
    try {
      final all = await navigator.mediaDevices.enumerateDevices();
      return all.where((d) => d.kind == kind).toList();
    } catch (_) {
      return <MediaDeviceInfo>[];
    }
  }

  Future<bool> selectCamera(String deviceId) async {
    if (!videoAllowed) return false;
    try {
      final s = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {'deviceId': deviceId, ..._videoConstraints()..remove('facingMode')},
      });
      if (s.getVideoTracks().isEmpty) return false;
      final nt = s.getVideoTracks().first;
      final l = local;
      if (l != null) {
        for (final old in l.getVideoTracks()) {
          await l.removeTrack(old);
          await old.stop();
        }
        await l.addTrack(nt);
        localRenderer.srcObject = l;
      } else {
        local = s;
        localRenderer.srcObject = s;
      }
      cam = true;
      nt.enabled = true;
      if (!sharing) await _setVideoOut(nt);
      _broadcastState();
      _notify();
      return true;
    } catch (e) {
      debugPrint('camera select: $e');
      return false;
    }
  }

  Future<void> selectMic(String deviceId) async {
    try {
      await Helper.selectAudioInput(deviceId);
    } catch (e) {
      debugPrint('mic select: $e');
    }
  }

  Future<void> selectSpeaker(String deviceId) async {
    try {
      await Helper.selectAudioOutput(deviceId);
    } catch (e) {
      debugPrint('speaker select: $e');
    }
  }

  // ------------------------------------------------------------ screen share (desktop)
  Future<bool> startShare(DesktopCapturerSource src) async {
    try {
      final s = await navigator.mediaDevices.getDisplayMedia({
        'video': {
          'deviceId': {'exact': src.id},
          'mandatory': {'frameRate': 15.0},
        },
        'audio': false,
      });
      if (s.getVideoTracks().isEmpty) return false;
      screenStream = s;
      screenRenderer.srcObject = s;
      sharing = true;
      await _setVideoOut(s.getVideoTracks().first);
      _broadcastState();
      _notify();
      return true;
    } catch (e) {
      debugPrint('share: $e');
      return false;
    }
  }

  Future<void> stopShare() async {
    final s = screenStream;
    sharing = false;
    screenStream = null;
    await _setVideoOut(_camTrack);
    try {
      screenRenderer.srcObject = null;
      for (final t in s?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await s?.dispose();
    } catch (_) {}
    _broadcastState();
    _notify();
  }

  // ------------------------------------------------------------ chat
  void sendChat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    if (chatLocked && !teacher) return;
    chat.add(ChatMsg(name, t, role, true));
    _send('all', {'t': 'chat', 'text': t, ...me});
    _notify();
  }

  void markRead() {
    unread = 0;
    _notify();
  }

  // ------------------------------------------------------------ teacher commands
  void muteAll() => _send('all', {'t': 'cmd', 'c': 'mute', ...me});
  void camsOffAll() => _send('all', {'t': 'cmd', 'c': 'camoff', ...me});
  void lowerAll() {
    _send('all', {'t': 'cmd', 'c': 'lower', ...me});
    for (final p in peers.values) {
      p.hand = false;
    }
    _notify();
  }

  void mutePeer(String id) {
    final p = peers[id];
    if (p != null && p.floor) giveFloor(id, false);
    _send('all', {'t': 'cmd', 'c': 'mute', 'target': id, ...me});
  }

  void lowerHand(String id) {
    _send('all', {'t': 'cmd', 'c': 'lower', 'target': id, ...me});
    peers[id]?.hand = false;
    _notify();
  }

  void kick(String id) {
    _send('all', {'t': 'cmd', 'c': 'kick', 'target': id, ...me});
    _removePeer(id);
  }

  void toggleLock() {
    locked = !locked;
    _notify();
  }

  void setStage(String mode) {
    stage = mode;
    if (teacher) _send('all', {'t': 'stage', 'mode': mode, 'chatLocked': chatLocked, ..._lite});
    _notify();
  }

  void toggleChatLock() {
    chatLocked = !chatLocked;
    _send('all', {'t': 'stage', 'mode': stage, 'chatLocked': chatLocked, ..._lite});
    _notify();
  }

  /// CSV attendance sheet (UTF-8 with BOM so Excel shows Persian correctly).
  String attendanceCsv() {
    String fmt(int ms) {
      if (ms <= 0) return '';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      String two(int v) => v.toString().padLeft(2, '0');
      return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
    }

    final buf = StringBuffer('\uFEFFname,role,joined,left,minutes\n');
    final rows = attendance.values.toList()..sort((a, b) => a.joined.compareTo(b.joined));
    for (final r in rows) {
      final n = r.name.replaceAll(',', ' ');
      buf.writeln('$n,${r.role == 'teacher' ? 'teacher' : 'student'},${fmt(r.joined)},${fmt(r.left)},${r.minutes}');
    }
    return buf.toString();
  }

  void endForAll() {
    _send('all', {'t': 'cmd', 'c': 'end', ...me});
    mq.clearRetained('$base/mode');
    _end('کلاس پایان یافت.');
  }

  Future<void> _end(String reason) async {
    if (ended) return;
    ended = true;
    endedReason = reason;
    _notify();
  }

  Future<void> leave() async {
    _ping?.cancel();
    _watch?.cancel();
    if (mq.isConnected) _send('all', {'t': 'bye', 'from': myId});
    await Future.delayed(const Duration(milliseconds: 300));
    await _sub?.cancel();
    mq.close();
    for (final id in peers.keys.toList()) {
      await _removePeer(id);
    }
    try {
      for (final t in screenStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await screenStream?.dispose();
    } catch (_) {}
    try {
      for (final t in local?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await local?.dispose();
      await _slotStream?.dispose();
    } catch (_) {}
    try {
      localRenderer.srcObject = null;
      await localRenderer.dispose();
      screenRenderer.srcObject = null;
      await screenRenderer.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    board.dispose();
    tools.dispose();
    files.dispose();
    super.dispose();
  }
}
