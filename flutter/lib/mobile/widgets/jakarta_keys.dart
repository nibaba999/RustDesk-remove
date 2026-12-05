// Jakarta fork: customizable on-screen keys for the mobile remote page.
//
// - Keys float above the remote image; touches outside them still reach the
//   normal touch/trackpad handling underneath.
// - An edge switch shows/hides the keys (tap) and enters edit mode (long
//   press). It can be dragged and snaps to the nearest screen edge.
// - Layouts are stored per peer id and per orientation.
// - A docked key panel (jakarta_panel.dart) holds the common shortcuts, a
//   full keyboard with sticky modifiers, function keys and the user's own
//   keys. Custom keys can also float on the remote image.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../consts.dart';
import '../../models/input_model.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';

part 'jakarta_panel.dart';

/// Opens/closes the docked key panel; toggled from the remote page's bottom bar.
final ValueNotifier<bool> jkPanelOpen = ValueNotifier(false);

enum JkType { key, mouse, scroll }

enum JkTrigger { tap, hold, toggle }

/// Key names understood by `sessionInputKey` (see KEY_MAP in src/client.rs).
const List<MapEntry<String, String>> kJkMainKeys = [
  MapEntry('', '（仅修饰键）'),
  MapEntry('VK_ESCAPE', 'Esc'),
  MapEntry('VK_TAB', 'Tab'),
  MapEntry('VK_RETURN', 'Enter'),
  MapEntry('VK_SPACE', 'Space'),
  MapEntry('VK_BACK', 'Backspace'),
  MapEntry('VK_DELETE', 'Delete'),
  MapEntry('VK_UP', '↑'),
  MapEntry('VK_DOWN', '↓'),
  MapEntry('VK_LEFT', '←'),
  MapEntry('VK_RIGHT', '→'),
  MapEntry('VK_HOME', 'Home'),
  MapEntry('VK_END', 'End'),
  MapEntry('VK_PRIOR', 'PageUp'),
  MapEntry('VK_NEXT', 'PageDown'),
  MapEntry('VK_INSERT', 'Insert'),
  MapEntry('VK_A', 'A'),
  MapEntry('VK_B', 'B'),
  MapEntry('VK_C', 'C'),
  MapEntry('VK_D', 'D'),
  MapEntry('VK_E', 'E'),
  MapEntry('VK_F', 'F'),
  MapEntry('VK_G', 'G'),
  MapEntry('VK_H', 'H'),
  MapEntry('VK_I', 'I'),
  MapEntry('VK_J', 'J'),
  MapEntry('VK_K', 'K'),
  MapEntry('VK_L', 'L'),
  MapEntry('VK_M', 'M'),
  MapEntry('VK_N', 'N'),
  MapEntry('VK_O', 'O'),
  MapEntry('VK_P', 'P'),
  MapEntry('VK_Q', 'Q'),
  MapEntry('VK_R', 'R'),
  MapEntry('VK_S', 'S'),
  MapEntry('VK_T', 'T'),
  MapEntry('VK_U', 'U'),
  MapEntry('VK_V', 'V'),
  MapEntry('VK_W', 'W'),
  MapEntry('VK_X', 'X'),
  MapEntry('VK_Y', 'Y'),
  MapEntry('VK_Z', 'Z'),
  MapEntry('VK_0', '0'),
  MapEntry('VK_1', '1'),
  MapEntry('VK_2', '2'),
  MapEntry('VK_3', '3'),
  MapEntry('VK_4', '4'),
  MapEntry('VK_5', '5'),
  MapEntry('VK_6', '6'),
  MapEntry('VK_7', '7'),
  MapEntry('VK_8', '8'),
  MapEntry('VK_9', '9'),
  MapEntry('VK_F1', 'F1'),
  MapEntry('VK_F2', 'F2'),
  MapEntry('VK_F3', 'F3'),
  MapEntry('VK_F4', 'F4'),
  MapEntry('VK_F5', 'F5'),
  MapEntry('VK_F6', 'F6'),
  MapEntry('VK_F7', 'F7'),
  MapEntry('VK_F8', 'F8'),
  MapEntry('VK_F9', 'F9'),
  MapEntry('VK_F10', 'F10'),
  MapEntry('VK_F11', 'F11'),
  MapEntry('VK_F12', 'F12'),
];

