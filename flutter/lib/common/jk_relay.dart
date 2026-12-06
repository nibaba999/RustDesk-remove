// Jakarta: choosing the relay server (hbbr) for outgoing connections.
//
// The relay is only used when a direct connection between the phone and the
// computer cannot be made. The phone picks the relay and names it in its
// relay request ("jk-relay" option, read by src/client.rs); the computer
// joins whichever relay the request names. If the chosen relay fails, the
// client falls back to the relay the ID server offered.
//
// Modes:
//   auto    probe every enabled relay and take the best one, preferring
//           relays in the same region as the phone's network
//   manual  always use the relay the user picked
//   server  leave it to the ID server (stock RustDesk behaviour)

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/model.dart';
import '../models/platform_model.dart';

const kJkRelayPort = 21117;

/// The built-in ID server's public key (also in libs/hbb_common config.rs).
/// A relay without its own key is logged in to with this.
const kJkDefaultKey = 'Oozfe3lNU3bSETwvwruxSqQVs5jjzE50ZlKRZcNjx+4=';

/// Result of logging in to a relay with its key.
class JkVerify {
  /// 'ok'; 'key' (refused: wrong key); 'notrelay' (the port takes the login
  /// but never pairs two sides: usually the ID server's port); 'down'.
  final String state;
  final int? ms;

  /// Set when the given port was wrong and this port is the real relay.
  final int? fixedPort;
  final DateTime at;
  JkVerify(this.state, [this.ms, this.fixedPort]) : at = DateTime.now();
  bool get ok => state == 'ok';
  String get label => state == 'ok'
      ? fixedPort != null
          ? '可用（$ms ms）。原端口是 ID 服务器的，已自动改成中继端口 $fixedPort'
          : '可用（$ms ms）'
      : state == 'key'
          ? '密钥不对'
          : state == 'notrelay'
              ? '这个端口不是中继（像是 ID 服务器端口），请填中继 hbbr 的端口'
              : '连不上';
}

class JkRelay {
  String id;
  String name;
  String host;
  int port;
  String region; // 'cn' or 'intl'
  String key; // the relay's own key; '' = the ID server's
  bool builtin;
  bool enabled;

  JkRelay({
    required this.id,
    required this.name,
    required this.host,
    this.port = kJkRelayPort,
    this.region = 'intl',
    this.key = '',
    this.builtin = false,
    this.enabled = true,
  });

  String get addr => '$host:$port';

  /// What the app hands to the connection: "host:port#k=KEY" when the relay
  /// has its own key (both sides then log in to it with that key).
  String get spec => key.isEmpty ? addr : '$addr#k=$key';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'region': region,
        if (key.isNotEmpty) 'key': key,
        'enabled': enabled,
      };

  static JkRelay fromJson(Map<String, dynamic> m) => JkRelay(
        id: m['id'] ?? '',
        name: m['name'] ?? '',
        host: m['host'] ?? '',
        port: (m['port'] as num?)?.toInt() ?? kJkRelayPort,
        region: m['region'] == 'cn' ? 'cn' : 'intl',
        key: (m['key'] ?? '').toString().trim(),
        enabled: m['enabled'] != false,
      );
}

class JkProbe {
  final int? ms; // median connect time, null if unreachable
  final int jitter;
  final double loss; // 0..1
  final DateTime at;
  JkProbe(this.ms, this.jitter, this.loss) : at = DateTime.now();

  bool get ok => ms != null;
}

String jkRegionLabel(String r) => r == 'cn' ? '国内' : '海外';

class JkRelayManager extends ChangeNotifier {
  JkRelayManager._();
  static final JkRelayManager instance = JkRelayManager._();

  static const _kList = 'jk-relays';
  static const _kMode = 'jk-relay-mode';
  static const _kManual = 'jk-relay-manual';
  static const _kBuiltinOff = 'jk-relay-builtin-off';

  /// Relays that ship with the app.
  static List<JkRelay> get builtins => [
        JkRelay(
            id: 'default',
            name: '默认服务器',
            host: '47.76.142.81',
            region: 'intl',
            builtin: true),
      ];

  final List<JkRelay> relays = [];
  final Map<String, JkProbe> probes = {};
  final Map<String, JkVerify> verifies = {};
  String mode = 'auto';
  /// 'direct' = try a direct connection first (default); 'relay' = always
  /// go through a relay.
  String strategy = 'direct';
  String manualId = 'default';
  String? myRegion; // phone's network region, 'cn' / 'intl'
  JkRelay? best;
  DateTime? probedAt;
  bool probing = false;
  bool _loaded = false;
  Future<void>? _running;

