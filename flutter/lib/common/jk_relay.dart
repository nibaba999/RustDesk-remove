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

import '../models/platform_model.dart';

const kJkRelayPort = 21117;

class JkRelay {
  String id;
  String name;
  String host;
  int port;
  String region; // 'cn' or 'intl'
  bool builtin;
  bool enabled;

  JkRelay({
    required this.id,
    required this.name,
    required this.host,
    this.port = kJkRelayPort,
    this.region = 'intl',
    this.builtin = false,
    this.enabled = true,
  });

  String get addr => '$host:$port';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'region': region,
        'enabled': enabled,
      };

  static JkRelay fromJson(Map<String, dynamic> m) => JkRelay(
        id: m['id'] ?? '',
        name: m['name'] ?? '',
        host: m['host'] ?? '',
        port: (m['port'] as num?)?.toInt() ?? kJkRelayPort,
        region: m['region'] == 'cn' ? 'cn' : 'intl',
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
  String mode = 'auto';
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
      final results = await Future.wait([
        _detectRegion(),
        ...list.map((r) => _probe(r.host, r.port)),
      ]);
      myRegion = results[0] as String?;
      for (var i = 0; i < list.length; i++) {
        probes[list[i].id] = results[i + 1] as JkProbe;
      }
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

  Future<void> apply() async {
    await bind.mainSetOption(key: 'jk-relay', value: target?.addr ?? '');
  }

  /// Called right before a connection starts.
  Future<void> prepare() async {
    load();
    if (mode == 'auto') {
      final age = probedAt == null
          ? null
          : DateTime.now().difference(probedAt!);
      if (age == null || age > const Duration(minutes: 2)) {
        try {
          await probeAll().timeout(const Duration(milliseconds: 2500));
        } catch (_) {}
      }
    }
    await apply();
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
                    hintText: 'IP 或域名，端口默认 21117',
                    errorText: err)),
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
      enabled: r?.enabled ?? true,
    ));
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
                    Text(r.builtin ? '内置' : r.addr,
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
            '• 能直连时不经过中继；只有直连失败才走中继。\n'
            '• 自动选择：连接前测各服务器的延迟、抖动和丢包，优先用和手机同一地区（国内/海外）的服务器，再选最快的。\n'
            '• 选中的中继连不上时，会自动退回服务器分配的中继。\n'
            '• 自己的中继服务器：运行 RustDesk 的 hbbr（开放 TCP 21117），'
            '密钥要和 ID 服务器一致，或者不设密钥。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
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