const _kModCtrl = 'VK_CONTROL';
const _kModShift = 'VK_SHIFT';
const _kModAlt = 'VK_MENU';
const _kModMeta = 'Meta';

class JkKey {
  String id;
  String label;
  JkType type;
  String key;
  bool ctrl;
  bool shift;
  bool alt;
  bool meta;
  JkTrigger trigger;
  bool repeat;
  MouseButtons mouse;
  int clicks;

  /// Top-left corner as a fraction of the overlay size.
  double x;
  double y;

  /// Size in logical pixels.
  double w;
  double h;
  double opacity;

  /// Shown floating on the remote image (otherwise only in the panel).
  bool float;

  JkKey({
    required this.id,
    required this.label,
    this.type = JkType.key,
    this.key = '',
    this.ctrl = false,
    this.shift = false,
    this.alt = false,
    this.meta = false,
    this.trigger = JkTrigger.tap,
    this.repeat = false,
    this.mouse = MouseButtons.left,
    this.clicks = 1,
    this.x = 0.1,
    this.y = 0.1,
    this.w = 52,
    this.h = 40,
    this.opacity = 0.75,
    this.float = true,
  });

  List<String> get mods => [
        if (ctrl) _kModCtrl,
        if (shift) _kModShift,
        if (alt) _kModAlt,
        if (meta) _kModMeta,
      ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'type': type.name,
        'key': key,
        'ctrl': ctrl,
        'shift': shift,
        'alt': alt,
        'meta': meta,
        'trigger': trigger.name,
        'repeat': repeat,
        'mouse': mouse.name,
        'clicks': clicks,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'opacity': opacity,
        'float': float,
      };

  /// A copy with extra modifiers turned on (same id).
  JkKey withMods(Iterable<String> extra) {
    final k = JkKey.fromJson(toJson());
    for (final m in extra) {
      if (m == _kModCtrl) k.ctrl = true;
      if (m == _kModShift) k.shift = true;
      if (m == _kModAlt) k.alt = true;
      if (m == _kModMeta) k.meta = true;
    }
    return k;
  }

  static T _enum<T extends Enum>(List<T> values, dynamic name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  static double _d(dynamic v, double fallback) =>
      v is num ? v.toDouble() : fallback;

  factory JkKey.fromJson(Map<String, dynamic> m) => JkKey(
        id: (m['id'] ?? '').toString(),
        label: (m['label'] ?? '').toString(),
        type: _enum(JkType.values, m['type'], JkType.key),
        key: (m['key'] ?? '').toString(),
        ctrl: m['ctrl'] == true,
        shift: m['shift'] == true,
        alt: m['alt'] == true,
        meta: m['meta'] == true,
        trigger: _enum(JkTrigger.values, m['trigger'], JkTrigger.tap),
        repeat: m['repeat'] == true,
        mouse: _enum(MouseButtons.values, m['mouse'], MouseButtons.left),
        clicks: (m['clicks'] is int) ? m['clicks'] as int : 1,
        x: _d(m['x'], 0.1),
        y: _d(m['y'], 0.1),
        w: _d(m['w'], 52),
        h: _d(m['h'], 40),
        opacity: _d(m['opacity'], 0.75),
        float: m['float'] != false,
      );
}

/// Sends key and mouse events for the overlay and remembers everything that
/// is currently held, so it can all be released at once.
class JkSender {
  final FFI ffi;
  final Map<String, int> _modCount = {};

  JkSender(this.ffi);

  bool get _allowed =>
      ffi.ffiModel.keyboard && !ffi.ffiModel.viewOnly;

  void _raw(String name, {required bool down, required bool press,
      List<String> mods = const []}) {
    bind.sessionInputKey(
      sessionId: ffi.sessionId,
      name: name,
      down: down,
      press: press,
      alt: mods.contains(_kModAlt),
      ctrl: mods.contains(_kModCtrl),
      shift: mods.contains(_kModShift),
      command: mods.contains(_kModMeta),
    );
  }

  void _modDown(String m) {
    final n = (_modCount[m] ?? 0) + 1;
    _modCount[m] = n;
    if (n == 1) _raw(m, down: true, press: false);
  }

  void _modUp(String m) {
    final n = (_modCount[m] ?? 0) - 1;
    if (n <= 0) {
      _modCount.remove(m);
      _raw(m, down: false, press: false);
    } else {
      _modCount[m] = n;
    }
  }