  void load() {
    if (_loaded) return;
    _loaded = true;
    relays.clear();
    final off = bind.mainGetLocalOption(key: _kBuiltinOff).split(',');
    for (final b in builtins) {
      b.enabled = !off.contains(b.id);
      relays.add(b);
    }
    try {
      final raw = bind.mainGetLocalOption(key: _kList);
      if (raw.isNotEmpty) {
        for (final m in (jsonDecode(raw) as List)) {
          final r = JkRelay.fromJson(Map<String, dynamic>.from(m));
          if (r.host.isNotEmpty && !relays.any((x) => x.id == r.id)) {
            relays.add(r);
          }
        }
      }
    } catch (_) {}
    final m = bind.mainGetLocalOption(key: _kMode);
    mode = ['auto', 'manual', 'server'].contains(m) ? m : 'auto';
    final id = bind.mainGetLocalOption(key: _kManual);
    if (id.isNotEmpty) manualId = id;
    strategy =
        bind.mainGetLocalOption(key: _kStrategy) == 'relay' ? 'relay' : 'direct';
  }

  static const _kStrategy = 'jk-relay-strategy';

  Future<void> setStrategy(String v) async {
    strategy = v == 'relay' ? 'relay' : 'direct';
    await bind.mainSetLocalOption(key: _kStrategy, value: strategy);
    await apply();
    notifyListeners();
  }

  // ------------------------------------------------- per device line

  /// '' (follow the defaults), 'direct', 'relay' (any relay, no direct
  /// attempt) or 'r:<relay id>' (that relay, no direct attempt).
  static String lineOf(String peerId) =>
      peerId.isEmpty ? '' : bind.mainGetLocalOption(key: 'jk-line-$peerId');

  static Future<void> setLine(String peerId, String line) =>
      bind.mainSetLocalOption(key: 'jk-line-$peerId', value: line);

  String lineLabel(String line) {
    if (line == 'direct') return '直连优先';
    if (line == 'relay') return '只走中继';
    if (line.startsWith('r:')) {
      return '指定中继：${byId(line.substring(2))?.name ?? '已删除'}';
    }
    return '跟随默认（${strategy == 'relay' ? '只走中继' : '直连优先'}）';
  }

  // ------------------------------------------------- verify (login with key)

  /// Checks the relay the way a real connection uses it: two sides log in
  /// with the same session id and key, and bytes sent by one must reach the
  /// other. A wrong key gets the connection closed at once; an ID server
  /// (hbbs) port takes the login but never pairs, so it is told apart too.
  static Future<JkVerify> verifyRelay(JkRelay r) async {
    final v = await _pairTest(r.host, r.port, _keyOf(r));
    if (v.state == 'notrelay') {
      // Common slip: the ID server's port (hbbs, 21116 / x) instead of the
      // relay's, which is the next one (hbbr, 21117 / x+1).
      final next = await _pairTest(r.host, r.port + 1, _keyOf(r));
      if (next.ok) return JkVerify('ok', next.ms, r.port + 1);
    }
    return v;
  }

  static String _keyOf(JkRelay r) {
    var key = r.key;
    if (key.isEmpty) key = bind.mainGetOptionSync(key: 'key');
    if (key.isEmpty) key = kJkDefaultKey;
    return key;
  }

  static Future<JkVerify> _pairTest(String host, int port, String key) async {
    final uuid = _uuid();
    final sw = Stopwatch()..start();
    Socket a;
    try {
      a = await Socket.connect(host, port,
          timeout: const Duration(milliseconds: 2500));
    } catch (_) {
      return JkVerify('down');
    }
    final ms = max(1, sw.elapsedMilliseconds);
    Socket? b;
    try {
      final aClosed = Completer<void>();
      a.listen((_) {}, onDone: () {
        if (!aClosed.isCompleted) aClosed.complete();
      }, onError: (_) {
        if (!aClosed.isCompleted) aClosed.complete();
      }, cancelOnError: true);
      a.add(_relayLogin(key, uuid));
      await a.flush();
      // A wrong key is refused at once.
      try {
        await aClosed.future.timeout(const Duration(milliseconds: 1200));
        return JkVerify('key', ms);
      } on TimeoutException catch (_) {}
      b = await Socket.connect(host, port,
          timeout: const Duration(milliseconds: 2500));
      final got = Completer<bool>();
      final probe = utf8.encode('jk-pair-$uuid');
      final buf = <int>[];
      b.listen((d) {
        buf.addAll(d);
        if (!got.isCompleted &&
            utf8.decode(buf, allowMalformed: true).contains('jk-pair-$uuid')) {
          got.complete(true);
        }
      }, onDone: () {
        if (!got.isCompleted) got.complete(false);
      }, onError: (_) {
        if (!got.isCompleted) got.complete(false);
      }, cancelOnError: true);
      b.add(_relayLogin(key, uuid));
      await b.flush();
      await Future.delayed(const Duration(milliseconds: 400));
      if (aClosed.isCompleted) return JkVerify('notrelay', ms);
      a.add(probe);
      await a.flush();
      final paired = await got.future
          .timeout(const Duration(milliseconds: 3000), onTimeout: () => false);
      return paired ? JkVerify('ok', ms) : JkVerify('notrelay', ms);
    } catch (_) {
      return JkVerify('notrelay', ms);
    } finally {
      a.destroy();
      b?.destroy();
    }
  }

