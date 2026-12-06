// Jakarta: small connection-quality badge for the top-right corner of the
// remote page. Tap it for the details.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../common/jk_relay.dart';
import '../../models/model.dart';

class JkQualityBadge extends StatefulWidget {
  final FFI ffi;
  const JkQualityBadge({Key? key, required this.ffi}) : super(key: key);

  @override
  State<JkQualityBadge> createState() => _JkQualityBadgeState();
}

class _JkQualityBadgeState extends State<JkQualityBadge> {
  bool _open = false;
  final List<int> _delays = [];
  String? _lastDelay;
  JkProbe? _relayProbe;
  int _probeTotal = 0, _probeLost = 0;
  Timer? _probeTimer;
  JkRelay? _relay;

  @override
  void initState() {
    super.initState();
    widget.ffi.qualityMonitorModel.addListener(_onQuality);
    widget.ffi.ffiModel.addListener(_onConn);
    _probeTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _probeRelay());
  }

  @override
  void dispose() {
    widget.ffi.qualityMonitorModel.removeListener(_onQuality);
    widget.ffi.ffiModel.removeListener(_onConn);
    _probeTimer?.cancel();
    super.dispose();
  }

  bool? get _direct => widget.ffi.ffiModel.direct;

  void _onConn() {
    if (_direct == false && _relay == null) {
      _relay = JkRelayManager.instance.lastUsedRelay;
      _probeRelay();
    }
  }

  void _onQuality() {
    _onConn();
    final d = widget.ffi.qualityMonitorModel.data.delay;
    if (d != null && d != _lastDelay) {
      _lastDelay = d;
      final v = int.tryParse(d);
      if (v != null) {
        _delays.add(v);
        if (_delays.length > 30) _delays.removeAt(0);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _probeRelay() async {
    final r = _relay;
    if (r == null || _direct != false) return;
    final p = await JkRelayManager.probeAddr(r.host, r.port);
    _probeTotal += 4;
    _probeLost += (p.loss * 4).round();
    if (mounted) setState(() => _relayProbe = p);
  }

  int? get _delay => _delays.isEmpty ? null : _delays.last;

  /// How this connection was made, step by step (from the connection code).
  List<Widget> _trace() {
    final t = jkTraceOf(widget.ffi.id).trim();
    if (t.isEmpty) return [];
    return [
      const SizedBox(height: 4),
      Text('连接过程', style: _small.copyWith(color: Colors.white60)),
      for (final line in t.split('\n'))
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 1),
          child: Text('· $line',
              style: _small.copyWith(
                  color: line.contains('失败') ? Colors.orangeAccent : Colors.white70)),
        ),
    ];
  }

  Future<void> _switchLine() async {
    final line = await jkPickLine(context, widget.ffi.id);
    if (line == null) return;
    _relay = null;
    _relayProbe = null;
    await JkRelayManager.instance.switchLine(widget.ffi, line);
  }

  int get _jitter {
    if (_delays.length < 2) return 0;
    var sum = 0;
    for (var i = 1; i < _delays.length; i++) {
      sum += (_delays[i] - _delays[i - 1]).abs();
    }
    return (sum / (_delays.length - 1)).round();
  }

  double? get _loss =>
      _probeTotal == 0 ? null : _probeLost / math.max(1, _probeTotal);

  /// 0 good, 1 fair, 2 poor, -1 unknown.
  int get _level {
    final d = _delay;
    if (d == null) return -1;
    final loss = _loss ?? 0;
    if (d > 200 || loss > 0.1 || _jitter > 80) return 2;
    if (d > 90 || loss > 0.02 || _jitter > 30) return 1;
    return 0;
  }

  static const _colors = [Color(0xFF34C759), Color(0xFFFFB020), Color(0xFFFF4D4F)];
  static const _names = ['通畅', '一般', '较差'];

  Color get _color => _level < 0 ? Colors.grey : _colors[_level];

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: widget.ffi.qualityMonitorModel,
      child: GestureDetector(
        onTap: () => setState(() => _open = !_open),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.topRight,
          child: Container(
            padding: EdgeInsets.symmetric(
                horizontal: 7, vertical: _open ? 6 : 3),
            decoration: BoxDecoration(
              color: const Color(0xAA000000),
              borderRadius: BorderRadius.circular(_open ? 8 : 12),
            ),
            child: _open ? _details() : _pill(),
          ),
        ),
      ),
    );
  }

  Widget _dot() => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
      );

  static const _small = TextStyle(color: Colors.white, fontSize: 10, height: 1.2);

  Widget _pill() {
    final d = _delay;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _dot(),
      const SizedBox(width: 4),
      Text(d == null ? '--' : '${d}ms',
          style: _small.copyWith(color: _color, fontWeight: FontWeight.w600)),
      const SizedBox(width: 4),
      Text(_direct == null ? '' : (_direct! ? '直连' : '中转'),
          style: _small.copyWith(color: Colors.white70)),
    ]);
  }

  Widget _row(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              width: 58,
              child: Text(k, style: _small.copyWith(color: Colors.white60))),
          Text(v, style: _small.copyWith(color: color ?? Colors.white)),
        ]),
      );

  Widget _details() {
    final q = widget.ffi.qualityMonitorModel.data;
    final m = widget.ffi.ffiModel;
    final d = _delay;
    final avg = _delays.isEmpty
        ? null
        : (_delays.reduce((a, b) => a + b) / _delays.length).round();
    final max = _delays.isEmpty ? null : _delays.reduce(math.max);
    final stream = widget.ffi.ffiModel.cachedPeerData.streamType;
    final loss = _loss;
    final rp = _relayProbe;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 250),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            _dot(),
            const SizedBox(width: 5),
            Text(_level < 0 ? '连接中' : _names[_level],
                style: _small.copyWith(
                    color: _color, fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Text('点一下收起', style: _small.copyWith(color: Colors.white38)),
          ]),
          const SizedBox(height: 4),
          _row('延迟', d == null ? '--' : '$d ms', color: _color),
          _row('平均/最高',
              avg == null ? '--' : '$avg / $max ms（最近${_delays.length}次）'),
          _row('抖动', '$_jitter ms'),
          _row(
              '丢包',
              _direct == true
                  ? '直连无中转，未检测'
                  : loss == null
                      ? '检测中…'
                      : '${(loss * 100).toStringAsFixed(1)}%（到中转服务器）',
              color: loss != null && loss > 0.02 ? _colors[2] : null),
          _row('连接方式',
              _direct == null ? '--' : (_direct! ? '直连（P2P）' : '中转')),
          if (_direct == false && _relay != null)
            _row('中转服务器', _relay!.name),
          if (_direct == false && rp != null)
            _row('到中转', rp.ok ? '${rp.ms} ms，抖动 ${rp.jitter} ms' : '无法连接',
                color: rp.ok ? null : _colors[2]),
          _row('传输', stream.isEmpty ? '--' : (stream == 'Relay' ? 'TCP' : stream)),
          _row('加密', m.secure == null ? '--' : (m.secure! ? '已加密' : '未加密')),
          _row('帧率', q.fps == null ? '--' : '${q.fps} fps'),
          _row('速度', q.speed ?? '--'),
          _row('目标码率', q.targetBitrate == null ? '--' : '${q.targetBitrate} kb'),
          _row('编码', '${q.codecFormat ?? '--'}  ${q.chroma ?? ''}'),
          _row('线路设置',
              JkRelayManager.instance.lineLabel(JkRelayManager.lineOf(widget.ffi.id))),
          ..._trace(),
          const SizedBox(height: 4),
          InkWell(
            onTap: _switchLine,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  border: Border.all(color: Colors.white38),
                  borderRadius: BorderRadius.circular(6)),
              child: Text('切换线路（直连 / 中继）',
                  style: _small.copyWith(color: Colors.lightBlueAccent)),
            ),
          ),
        ],
      ),
    );
  }
}