  void keyTap(JkKey k) {
    if (!_allowed) return;
    final mods = k.mods;
    if (k.key.isEmpty) {
      // Modifier-only key: tap it down and up.
      for (final m in mods) {
        _modDown(m);
      }
      for (final m in mods.reversed) {
        _modUp(m);
      }
      return;
    }
    // One press event carrying the modifiers as flags, as RustDesk's own
    // soft keys do. Also sending separate modifier down/up events around it
    // made the remote run the shortcut twice (e.g. ⌘V pasted twice).
    // Modifiers already held by a hold/toggle key stay down on their own.
    _raw(k.key, down: true, press: true, mods: [
      ...mods,
      ..._modCount.keys.where((m) => !mods.contains(m)),
    ]);
  }

  void keyDown(JkKey k) {
    if (!_allowed) return;
    final mods = k.mods;
    for (final m in mods) {
      _modDown(m);
    }
    if (k.key.isNotEmpty) {
      _raw(k.key, down: true, press: false, mods: mods);
    }
  }

  void keyRepeat(JkKey k) {
    if (!_allowed || k.key.isEmpty) return;
    _raw(k.key, down: true, press: false, mods: k.mods);
  }

  /// Release is always sent, even if permissions changed meanwhile.
  void keyUp(JkKey k) {
    final mods = k.mods;
    if (k.key.isNotEmpty) {
      _raw(k.key, down: false, press: false, mods: mods);
    }
    for (final m in mods.reversed) {
      _modUp(m);
    }
  }

  Future<void> mouseTap(JkKey k) async {
    if (!_allowed) return;
    for (var i = 0; i < k.clicks; i++) {
      if (i > 0) await Future.delayed(const Duration(milliseconds: 40));
      await ffi.inputModel.tap(k.mouse);
    }
  }

  void mouseDown(JkKey k) {
    if (!_allowed) return;
    ffi.inputModel.tapDown(k.mouse);
  }

  void mouseUp(JkKey k) {
    ffi.inputModel.tapUp(k.mouse);
  }

  void scroll(int steps) {
    if (!_allowed || steps == 0) return;
    ffi.inputModel.scroll(steps);
  }
}

class JakartaKeysOverlay extends StatefulWidget {
  final FFI ffi;
  final String peerId;

  /// Opens the phone's own keyboard for live typing.
  final VoidCallback? onSystemKeyboard;

  const JakartaKeysOverlay(
      {Key? key, required this.ffi, required this.peerId, this.onSystemKeyboard})
      : super(key: key);