  static String _uuid() {
    final rnd = Random();
    return List.generate(32, (_) => rnd.nextInt(16).toRadixString(16)).join();
  }

  static List<int> _varint(int v) {
    final out = <int>[];
    while (v >= 0x80) {
      out.add((v & 0x7f) | 0x80);
      v >>= 7;
    }
    out.add(v);
    return out;
  }

  static List<int> _pbStr(int field, String v) {
    final b = utf8.encode(v);
    return [..._varint((field << 3) | 2), ..._varint(b.length), ...b];
  }

  /// RendezvousMessage{request_relay: RequestRelay{uuid, licence_key}} in
  /// RustDesk's length-prefixed framing.
  static List<int> _relayLogin(String key, String uuid) {
    final rr = [..._pbStr(2, 'jk-verify-$uuid'), ..._pbStr(6, key)];
    final msg = [..._varint((18 << 3) | 2), ..._varint(rr.length), ...rr];
    final n = msg.length;
    final List<int> head;
    if (n <= 0x3F) {
      head = [n << 2];
    } else if (n <= 0x3FFF) {
      final v = (n << 2) | 1;
      head = [v & 0xff, (v >> 8) & 0xff];
    } else {
      final v = (n << 2) | 2;
      head = [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff];
    }
    return [...head, ...msg];
  }

  Future<JkVerify> verify(JkRelay r) async {
    final v = await verifyRelay(r);
    if (v.ok && v.fixedPort != null) {
      r.port = v.fixedPort!;
      await upsert(r);
    }
    verifies[r.id] = v;
    _pickBest();
    notifyListeners();
    return v;
  }

  // ------------------------------------------------- share codes

  static const _kSharePrefix = 'JKR1:';

  /// The user's own relays (with keys) as one line to paste elsewhere.
  String exportCode() {
    final list = relays
        .where((r) => !r.builtin)
        .map((r) => {
              'name': r.name,
              'host': r.host,
              'port': r.port,
              'region': r.region,
              if (r.key.isNotEmpty) 'key': r.key,
            })
        .toList();
    return _kSharePrefix + base64Url.encode(utf8.encode(jsonEncode(list)));
  }

  /// Adds the relays in a share code; returns how many were new.
  Future<int> importCode(String code) async {
    load();
    code = code.trim();
    final i = code.indexOf(_kSharePrefix);
    if (i < 0) throw const FormatException('不是中继分享码');
    var body = code.substring(i + _kSharePrefix.length).trim();
    body = body.split(RegExp(r'\s')).first;
    final list = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(body))))
        as List;
    var added = 0;
    for (final m in list) {
      final r = JkRelay.fromJson(Map<String, dynamic>.from(m));
      if (r.host.isEmpty) continue;
      final same = relays.indexWhere((x) => x.addr == r.addr);
      if (same >= 0) {
        if (!relays[same].builtin && r.key.isNotEmpty) relays[same].key = r.key;
        continue;
      }
      r.id = 'c${DateTime.now().microsecondsSinceEpoch}$added';
      relays.add(r);
      added++;
    }
    await _save();
    notifyListeners();
    unawaited(probeAll());
    return added;
  }

  Future<void> _save() async {
    await bind.mainSetLocalOption(
        key: _kList,
        value: jsonEncode(
            relays.where((r) => !r.builtin).map((r) => r.toJson()).toList()));
    await bind.mainSetLocalOption(
        key: _kBuiltinOff,
        value: relays
            .where((r) => r.builtin && !r.enabled)
            .map((r) => r.id)
            .join(','));
    await bind.mainSetLocalOption(key: _kMode, value: mode);
    await bind.mainSetLocalOption(key: _kManual, value: manualId);
  }

  Future<void> setMode(String m) async {
    mode = m;
    await _save();
    await apply();
    notifyListeners();
  }

  Future<void> setManual(String id) async {
    manualId = id;
    mode = 'manual';
    await _save();
    await apply();
    notifyListeners();
  }

  Future<void> upsert(JkRelay r) async {
    final i = relays.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      relays[i] = r;
    } else {
      relays.add(r);
    }
    probes.remove(r.id);
    await _save();
    notifyListeners();
    unawaited(probeAll());
  }

  Future<void> remove(JkRelay r) async {
    if (r.builtin) return;
    relays.removeWhere((x) => x.id == r.id);
    probes.remove(r.id);
    if (manualId == r.id) manualId = 'default';
    await _save();
    await apply();
    notifyListeners();
  }

  Future<void> setEnabled(JkRelay r, bool on) async {
    r.enabled = on;
    await _save();
    _pickBest();
    await apply();
    notifyListeners();
  }

  /// Lower is better. Unreachable relays get no score.
  double? score(JkRelay r) {
    final v = verifies[r.id];
    if (v != null && !v.ok) return null;
    final p = probes[r.id];
    if (p == null || !p.ok) return null;
    var s = p.ms! + p.jitter * 0.5 + p.loss * 400;
    // Same-region relays are preferred: domestic phone -> domestic relay.
    if (myRegion != null && r.region == myRegion) s *= 0.8;
    return s;
  }

  void _pickBest() {
    JkRelay? b;
    double? bs;
    for (final r in relays.where((r) => r.enabled)) {
      final s = score(r);
      if (s == null) continue;
      if (bs == null || s < bs) {
        b = r;
        bs = s;
      }
    }
    best = b;
  }

  /// Measure every enabled relay, and work out where the phone is.
  Future<void> probeAll() {
    return _running ??= _probeAll().whenComplete(() => _running = null);
  }

  Future<void> _probeAll() async {
    load();
    probing = true;
    notifyListeners();
    try {
      final list = relays.where((r) => r.enabled).toList();
      var fixed = false;
      final results = await Future.wait([
        _detectRegion(),
        ...list.map((r) => _probe(r.host, r.port)),
        ...list.map((r) => verifyRelay(r)),
      ]);
      myRegion = results[0] as String?;
      for (var i = 0; i < list.length; i++) {
        probes[list[i].id] = results[i + 1] as JkProbe;
        final v = results[i + 1 + list.length] as JkVerify;
        verifies[list[i].id] = v;
        if (v.ok && v.fixedPort != null) {
          // The ID server's port was entered; keep the real relay port.
          list[i].port = v.fixedPort!;
          fixed = true;
        }
      }
      if (fixed) await _save();
      probedAt = DateTime.now();
      _pickBest();
    } finally {
      probing = false;
      notifyListeners();
    }
  }

  static Future<int?> _connectMs(String host, int port, Duration timeout) async {
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      final ms = sw.elapsedMilliseconds;
      s.destroy();
      return max(1, ms);
    } catch (_) {
      return null;
    }
  }

  /// Probes [host]:[port] (4 TCP connects): median time, jitter, loss.
  static Future<JkProbe> probeAddr(String host, int port) => _probe(host, port);

  /// The relay this phone used for its last relayed connection.
  JkRelay? get lastUsedRelay {
    load();
    final addr = bind.mainGetOptionSync(key: 'jk-relay-used');
    if (addr.isEmpty) return null;
    for (final r in relays) {
      if (r.addr == addr || r.host == addr) return r;
    }
    final i = addr.lastIndexOf(':');
    final host = i > 0 ? addr.substring(0, i) : addr;
    final port = i > 0 ? int.tryParse(addr.substring(i + 1)) ?? kJkRelayPort : kJkRelayPort;
    return JkRelay(id: '', name: host, host: host, port: port);
  }

  static Future<JkProbe> _probe(String host, int port) async {
    const n = 4;
    final ok = <int>[];
    for (var i = 0; i < n; i++) {
      final ms = await _connectMs(host, port, const Duration(milliseconds: 1500));
      if (ms != null) ok.add(ms);
    }
    if (ok.isEmpty) return JkProbe(null, 0, 1);
    ok.sort();
    final median = ok[ok.length ~/ 2];
    // The slowest sample often carries DNS / route warm-up; leave it out of
    // the jitter when there are enough samples.
    final hi = ok.length >= 3 ? ok[ok.length - 2] : ok.last;
    return JkProbe(median, hi - ok.first, (n - ok.length) / n);
  }

  /// 'cn' when the phone is on a mainland China network, else 'intl'.
  /// Overseas sites are usually blocked or slow from the mainland, domestic
  /// ones fast; the time zone breaks ties.
  static Future<String?> _detectRegion() async {
    const t = Duration(milliseconds: 1500);
    final r = await Future.wait([
      _connectMs('www.baidu.com', 443, t),
      _connectMs('www.google.com', 443, t),
    ]);
    final cn = r[0], intl = r[1];
    if (cn != null && intl == null) return 'cn';
    if (intl != null && cn == null) return 'intl';
    if (cn != null && intl != null) {
      if (intl < 60 && cn > 120) return 'intl';
      if (cn < 60 && intl > 150) return 'cn';
    }
    final tz = DateTime.now().timeZoneOffset.inHours;
    return tz == 8 ? 'cn' : 'intl';
  }

  JkRelay? byId(String id) {
    for (final r in relays) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// The relay the next connection will ask for, or null for "let the ID
  /// server decide".
  JkRelay? get target {
    switch (mode) {
      case 'manual':
        return byId(manualId);
      case 'auto':
        return best;
      default:
        return null;
    }
  }

  /// Usable relays, best first.
  List<JkRelay> ranked() {
    final list = relays.where((r) => r.enabled && score(r) != null).toList();
    list.sort((a, b) => score(a)!.compareTo(score(b)!));
    return list;
  }

  /// Hands the connection its relays (in order, with keys) and whether to
  /// skip the direct attempt, for [peerId]'s line or the defaults.
  Future<void> apply([String peerId = '']) async {
    final line = lineOf(peerId);
    var force = strategy == 'relay';
    List<JkRelay> cands;
    if (line.startsWith('r:')) {
      final r = byId(line.substring(2));
      cands = r == null ? [] : [r];
      force = true;
    } else {
      if (line == 'direct') force = false;
      if (line == 'relay') force = true;
      switch (mode) {
        case 'manual':
          final r = byId(manualId);
          cands = r == null ? [] : [r];
          break;
        case 'auto':
          cands = ranked().take(3).toList();
          if (cands.isEmpty && best != null) cands = [best!];
          break;
        default:
          cands = [];
      }
    }
    await bind.mainSetOption(
        key: 'jk-relay', value: cands.map((r) => r.spec).join(';'));
    await bind.mainSetOption(key: 'jk-force-relay', value: force ? 'Y' : '');
  }

  /// Switches a running session to [line] and reconnects.
  Future<void> switchLine(FFI ffi, String line) async {
    final id = ffi.id;
    await setLine(id, line);
    load();
    if (line == 'relay' || line.startsWith('r:') || mode == 'auto') {
      try {
        await probeAll().timeout(const Duration(milliseconds: 2500));
      } catch (_) {}
    }
    await apply(id);
    final force = bind.mainGetOptionSync(key: 'jk-force-relay') == 'Y';
    await bind.mainSetOption(key: 'jk-line-switch', value: 'Y');
    ffi.ffiModel.reconnect(ffi.dialogManager, ffi.sessionId, force);
    Future.delayed(const Duration(seconds: 5),
        () => bind.mainSetOption(key: 'jk-line-switch', value: ''));
  }

  /// Called right before a connection starts.
  Future<void> prepare([String peerId = '']) async {
    load();
    if (mode == 'auto' || lineOf(peerId).isNotEmpty) {
      final age = probedAt == null
          ? null
          : DateTime.now().difference(probedAt!);
      if (age == null || age > const Duration(minutes: 2)) {
        try {
          await probeAll().timeout(const Duration(milliseconds: 2500));
        } catch (_) {}
      }
    }
    await apply(peerId);
  }

  String get lastUsed => bind.mainGetOptionSync(key: 'jk-relay-used');
}