  @override
  State<JakartaKeysOverlay> createState() => _JakartaKeysOverlayState();
}

class _JakartaKeysOverlayState extends State<JakartaKeysOverlay>
    with WidgetsBindingObserver {
  late final JkSender _sender = JkSender(widget.ffi);
  List<JkKey> _keys = [];
  bool _visible = true;
  bool _editing = false;
  String? _loadedFor;
  Size _size = Size.zero;

  /// Release callbacks of keys that are currently pressed, by key id.
  final Map<String, VoidCallback> _held = {};
  final Map<String, Timer> _repeatTimers = {};
  final Map<String, double> _scrollAccum = {};

  /// Edge switch position as a fraction of the overlay size.
  Offset _switchPos = const Offset(1, 0.45);

  static const double _switchSize = 44;

  // Docked panel state (see jakarta_panel.dart).
  int _panelPage = 0;
  double _panelHP = 0.40; // height fraction, portrait
  double _panelHL = 0.45; // height fraction, landscape
  double _panelAlpha = 0.85;
  bool _panelCollapsed = false;
  bool _myEdit = false;
  bool _textOpen = false;
  final Set<String> _oneShot = {};
  final Set<String> _locked = {};
  final Map<String, DateTime> _modTapAt = {};
  static const _panelKey = 'jk-panel';

  bool get _isMac =>
      widget.ffi.ffiModel.pi.platform == kPeerPlatformMacOS;

  String get _orient =>
      _size.height >= _size.width ? 'portrait' : 'landscape';

  String get _layoutKey => 'jk-keys-${widget.peerId}-$_orient';
  String get _visibleKey => 'jk-visible-${widget.peerId}';
  static const _switchKey = 'jk-switch';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    jkPanelOpen.addListener(_onPanelToggle);
    _loadPanel();
    _visible = bind.mainGetLocalOption(key: _visibleKey) != 'N';
    try {
      final s = bind.mainGetLocalOption(key: _switchKey);
      if (s.isNotEmpty) {
        final m = jsonDecode(s) as Map<String, dynamic>;
        _switchPos = Offset(
            (m['x'] as num).toDouble(), (m['y'] as num).toDouble());
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    jkPanelOpen.removeListener(_onPanelToggle);
    _releaseAll();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _releaseAll();
      if (mounted) setState(() {});
    }
  }

  void _releaseAll() {
    for (final t in _repeatTimers.values) {
      t.cancel();
    }
    _repeatTimers.clear();
    final releases = _held.values.toList().reversed.toList();
    _held.clear();
    for (final r in releases) {
      r();
    }
  }

  // ---------------------------------------------------------------- storage

  void _ensureLoaded(Size size) {
    _size = size;
    final key = _layoutKey;
    if (_loadedFor == key) return;
    _releaseAll();
    _loadedFor = key;
    _keys = _load(key) ?? _defaults(size);
  }

  List<JkKey>? _load(String key) {
    final s = bind.mainGetLocalOption(key: key);
    if (s.isEmpty) return null;
    try {
      final list = jsonDecode(s) as List<dynamic>;
      return list
          .map((e) => JkKey.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  void _save() {
    final key = _loadedFor;
    if (key == null) return;
    bind.mainSetLocalOption(
        key: key, value: jsonEncode(_keys.map((e) => e.toJson()).toList()));
  }

  void _saveSwitch() {
    bind.mainSetLocalOption(
        key: _switchKey,
        value: jsonEncode({'x': _switchPos.dx, 'y': _switchPos.dy}));
  }

  int _seq = 0;
  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

  List<JkKey> _defaults(Size size) {
    final w = math.max(size.width, 1.0);
    final h = math.max(size.height, 1.0);
    double fx(double px) => (px / w).clamp(0.0, 0.95);
    double fy(double py) => (py / h).clamp(0.0, 0.95);
    final mac = _isMac;
    final keys = <JkKey>[];
    void add(JkKey k) => keys.add(k);
    var y = 70.0;
    JkKey left(String label, {String key = '', bool ctrl = false,
        bool alt = false, bool meta = false, JkTrigger trigger = JkTrigger.tap}) {
      final k = JkKey(
          id: _newId(),
          label: label,
          key: key,
          ctrl: ctrl,
          alt: alt,
          meta: meta,
          trigger: trigger,
          x: fx(10),
          y: fy(y));
      y += 48;
      return k;
    }

    add(left('Esc', key: 'VK_ESCAPE'));
    if (mac) {
      add(left('⌘C', key: 'VK_C', meta: true));
      add(left('⌘V', key: 'VK_V', meta: true));
      add(left('⌘Tab', key: 'VK_TAB', meta: true));
      add(left('⌘', meta: true, trigger: JkTrigger.toggle));
    } else {
      add(left('Ctrl+C', key: 'VK_C', ctrl: true));
      add(left('Ctrl+V', key: 'VK_V', ctrl: true));
      add(left('Alt+Tab', key: 'VK_TAB', alt: true));
      add(left('Ctrl', ctrl: true, trigger: JkTrigger.toggle));
    }
    // Mouse buttons, bottom left.
    add(JkKey(
        id: _newId(),
        label: '左键',
        type: JkType.mouse,
        mouse: MouseButtons.left,
        trigger: JkTrigger.hold,
        x: fx(10),
        y: fy(h - 100),
        w: 60,
        h: 48));
    add(JkKey(
        id: _newId(),
        label: '右键',
        type: JkType.mouse,
        mouse: MouseButtons.right,
        x: fx(78),
        y: fy(h - 100),
        w: 60,
        h: 48));
    // Scroll strip, right side.
    add(JkKey(
        id: _newId(),
        label: '滚动',
        type: JkType.scroll,
        x: fx(w - 58),
        y: fy(h * 0.22),
        w: 46,
        h: 130));
    // Arrow cluster, bottom right.
    JkKey arrow(String label, String key, double px, double py) => JkKey(
        id: _newId(),
        label: label,
        key: key,
        trigger: JkTrigger.hold,
        repeat: true,
        x: fx(px),
        y: fy(py),
        w: 46,
        h: 42);
    add(arrow('↑', 'VK_UP', w - 108, h - 150));
    add(arrow('←', 'VK_LEFT', w - 158, h - 102));
    add(arrow('↓', 'VK_DOWN', w - 108, h - 102));
    add(arrow('→', 'VK_RIGHT', w - 58, h - 102));
    return keys;
  }

  // ---------------------------------------------------------------- input

  void _onDown(JkKey k) {
    HapticFeedback.lightImpact();
    switch (k.trigger) {
      case JkTrigger.tap:
        if (k.type == JkType.mouse) {
          _sender.mouseTap(k);
        } else {
          _sender.keyTap(k);
        }
        break;
      case JkTrigger.hold:
        _press(k);
        break;
      case JkTrigger.toggle:
        if (_held.containsKey(k.id)) {
          _release(k.id);
        } else {
          _press(k);
        }
        setState(() {});
        break;
    }
  }

  void _onUp(JkKey k) {
    if (k.trigger == JkTrigger.hold) _release(k.id);
  }

  void _press(JkKey k) {
    _release(k.id);
    if (k.type == JkType.mouse) {
      _sender.mouseDown(k);
      _held[k.id] = () => _sender.mouseUp(k);
    } else {
      _sender.keyDown(k);
      _held[k.id] = () => _sender.keyUp(k);
      if (k.repeat && k.trigger == JkTrigger.hold && k.key.isNotEmpty) {
        _repeatTimers[k.id] = Timer(const Duration(milliseconds: 380), () {
          _repeatTimers[k.id] =
              Timer.periodic(const Duration(milliseconds: 45), (_) {
            _sender.keyRepeat(k);
          });
        });
      }
    }
  }

  void _release(String id) {
    _repeatTimers.remove(id)?.cancel();
    final r = _held.remove(id);
    if (r != null) r();
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      if (!size.width.isFinite || !size.height.isFinite) {
        return const SizedBox.shrink();
      }
      _ensureLoaded(size);
      final children = <Widget>[];
      if (_editing) {
        children.add(Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: Container(color: Colors.black.withOpacity(0.35)),
          ),
        ));
      }
      if (_visible || _editing) {
        // Floating keys covered by the panel are hidden while it is open.
        final panelTop = _panelTop(size);
        for (final k in _keys) {
          if (!k.float) continue;
          if (panelTop != null && _rectOf(k, size).bottom > panelTop) continue;
          children.add(_buildKey(k, size));
        }
      }
      if (jkPanelOpen.value && !_editing && !_textOpen) {
        children.add(_buildPanel(size));
      }
      if (_editing) children.add(_buildToolbar());
      children.add(_buildSwitch(size));
      return Stack(clipBehavior: Clip.none, children: children);
    });
  }