/// Settings page: relay list, latency, auto / manual choice, custom relays.
class JkRelayPage extends StatefulWidget {
  const JkRelayPage({Key? key}) : super(key: key);

  @override
  State<JkRelayPage> createState() => _JkRelayPageState();
}

class _JkRelayPageState extends State<JkRelayPage> {
  final m = JkRelayManager.instance;

  @override
  void initState() {
    super.initState();
    m.load();
    m.addListener(_changed);
    m.probeAll();
  }

  @override
  void dispose() {
    m.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  String _lastUsedName() {
    final used = m.lastUsed;
    if (used.isEmpty) return '还没有经过中继的连接';
    for (final r in m.relays) {
      if (r.addr == used) return r.name;
    }
    return used;
  }

  Widget _latency(JkRelay r) {
    final p = m.probes[r.id];
    if (!r.enabled) {
      return const Text('已停用', style: TextStyle(color: Colors.grey));
    }
    if (p == null) {
      return Text(m.probing ? '测速中…' : '未测速',
          style: const TextStyle(color: Colors.grey));
    }
    if (!p.ok) {
      return const Text('连不上', style: TextStyle(color: Colors.red));
    }
    final v = m.verifies[r.id];
    if (v != null && !v.ok) {
      return Text(v.label, style: const TextStyle(color: Colors.red));
    }
    final ms = p.ms!;
    final c = ms < 80
        ? Colors.green
        : ms < 200
            ? Colors.orange
            : Colors.red;
    final extra = [
      if (p.jitter > 30) '抖动 ${p.jitter}ms',
      if (p.loss > 0) '丢失 ${(p.loss * 100).round()}%',
    ].join('  ');
    return Text('$ms ms${extra.isEmpty ? '' : '  $extra'}',
        style: TextStyle(color: c, fontWeight: FontWeight.w600));
  }

  Widget _modeButtons() {
    Widget b(String value, String label) {
      final on = m.mode == value;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: on
              ? FilledButton(
                  onPressed: () => m.setMode(value), child: Text(label))
              : OutlinedButton(
                  onPressed: () => m.setMode(value), child: Text(label)),
        ),
      );
    }

    return Row(children: [
      b('auto', '自动选择'),
      b('manual', '手动指定'),
      b('server', '服务器分配'),
    ]);
  }

  String _modeHint() {
    switch (m.mode) {
      case 'auto':
        final b = m.best;
        if (m.probing && b == null) return '正在测速…';
        if (b == null) return '没有可用的中继，将由服务器分配';
        final p = m.probes[b.id];
        return '当前选用：${b.name}（${p?.ms ?? '-'} ms）';
      case 'manual':
        final r = m.byId(m.manualId);
        return r == null ? '请在下面点选一个服务器' : '固定使用：${r.name}';
      default:
        return '由 ID 服务器分配中继（原版行为）';
    }
  }

  Future<void> _edit([JkRelay? r]) async {
    final name = TextEditingController(text: r?.name ?? '');
    final host = TextEditingController(
        text: r == null
            ? ''
            : (r.port == kJkRelayPort ? r.host : '${r.host}:${r.port}'));
    var region = r?.region ?? (m.myRegion ?? 'cn');
    final key = TextEditingController(text: r?.key ?? '');
    String? err;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(r == null ? '添加中继服务器' : '编辑中继服务器'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: '名称（如：上海）')),
            TextField(
                controller: host,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                    labelText: '地址',
                    hintText: 'IP 或域名:中继端口（默认 21117，不是 ID 服务器的 21116）',
                    errorText: err)),
            TextField(
                controller: key,
                decoration: const InputDecoration(
                    labelText: '密钥（Key）',
                    hintText: '中继设了 -k 密钥就填；和 ID 服务器同一密钥可留空',
                    helperText: '就是以往在 RustDesk「ID/中继服务器」里填的 Key',
                    helperMaxLines: 2)),
            const SizedBox(height: 12),
            Row(children: [
              const Text('所在地区'),
              const SizedBox(width: 12),
              ChoiceChip(
                  label: const Text('国内'),
                  selectedColor: Colors.blue.shade200,
                  selected: region == 'cn',
                  onSelected: (_) => setD(() => region = 'cn')),
              const SizedBox(width: 8),
              ChoiceChip(
                  label: const Text('海外'),
                  selectedColor: Colors.blue.shade200,
                  selected: region == 'intl',
                  onSelected: (_) => setD(() => region = 'intl')),
            ]),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () {
                  final parsed = _parseHost(host.text);
                  if (parsed == null) {
                    setD(() => err = '地址格式不对');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('保存')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final parsed = _parseHost(host.text)!;
    await m.upsert(JkRelay(
      id: r?.id ?? 'c${DateTime.now().millisecondsSinceEpoch}',
      name: name.text.trim().isEmpty ? parsed.$1 : name.text.trim(),
      host: parsed.$1,
      port: parsed.$2,
      region: region,
      key: key.text.trim(),
      enabled: r?.enabled ?? true,
    ));
    final saved2 = m.relays.lastWhere((x) => x.host == parsed.$1 && x.port == parsed.$2);
    final v = await m.verify(saved2);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${saved2.name}：${v.label}')));
    }
  }

  static (String, int)? _parseHost(String s) {
    s = s.trim();
    if (s.isEmpty || s.contains(' ') || s.contains('/')) return null;
    var host = s;
    var port = kJkRelayPort;
    final i = s.lastIndexOf(':');
    if (i > 0 && !s.substring(0, i).contains(':')) {
      final p = int.tryParse(s.substring(i + 1));
      if (p == null || p <= 0 || p > 65535) return null;
      host = s.substring(0, i);
      port = p;
    }
    return host.isEmpty ? null : (host, port);
  }

  Future<void> _actions(JkRelay r) async {
    final a = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.verified_outlined),
              title: const Text('验证（用密钥登录一次）'),
              onTap: () => Navigator.pop(ctx, 'verify')),
          ListTile(
              leading: const Icon(Icons.push_pin_outlined),
              title: const Text('固定使用这个服务器'),
              onTap: () => Navigator.pop(ctx, 'pin')),
          ListTile(
              leading: Icon(r.enabled
                  ? Icons.pause_circle_outline
                  : Icons.play_circle_outline),
              title: Text(r.enabled ? '停用（自动选择时跳过）' : '启用'),
              onTap: () => Navigator.pop(ctx, 'toggle')),
          if (!r.builtin)
            ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑'),
                onTap: () => Navigator.pop(ctx, 'edit')),
          if (!r.builtin)
            ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('删除', style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.pop(ctx, 'delete')),
        ]),
      ),
    );
    switch (a) {
      case 'verify':
        final v = await m.verify(r);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('${r.name}：${v.label}')));
        }
        break;
      case 'pin':
        await m.setManual(r.id);
        break;
      case 'toggle':
        await m.setEnabled(r, !r.enabled);
        break;
      case 'edit':
        await _edit(r);
        break;
      case 'delete':
        await m.remove(r);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('中继服务器'),
        actions: [
          IconButton(
            tooltip: '教程',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const JkRelayHelpPage())),
          ),
          PopupMenuButton<String>(
            tooltip: '分享 / 导入',
            icon: const Icon(Icons.share_outlined),
            onSelected: (v) => v == 'export' ? _export() : _import(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: Text('复制分享码（含密钥）')),
              PopupMenuItem(value: 'import', child: Text('从剪贴板导入分享码')),
            ],
          ),
          IconButton(
            tooltip: '重新测速',
            icon: m.probing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.speed),
            onPressed: m.probing ? null : () => m.probeAll(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('添加自己的服务器'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          Text('连接方式', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          Row(children: [
            for (final (v, label) in const [
              ('direct', '直连优先'),
              ('relay', '只走中继')
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: m.strategy == v
                      ? FilledButton(
                          onPressed: () => m.setStrategy(v),
                          child: Text(label))
                      : OutlinedButton(
                          onPressed: () => m.setStrategy(v),
                          child: Text(label)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          Text('走中继时用哪台', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          _modeButtons(),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_modeHint(),
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                      '本机网络：${m.myRegion == null ? '检测中…' : jkRegionLabel(m.myRegion!)}'
                      '    上次中继：${_lastUsedName()}',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final r in m.relays)
            Card(
              child: ListTile(
                leading: m.mode == 'manual'
                    ? Radio<String>(
                        value: r.id,
                        groupValue: m.manualId,
                        onChanged: (_) => m.setManual(r.id))
                    : Icon(
                        m.mode == 'auto' && m.best?.id == r.id
                            ? Icons.check_circle
                            : Icons.dns_outlined,
                        color: m.mode == 'auto' && m.best?.id == r.id
                            ? Colors.green
                            : null),
                title: Row(children: [
                  Flexible(
                      child: Text(r.name, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 6),
                  _chip(jkRegionLabel(r.region)),
                  if (!r.builtin) ...[
                    const SizedBox(width: 4),
                    _chip('自定义'),
                  ],
                ]),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${r.builtin ? '内置' : r.addr}'
                        '${r.key.isEmpty ? '' : '  · 有独立密钥'}'
                        '${m.verifies[r.id]?.ok == true ? '  · 已验证' : ''}',
                        style: theme.textTheme.bodySmall),
                    _latency(r),
                  ],
                ),
                trailing: IconButton(
                    icon: const Icon(Icons.more_vert),
                    onPressed: () => _actions(r)),
                onTap: () => m.mode == 'manual'
                    ? m.setManual(r.id)
                    : _actions(r),
                onLongPress: () => _actions(r),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            '说明\n'
            '• 直连优先：先试直连（含 IPv6），不通再走中继；只走中继：跳过直连。\n'
            '• 自动选择：测各服务器的延迟、丢包并用密钥验证，优先同一地区（国内/海外），按顺序最多试 3 台。\n'
            '• 手动指定：严格用选中的那台，连不上才退回服务器分配的中继。\n'
            '• 自己的中继（hbbr，开放 TCP 21117）：设了 -k 密钥就把密钥填上，被控端会用同一个密钥登录（被控端需也是 Jakarta Desk）。\n'
            '• 每台电脑可以单独设线路：设备列表长按 →「连接线路」；远程中可随时「切换线路」。\n'
            '• 分享码包含密钥，只发给信任的人。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _export() async {
    final code = m.exportCode();
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('分享码已复制（含密钥），发给要用的人，对方在这里「导入」')));
    }
  }

  Future<void> _import() async {
    final data = await Clipboard.getData('text/plain');
    String msg;
    try {
      final n = await m.importCode(data?.text ?? '');
      msg = n > 0 ? '已导入 $n 个中继服务器，正在验证…' : '没有新的服务器（已存在的已更新密钥）';
    } catch (e) {
      msg = '剪贴板里没有有效的中继分享码';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.grey.shade400),
        ),
        child: Text(t, style: const TextStyle(fontSize: 11)),
      );
}

/// Short in-app version of deploy/relay/中继服务器教程.md.
class JkRelayHelpPage extends StatelessWidget {
  const JkRelayHelpPage({Key? key}) : super(key: key);

  static const _sections = <(String, List<String>)>[
    (
      '一、操作指引',
      [
        '中继是什么：手机和电脑无法直连时，画面经过一台公网服务器转发，这台就是中继。画面端到端加密，中继看不到内容。离你越近、带宽越大，越流畅。',
        '流程：买云服务器 → 运行一键安装脚本 → 云控制台放行端口 → 在这里添加服务器 → 选择使用方式 → 照常连接电脑。',
        '添加：本页右下角“添加自己的服务器”，填名称、地址、所在地区，保存后会自动测速。',
        '使用方式：自动选择（推荐，按延迟/抖动/丢包和地区自动挑）；手动指定（固定一台）；服务器分配（原版行为）。',
        '连接时无需额外操作；能直连就不走中继；选中的中继连不上会自动退回默认中继。被控电脑不用设置。',
      ]
    ),
    (
      '二、配置与安装',
      [
        '配置：1 核 CPU、512 MB–1 GB 内存、64 位 Linux（推荐 Ubuntu 22.04/24.04，x86_64 或 ARM64），必须有公网 IP。带宽最关键：每路远程约 1–4 Mbps，建议 10 Mbps 以上。',
        '机房：选离你和电脑都近的。国内用国内机房，海外用海外机房，可以都加上。',
        '端口：TCP 21117 必须放行。系统防火墙脚本会自动放行；云控制台的“安全组/防火墙”要自己加一条：入方向、TCP 21117、来源 0.0.0.0/0、允许。',
        '安装：把 install-relay.sh 上传到服务器 /root/，运行\nsudo bash /root/install-relay.sh\n看到“中继服务器已安装并启动”即完成。',
        '国内服务器下载不了 GitHub 时：在电脑上下载 rustdesk-server-linux-amd64.zip（ARM 服务器用 arm64v8），一起上传到 /root/，运行\nsudo ZIP=/root/rustdesk-server-linux-amd64.zip bash /root/install-relay.sh',
        '换端口：sudo PORT=31117 bash /root/install-relay.sh（安全组和地址都要用新端口）。',
        '维护：查看状态 bash /root/install-relay.sh status；卸载 bash /root/install-relay.sh uninstall。',
      ]
    ),
    (
      '三、数据填写说明',
      [
        '需要的数据：服务器公网 IP（脚本最后会打印，或在云控制台“公网 IP”处查看，不要用内网 IP）、端口（默认 21117）、服务器所在地区、密钥。用一键脚本装的不用填密钥；自己用 -k 设了密钥的，把密钥填上（就是以往 RustDesk 里填的 Key），保存后会自动验证。',
        '名称：自己起，如“上海”。',
        '地址：填中继（hbbr）的端口，不是 ID 服务器（hbbs）的端口。默认中继端口 21117 时只填 IP 或域名，如 123.45.67.89；改过端口的写成 IP:端口，如 123.45.67.89:21002。中继端口通常是 ID 服务器端口 +1（21116→21117，21001→21002），填成 ID 服务器端口时，验证会自动改过来。不要加 http://，不要有空格。',
        '所在地区：按服务器位置选，中国大陆选“国内”，其他选“海外”。',
        '保存后显示毫秒数就能用了；显示“连不上”多半是安全组没放行 21117，其次是填了内网 IP 或服务没启动。',
      ]
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('中继服务器教程')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final sec in _sections) ...[
            Text(sec.$1,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final p in sec.$2)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SelectableText('• $p', style: t.bodyMedium),
              ),
            const SizedBox(height: 12),
          ],
          Text('完整图文教程和安装脚本请向提供者索取。',
              style: t.bodySmall?.copyWith(color: Colors.grey)),
        ],
      ),
    );
  }
}