  Rect _rectOf(JkKey k, Size size) {
    final w = k.w.clamp(24.0, math.max(24.0, size.width));
    final h = k.h.clamp(24.0, math.max(24.0, size.height));
    final left = (k.x * size.width).clamp(0.0, math.max(0.0, size.width - w));
    final top = (k.y * size.height).clamp(0.0, math.max(0.0, size.height - h));
    return Rect.fromLTWH(
        left.toDouble(), top.toDouble(), w.toDouble(), h.toDouble());
  }

  Widget _face(JkKey k, {required bool active}) {
    final opacity = _editing ? math.max(k.opacity, 0.5) : k.opacity;
    final bg = active
        ? const Color(0xFF2196F3)
        : const Color(0xFF1E1E1E);
    Widget label = Text(
      k.label.isEmpty ? '·' : k.label,
      maxLines: 1,
      style: const TextStyle(
          color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
    );
    if (k.type == JkType.scroll) {
      label = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.keyboard_arrow_up, color: Colors.white70, size: 18),
          label,
          const Icon(Icons.keyboard_arrow_down,
              color: Colors.white70, size: 18),
        ],
      );
    }
    return Opacity(
      opacity: opacity.clamp(0.15, 1.0),
      child: Container(
        decoration: BoxDecoration(
          color: bg.withOpacity(0.85),
          borderRadius:
              BorderRadius.circular(k.type == JkType.scroll ? 23 : 10),
          border: Border.all(color: Colors.white.withOpacity(0.55), width: 1),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(fit: BoxFit.scaleDown, child: label),
      ),
    );
  }

  Widget _buildKey(JkKey k, Size size) {
    final r = _rectOf(k, size);
    final active = _held.containsKey(k.id);
    if (_editing) {
      return Positioned(
        left: r.left,
        top: r.top,
        width: r.width,
        height: r.height,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openEditor(k),
              // Accumulate from the key's current position, not from `r`:
              // several pan updates can arrive before the next rebuild.
              onPanUpdate: (d) => setState(() {
                final cur = _rectOf(k, size);
                k.x = ((cur.left + d.delta.dx) / size.width)
                    .clamp(0.0, 1.0 - cur.width / size.width);
                k.y = ((cur.top + d.delta.dy) / size.height)
                    .clamp(0.0, 1.0 - cur.height / size.height);
              }),
              onPanEnd: (_) => _save(),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber, width: 1.5),
                ),
                child: _face(k, active: false),
              ),
            ),
          ),
          // Resize handle. Kept inside the key's bounds: Flutter does not
          // deliver touches to the part of a child outside its parent.
          Positioned(
            right: 0,
            bottom: 0,
            width: 26,
            height: 26,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => setState(() {
                k.w = (k.w + d.delta.dx).clamp(28.0, 260.0);
                k.h = (k.h + d.delta.dy).clamp(28.0, 260.0);
              }),
              onPanEnd: (_) => _save(),
              child: Container(
                decoration: const BoxDecoration(
                    color: Colors.amber, shape: BoxShape.circle),
                child: const Icon(Icons.open_in_full,
                    size: 14, color: Colors.black),
              ),
            ),
          ),
        ]),
      );
    }

    Widget child;
    if (k.type == JkType.scroll) {
      child = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _scrollAccum[k.id] = 0,
        onPointerMove: (e) {
          var acc = (_scrollAccum[k.id] ?? 0) + e.delta.dy;
          const step = 18.0;
          var steps = 0;
          while (acc >= step) {
            acc -= step;
            steps += 1;
          }
          while (acc <= -step) {
            acc += step;
            steps -= 1;
          }
          _scrollAccum[k.id] = acc;
          if (steps != 0) {
            HapticFeedback.selectionClick();
            _sender.scroll(steps);
          }
        },
        onPointerUp: (_) => _scrollAccum.remove(k.id),
        onPointerCancel: (_) => _scrollAccum.remove(k.id),
        child: _face(k, active: false),
      );
    } else {
      child = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          _onDown(k);
          if (k.trigger == JkTrigger.hold) setState(() {});
        },
        onPointerUp: (_) {
          _onUp(k);
          if (k.trigger == JkTrigger.hold) setState(() {});
        },
        onPointerCancel: (_) {
          // A cancelled touch must never leave a key stuck down.
          _release(k.id);
          setState(() {});
        },
        child: _face(k, active: active),
      );
    }
    return Positioned(
        left: r.left, top: r.top, width: r.width, height: r.height,
        child: child);
  }

  Widget _buildToolbar() {
    Widget btn(IconData icon, String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ElevatedButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 18),
            label: Text(text),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              visualDensity: VisualDensity.compact,
            ),
          ),
        );
    return Positioned(
      top: 8,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          color: Colors.black.withOpacity(0.6),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                btn(Icons.add, '添加', () => _addKey()),
                btn(Icons.restart_alt, '恢复默认', _resetDefaults),
                btn(Icons.check, '完成', _finishEditing),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwitch(Size size) {
    final left = (_switchPos.dx * size.width - _switchSize / 2)
        .clamp(0.0, math.max(0.0, size.width - _switchSize));
    var top = (_switchPos.dy * size.height - _switchSize / 2)
        .clamp(0.0, math.max(0.0, size.height - _switchSize));
    // Keep the switch clear of the open panel.
    final panelTop = _panelTop(size);
    if (panelTop != null && top + _switchSize > panelTop - 4) {
      top = math.max(0.0, panelTop - _switchSize - 8);
    }
    final on = _visible || _editing;
    return Positioned(
      left: left.toDouble(),
      top: top.toDouble(),
      width: _switchSize,
      height: _switchSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_editing) {
            _finishEditing();
            return;
          }
          _releaseAll();
          setState(() => _visible = !_visible);
          bind.mainSetLocalOption(key: _visibleKey, value: _visible ? 'Y' : 'N');
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          if (_editing) {
            _finishEditing();
          } else {
            _releaseAll();
            setState(() => _editing = true);
          }
        },
        // Dragging only in edit mode, so a slightly moving finger can't turn
        // the long press into a drag.
        onPanUpdate: !_editing ? null : (d) => setState(() {
          _switchPos = Offset(
            (_switchPos.dx + d.delta.dx / size.width).clamp(0.0, 1.0),
            (_switchPos.dy + d.delta.dy / size.height).clamp(0.0, 1.0),
          );
        }),
        onPanEnd: !_editing ? null : (_) {
          // Snap to the nearest edge.
          final p = _switchPos;
          final dl = p.dx * size.width;
          final dr = (1 - p.dx) * size.width;
          final dt = p.dy * size.height;
          final db = (1 - p.dy) * size.height;
          final m = [dl, dr, dt, db].reduce(math.min);
          setState(() {
            if (m == dl) {
              _switchPos = Offset(0, p.dy);
            } else if (m == dr) {
              _switchPos = Offset(1, p.dy);
            } else if (m == dt) {
              _switchPos = Offset(p.dx, 0);
            } else {
              _switchPos = Offset(p.dx, 1);
            }
          });
          _saveSwitch();
        },
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _editing
                ? Colors.amber
                : (on ? const Color(0xFF2196F3) : Colors.grey.shade600)
                    .withOpacity(0.85),
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Icon(
            _editing
                ? Icons.check
                : (on ? Icons.keyboard : Icons.keyboard_hide),
            size: 24,
            color: _editing ? Colors.black : Colors.white,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- editing

  void _finishEditing() {
    _save();
    setState(() {
      _editing = false;
      _visible = true;
    });
    bind.mainSetLocalOption(key: _visibleKey, value: 'Y');
  }

  void _addKey({bool float = true}) {
    final k = JkKey(
        id: _newId(),
        label: '新按键',
        key: 'VK_ESCAPE',
        x: 0.4,
        y: 0.35,
        float: float);
    setState(() => _keys.add(k));
    _save();
    _openEditor(k);
  }

  Future<void> _resetDefaults() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('恢复这台电脑当前方向的默认按键布局？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('恢复')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _keys = _defaults(_size));
    _save();
  }

  String _autoLabel(JkKey k) {
    if (k.type == JkType.scroll) return '滚动';
    if (k.type == JkType.mouse) {
      switch (k.mouse) {
        case MouseButtons.right:
          return '右键';
        case MouseButtons.wheel:
          return '中键';
        default:
          return '左键';
      }
    }
    final mac = _isMac;
    final parts = <String>[
      if (k.ctrl) mac ? '⌃' : 'Ctrl',
      if (k.alt) mac ? '⌥' : 'Alt',
      if (k.shift) mac ? '⇧' : 'Shift',
      if (k.meta) mac ? '⌘' : 'Win',
    ];
    final main = kJkMainKeys
        .firstWhere((e) => e.key == k.key,
            orElse: () => const MapEntry('', ''))
        .value;
    if (k.key.isNotEmpty) parts.add(main);
    return mac ? parts.join() : parts.join('+');
  }

  Future<void> _openEditor(JkKey k) async {
    final mac = _isMac;
    final labelCtl = TextEditingController(text: k.label);
    var autoLabel = k.label == _autoLabel(k);

    void changed(StateSetter setSheet) {
      if (autoLabel) {
        k.label = _autoLabel(k);
        labelCtl.text = k.label;
      }
      setSheet(() {});
      setState(() {});
    }

    Widget chips<T>(String title, List<MapEntry<T, String>> items, T value,
        void Function(T) onSel) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(width: 64, child: Text(title)),
          Expanded(
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final it in items)
                ChoiceChip(
                  label: Text(it.value),
                  selected: it.key == value,
                  onSelected: (_) => onSel(it.key),
                ),
            ]),
          ),
        ]),
      );
    }

    Widget slider(String title, double value, double min, double max,
        void Function(double) onChange, {String Function(double)? fmt}) {
      return Row(children: [
        SizedBox(width: 64, child: Text(title)),
        Expanded(
          child: Slider(
              value: value.clamp(min, max), min: min, max: max,
              onChanged: onChange),
        ),
        SizedBox(
            width: 44,
            child: Text(fmt != null ? fmt(value) : value.round().toString())),
      ]);
    }

    var deleted = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        return Padding(
          padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  const Text('编辑按键',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      deleted = true;
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label:
                        const Text('删除', style: TextStyle(color: Colors.red)),
                  ),
                ]),
                TextField(
                  controller: labelCtl,
                  decoration: const InputDecoration(labelText: '名称'),
                  onChanged: (v) {
                    autoLabel = false;
                    k.label = v;
                    setState(() {});
                  },
                ),
                chips<JkType>(
                    '类型',
                    const [
                      MapEntry(JkType.key, '键盘'),
                      MapEntry(JkType.mouse, '鼠标'),
                      MapEntry(JkType.scroll, '滚动条'),
                    ],
                    k.type, (v) {
                  k.type = v;
                  if (v == JkType.scroll) {
                    k.w = 46;
                    k.h = 130;
                  }
                  changed(setSheet);
                }),
                if (k.type == JkType.key) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      const SizedBox(width: 64, child: Text('主键')),
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: kJkMainKeys.any((e) => e.key == k.key)
                              ? k.key
                              : '',
                          items: [
                            for (final e in kJkMainKeys)
                              DropdownMenuItem(
                                  value: e.key, child: Text(e.value)),
                          ],
                          onChanged: (v) {
                            k.key = v ?? '';
                            changed(setSheet);
                          },
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      const SizedBox(width: 64, child: Text('修饰键')),
                      Expanded(
                        child: Wrap(spacing: 6, children: [
                          FilterChip(
                              label: Text(mac ? '⌃ Control' : 'Ctrl'),
                              selected: k.ctrl,
                              onSelected: (v) {
                                k.ctrl = v;
                                changed(setSheet);
                              }),
                          FilterChip(
                              label: Text(mac ? '⌥ Option' : 'Alt'),
                              selected: k.alt,
                              onSelected: (v) {
                                k.alt = v;
                                changed(setSheet);
                              }),
                          FilterChip(
                              label: Text(mac ? '⇧ Shift' : 'Shift'),
                              selected: k.shift,
                              onSelected: (v) {
                                k.shift = v;
                                changed(setSheet);
                              }),
                          FilterChip(
                              label: Text(mac ? '⌘ Command' : 'Win'),
                              selected: k.meta,
                              onSelected: (v) {
                                k.meta = v;
                                changed(setSheet);
                              }),
                        ]),
                      ),
                    ]),
                  ),
                ],
                if (k.type == JkType.mouse)
                  chips<MouseButtons>(
                      '按钮',
                      const [
                        MapEntry(MouseButtons.left, '左键'),
                        MapEntry(MouseButtons.right, '右键'),
                        MapEntry(MouseButtons.wheel, '中键'),
                      ],
                      k.mouse, (v) {
                    k.mouse = v;
                    changed(setSheet);
                  }),
                if (k.type != JkType.scroll)
                  chips<JkTrigger>(
                      '触发',
                      const [
                        MapEntry(JkTrigger.tap, '点按'),
                        MapEntry(JkTrigger.hold, '按住'),
                        MapEntry(JkTrigger.toggle, '切换'),
                      ],
                      k.trigger, (v) {
                    k.trigger = v;
                    changed(setSheet);
                  }),
                if (k.type == JkType.key && k.trigger == JkTrigger.hold)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('按住连发'),
                    value: k.repeat,
                    onChanged: (v) {
                      k.repeat = v;
                      changed(setSheet);
                    },
                  ),
                if (k.type == JkType.mouse && k.trigger == JkTrigger.tap)
                  chips<int>(
                      '次数',
                      const [
                        MapEntry(1, '单击'),
                        MapEntry(2, '双击'),
                        MapEntry(3, '三击'),
                      ],
                      k.clicks, (v) {
                    k.clicks = v;
                    changed(setSheet);
                  }),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('浮在画面上'),
                  subtitle: const Text('关闭后只在按键面板「我的」里显示'),
                  value: k.float,
                  onChanged: (v) {
                    k.float = v;
                    changed(setSheet);
                  },
                ),
                const SizedBox(height: 8),
                slider('宽度', k.w, 28, 260, (v) {
                  k.w = v;
                  changed(setSheet);
                }),
                slider('高度', k.h, 28, 260, (v) {
                  k.h = v;
                  changed(setSheet);
                }),
                slider('不透明度', k.opacity, 0.15, 1.0, (v) {
                  k.opacity = v;
                  changed(setSheet);
                }, fmt: (v) => '${(v * 100).round()}%'),
                const SizedBox(height: 8),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('完成')),
              ],
            ),
          ),
        );
      }),
    );
    if (!mounted) return;
    setState(() {
      if (deleted) _keys.removeWhere((e) => e.id == k.id);
    });
    _save();
  }
}