/// Picks the line (direct / relay / a given relay) for [peerId]. Returns the
/// new line, or null if cancelled.
Future<String?> jkPickLine(BuildContext context, String peerId) async {
  final m = JkRelayManager.instance;
  m.load();
  unawaited(m.probeAll());
  final cur = JkRelayManager.lineOf(peerId);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => AnimatedBuilder(
      animation: m,
      builder: (ctx, _) {
        Widget tile(String line, IconData icon, String title, String? sub) {
          final on = cur == line;
          return ListTile(
            dense: true,
            leading: Icon(icon, color: on ? Colors.blue : null),
            title: Text(title,
                style: TextStyle(fontWeight: on ? FontWeight.bold : null)),
            subtitle: sub == null ? null : Text(sub),
            trailing: on ? const Icon(Icons.check, color: Colors.blue) : null,
            onTap: () => Navigator.pop(ctx, line),
          );
        }

        String relaySub(JkRelay r) {
          final v = m.verifies[r.id];
          final p = m.probes[r.id];
          if (v != null && !v.ok) return v.label;
          if (p == null) return m.probing ? '测速中…' : jkRegionLabel(r.region);
          if (!p.ok) return '连不上';
          return '${jkRegionLabel(r.region)} · ${p.ms} ms'
              '${v?.ok == true ? ' · 已验证' : ''}';
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: ListView(shrinkWrap: true, children: [
              const ListTile(
                  title: Text('连接线路',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('只对这台电脑生效；远程中切换会自动重连')),
              tile('', Icons.settings_suggest_outlined, '跟随默认设置',
                  m.lineLabel('')),
              tile('direct', Icons.bolt_outlined, '直连优先',
                  '先试直连（含 IPv6），不通再走最快的中继'),
              tile('relay', Icons.alt_route, '只走中继（自动选最快）', null),
              for (final r in m.relays.where((r) => r.enabled))
                tile('r:${r.id}', Icons.dns_outlined, '指定中继：${r.name}',
                    relaySub(r)),
            ]),
          ),
        );
      },
    ),
  );
}

/// What happened while connecting to [peerId] (from the connection code).
String jkTraceOf(String peerId) =>
    bind.mainGetOptionSync(key: 'jk-trace-$peerId');
