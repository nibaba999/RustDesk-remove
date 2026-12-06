// Jakarta fork: customizable on-screen keys for the mobile remote page.
//
// - Keys float above the remote image; touches outside them still reach the
//   normal touch/trackpad handling underneath.
// - Key kinds: keyboard keys and shortcuts, mouse buttons, a scroll wheel,
//   a slide button (scroll / arrows / page / zoom), a joystick (arrows or
//   WASD), a touch/trackpad mode switch and the phone keyboard.
// - Each key has a size level (1-10), opacity, colour, shape and an icon
//   (picked automatically from what the key does, or chosen by hand).
// - An edge switch shows/hides the keys (tap) and enters edit mode (long
//   press). In edit mode a tap selects a key (quick size/opacity panel), a
//   second tap opens the full editor, dragging moves it.
// - Layouts are stored per peer id and per orientation, and can be saved as
//   named schemes, shared as text codes and loaded from built-in templates.
// - A docked key panel (jakarta_panel.dart) holds the common shortcuts, a
//   full keyboard with sticky modifiers, function keys and the user's own
//   keys.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/input_model.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';

part 'jakarta_icons.dart';
part 'jakarta_editor.dart';
part 'jakarta_panel.dart';
part 'jakarta_presets.dart';

/// Opens/closes the docked key panel; toggled from the remote page's bottom bar.
final ValueNotifier<bool> jkPanelOpen = ValueNotifier(false);

/// How many of our own text fields (key editor, send-text dialog...) are
/// open. While it is above zero the remote page must not grab the input
/// method for remote typing, so the phone keyboard types into our field.
final ValueNotifier<int> jkLocalTextInput = ValueNotifier(0);

/// Runs [body] (which shows a dialog or sheet with a text field) with the
/// phone keyboard routed to our own fields instead of the remote computer.
Future<T> jkWithLocalInput<T>(Future<T> Function() body) async {
  jkLocalTextInput.value += 1;
  if (isAndroid) {
    // The remote page sets FLAG_ALT_FOCUSABLE_IM once the picture arrives,
    // which keeps the input method away from every text field.
    await gFFI.invokeMethod('enable_soft_keyboard', true);
  }
  try {
    return await body();
  } finally {
    jkLocalTextInput.value = math.max(0, jkLocalTextInput.value - 1);
    if (jkLocalTextInput.value == 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      if (isAndroid) gFFI.invokeMethod('enable_soft_keyboard', false);
    }
  }
}

/// `scroll` is the slide button (the name is kept for saved layouts).
enum JkType { key, mouse, scroll, wheel, joystick, mode, keyboard }

enum JkTrigger { tap, hold, toggle }

const Map<JkType, String> kJkTypeNames = {
  JkType.key: '按键/快捷键',
  JkType.mouse: '鼠标按键',
  JkType.wheel: '滚轮',
  JkType.scroll: '滑动条',
  JkType.joystick: '摇杆',
  JkType.mode: '触控板/触屏切换',
  JkType.keyboard: '手机键盘',
};

const kJkColors = [
  Color(0xFF1E2329),
  Color(0xFF2E6FD0),
  Color(0xFF2E9E5B),
  Color(0xFFD04545),
  Color(0xFFE08A2E),
  Color(0xFF7A52C7),
  Color(0xFF2A9DA8),
  Color(0xFFF2F3F5),
];
const kJkColorNames = ['深灰', '蓝', '绿', '红', '橙', '紫', '青', '白'];
const kJkShapeNames = ['圆角', '圆形', '胶囊', '方形'];
const kJkSlideNames = ['上下滚动', '左右滚动', '↑↓ 方向键', '←→ 方向键', '翻页', '缩放画面'];
const kJkIconModeNames = ['图标+文字', '仅图标', '仅文字'];
const kJkMaxKeys = 40;
const kJkIconWithText = 0, kJkIconOnly = 1, kJkTextOnly = 2;
const _kJkLit = Color(0xFF2E7ADB);

/// Key names understood by `sessionInputKey` (see KEY_MAP in src/client.rs),
/// grouped for the key picker. The first groups are the everyday keys, the
/// last one the rarely used ones.
final List<(String, List<MapEntry<String, String>>)> kJkKeyGroups = [
  ('常用', [
    MapEntry('VK_CONTROL', 'Ctrl'),
    MapEntry('VK_SHIFT', 'Shift'),
    MapEntry('VK_MENU', 'Alt'),
    MapEntry('Meta', 'Win'),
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
  ]),
  ('修饰键', [
    MapEntry('VK_CONTROL', 'Ctrl'),
    MapEntry('VK_SHIFT', 'Shift'),
    MapEntry('VK_MENU', 'Alt'),
    MapEntry('Meta', 'Win'),
    MapEntry('RControl', '右Ctrl'),
    MapEntry('RShift', '右Shift'),
    MapEntry('RAlt', '右Alt'),
    MapEntry('RWin', '右Win'),
    MapEntry('VK_CAPITAL', 'CapsLock'),
  ]),
  ('方向与编辑', [
    MapEntry('VK_UP', '↑'),
    MapEntry('VK_DOWN', '↓'),
    MapEntry('VK_LEFT', '←'),
    MapEntry('VK_RIGHT', '→'),
    MapEntry('VK_HOME', 'Home'),
    MapEntry('VK_END', 'End'),
    MapEntry('VK_PRIOR', 'PageUp'),
    MapEntry('VK_NEXT', 'PageDown'),
    MapEntry('VK_INSERT', 'Insert'),
    MapEntry('VK_DELETE', 'Delete'),
    MapEntry('VK_BACK', 'Backspace'),
    MapEntry('VK_RETURN', 'Enter'),
    MapEntry('VK_TAB', 'Tab'),
    MapEntry('VK_SPACE', 'Space'),
    MapEntry('VK_ESCAPE', 'Esc'),
  ]),
  ('字母', [
    for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) MapEntry('VK_$c', c),
  ]),
  ('数字', [
    for (final c in '1234567890'.split('')) MapEntry('VK_$c', c),
  ]),
  ('符号', [
    MapEntry('VK_MINUS', '-'),
    MapEntry('VK_PLUS', '='),
    MapEntry('VK_LBRACKET', '['),
    MapEntry('VK_RBRACKET', ']'),
    MapEntry('VK_BACKSLASH', '\\'),
    MapEntry('VK_SEMICOLON', ';'),
    MapEntry('VK_QUOTE', "'"),
    MapEntry('VK_COMMA', ','),
    MapEntry('VK_SLASH', '/'),
  ]),
  ('功能键', [
    for (var i = 1; i <= 12; i++) MapEntry('VK_F$i', 'F$i'),
  ]),
  ('小键盘', [
    for (var i = 0; i <= 9; i++) MapEntry('VK_NUMPAD$i', '小键盘$i'),
    MapEntry('VK_ADD', '小键盘+'),
    MapEntry('VK_SUBTRACT', '小键盘-'),
    MapEntry('VK_MULTIPLY', '小键盘*'),
    MapEntry('VK_DIVIDE', '小键盘/'),
    MapEntry('VK_DECIMAL', '小键盘.'),
    MapEntry('VK_ENTER', '小键盘Enter'),
    MapEntry('VK_SEPARATOR', '小键盘分隔'),
  ]),
  ('不常用', [
    MapEntry('VK_SNAPSHOT', 'PrintScreen'),
    MapEntry('VK_PAUSE', 'Pause'),
    MapEntry('VK_SCROLL', 'ScrollLock'),
    MapEntry('Apps', '菜单键'),
    MapEntry('VK_SLEEP', '睡眠'),
    MapEntry('VK_HELP', 'Help'),
    MapEntry('VK_CLEAR', 'Clear'),
    MapEntry('VK_SELECT', 'Select'),
    MapEntry('VK_PRINT', 'Print'),
    MapEntry('VK_EXECUTE', 'Execute'),
    MapEntry('VK_CANCEL', 'Cancel'),
    MapEntry('VK_CONVERT', '变换'),
    MapEntry('VK_KANA', '假名'),
    MapEntry('VK_HANGUL', '韩/英'),
    MapEntry('VK_HANJA', '汉字'),
    MapEntry('VK_KANJI', '漢字'),
    MapEntry('VK_JUNJA', 'Junja'),
    MapEntry('VK_FINAL', 'Final'),
  ]),
];

/// Every key once, in picker order; '' is "no main key".
final List<MapEntry<String, String>> kJkMainKeys = () {
  final seen = <String>{''};
  final list = [const MapEntry('', '（无）')];
  for (final g in kJkKeyGroups) {
    for (final e in g.$2) {
      if (seen.add(e.key)) list.add(e);
    }
  }
  return list;
}();

final Map<String, String> _kJkKeyNames = {
  for (final e in kJkMainKeys) e.key: e.value,
};

/// Most keys in one combination (auxiliary keys plus the main key).
const kJkMaxComboKeys = 6;

/// Display name of a key code; modifiers follow the remote's platform.
String jkKeyName(String code, bool mac, {bool short = false}) {
  if (mac) {
    switch (code) {
      case 'VK_CONTROL':
        return short ? '⌃' : '⌃Control';
      case 'VK_SHIFT':
        return short ? '⇧' : '⇧Shift';
      case 'VK_MENU':
        return short ? '⌥' : '⌥Option';
      case 'Meta':
        return short ? '⌘' : '⌘Command';
      case 'RControl':
        return '右⌃';
      case 'RShift':
        return '右⇧';
      case 'RAlt':
        return '右⌥';
      case 'RWin':
        return '右⌘';
    }
  }
  return _kJkKeyNames[code] ?? code;
}

const kJkModCodes = {
  'VK_CONTROL',
  'VK_SHIFT',
  'VK_MENU',
  'Meta',
  'RControl',
  'RShift',
  'RAlt',
  'RWin',
};

const _kModCtrl = 'VK_CONTROL';
const _kModShift = 'VK_SHIFT';
const _kModAlt = 'VK_MENU';
const _kModMeta = 'Meta';

class JkKey {
  String id;

  /// Shown name; empty means automatic (from what the key does).
  String label;
  JkType type;
  String key;
  bool ctrl;
  bool shift;
  bool alt;
  bool meta;

  /// Extra keys held together with the main key, in press order. Any key
  /// except the four left modifiers (those are [ctrl]/[shift]/[alt]/[meta]).
  List<String> aux;
  JkTrigger trigger;
  bool repeat;
  MouseButtons mouse;
  int clicks;

  /// Top-left corner as a fraction of the overlay size.
  double x;
  double y;

  /// Size in logical pixels, derived from [size].
  double w;
  double h;
  double opacity;

  /// Shown floating on the remote image (otherwise only in the panel).
  bool float;

  /// Size level 1..10; 0 = derive from [w]/[h] (older layouts).
  int size;

  /// "" automatic, "none" text only, otherwise an icon id.
  String icon;
  int iconMode;
  int color;
  int shape;

  /// Wheel: 0 two-way (top half up, bottom half down), 1 up, -1 down.
  int wheel;

  /// Slide button output, index into [kJkSlideNames].
  int slide;

  /// Joystick: 0 arrow keys, 1 WASD.
  int stick;

  JkKey({
    required this.id,
    this.label = '',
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
    this.w = 36,
    this.h = 36,
    this.opacity = 0.8,
    this.float = true,
    this.size = 4,
    this.icon = '',
    this.iconMode = kJkIconWithText,
    this.color = 0,
    this.shape = 0,
    this.wheel = 0,
    this.slide = 0,
    this.stick = 0,
    List<String>? aux,
  }) : aux = [...?aux] {
    normalize();
  }

  static const _kLeftMods = [_kModCtrl, _kModShift, _kModAlt, _kModMeta];

  /// All auxiliary keys (modifiers first, then [aux]), as the editor shows
  /// them.
  List<String> get auxAll => [...mods, ...aux];

  set auxAll(List<String> v) {
    ctrl = v.contains(_kModCtrl);
    shift = v.contains(_kModShift);
    alt = v.contains(_kModAlt);
    meta = v.contains(_kModMeta);
    final seen = <String>{};
    aux = [
      for (final a in v)
        if (!_kLeftMods.contains(a) && a != key && seen.add(a)) a
    ];
  }

  /// Every key of the combination, main key last.
  List<String> get allCodes => [...auxAll, if (key.isNotEmpty) key];

  /// A tap key made only of modifiers (Ctrl, ⇧, right Alt, …). Tapping it
  /// arms the modifiers for the next key instead of sending them alone.
  bool get modifierOnly =>
      type == JkType.key &&
      trigger == JkTrigger.tap &&
      allCodes.isNotEmpty &&
      allCodes.every(kJkModCodes.contains);

  /// Number of keys pressed together.
  int get comboSize => auxAll.length + (key.isEmpty ? 0 : 1);

  List<String> get mods => [
        if (ctrl) _kModCtrl,
        if (shift) _kModShift,
        if (alt) _kModAlt,
        if (meta) _kModMeta,
      ];

  bool get horizontalSlide => slide == 1 || slide == 3;

  bool get isArrow =>
      type == JkType.key &&
      !ctrl &&
      !shift &&
      !alt &&
      !meta &&
      aux.isEmpty &&
      const ['VK_UP', 'VK_DOWN', 'VK_LEFT', 'VK_RIGHT'].contains(key);

  String get mainName => key.isEmpty ? '' : jkKeyName(key, false);

  static double _base(int level) => 20.0 + 4 * level.clamp(1, 10);

  /// Width and height in logical pixels for a size level.
  static Size dims(JkType type, int level, bool horizontal) {
    final b = _base(level);
    switch (type) {
      case JkType.wheel:
        return Size((b * 0.8).roundToDouble(), (b * 1.4).roundToDouble());
      case JkType.joystick:
        final d = (b * 2.3).roundToDouble();
        return Size(d, d);
      case JkType.scroll:
        final across = (b * 0.8).roundToDouble() + 20;
        final along = (b * 2.4).roundToDouble() + 20;
        return horizontal ? Size(along, across) : Size(across, along);
      default:
        return Size(b, b);
    }
  }

  static int levelFor(JkType type, double w, double h) {
    double base;
    switch (type) {
      case JkType.wheel:
        base = h / 1.4;
        break;
      case JkType.joystick:
        base = w / 2.3;
        break;
      case JkType.scroll:
        base = (math.max(w, h) - 20) / 2.4;
        break;
      default:
        base = math.max(w, h);
    }
    return ((base - 20) / 4).round().clamp(1, 10);
  }

  /// Resolves the size level, recomputes w/h from it and snaps opacity.
  void normalize() {
    if (size < 1 || size > 10) size = levelFor(type, w, h);
    final d = dims(type, size, horizontalSlide);
    w = d.width;
    h = d.height;
    opacity = ((opacity * 10).round() / 10).clamp(0.1, 1.0);
  }

  /// What the key does, in words (also the automatic name).
  String describe(bool mac) {
    switch (type) {
      case JkType.mouse:
        final b = mouse == MouseButtons.right
            ? '右键'
            : mouse == MouseButtons.wheel
                ? '中键'
                : '左键';
        return (clicks == 2 ? '双击' : clicks == 3 ? '三击' : '') + b;
      case JkType.wheel:
        return wheel == 0 ? '滚轮' : (wheel > 0 ? '滚轮↑' : '滚轮↓');
      case JkType.mode:
        return '触控板/触屏';
      case JkType.keyboard:
        return '键盘';
      case JkType.scroll:
        return const ['滚动', '横向滚动', '↑↓', '←→', '翻页', '缩放'][slide.clamp(0, 5)];
      case JkType.joystick:
        return stick == 1 ? 'WASD' : '方向';
      case JkType.key:
        final parts = <String>[
          if (ctrl) mac ? '⌃' : 'Ctrl',
          if (alt) mac ? '⌥' : 'Alt',
          if (shift) mac ? '⇧' : 'Shift',
          if (meta) mac ? '⌘' : 'Win',
        ];
        final rest = [
          for (final a in aux) jkKeyName(a, mac, short: true),
          if (key.isNotEmpty) jkKeyName(key, mac, short: true),
        ];
        if (parts.isEmpty && rest.isEmpty) return '—';
        if (mac && aux.isEmpty) return parts.join() + rest.join();
        return [...parts, ...rest].join('+');
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'type': type.name,
        'key': key,
        'ctrl': ctrl,
        'shift': shift,
        'alt': alt,
        'meta': meta,
        'aux': aux,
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
        'size': size,
        'icon': icon,
        'iconMode': iconMode,
        'color': color,
        'shape': shape,
        'wheel': wheel,
        'slide': slide,
        'stick': stick,
      };

  JkKey copy() => JkKey.fromJson(toJson());

  /// A copy with extra modifiers turned on (same id).
  JkKey withMods(Iterable<String> extra) {
    final k = copy();
    final all = k.auxAll;
    for (final m in extra) {
      if (!all.contains(m) && m != k.key) all.add(m);
    }
    k.auxAll = all;
    return k;
  }

  /// Copies everything but the id from [o].
  void assign(JkKey o) {
    final c = o.copy();
    label = c.label;
    type = c.type;
    key = c.key;
    ctrl = c.ctrl;
    shift = c.shift;
    alt = c.alt;
    meta = c.meta;
    aux = c.aux;
    trigger = c.trigger;
    repeat = c.repeat;
    mouse = c.mouse;
    clicks = c.clicks;
    x = c.x;
    y = c.y;
    w = c.w;
    h = c.h;
    opacity = c.opacity;
    float = c.float;
    size = c.size;
    icon = c.icon;
    iconMode = c.iconMode;
    color = c.color;
    shape = c.shape;
    wheel = c.wheel;
    slide = c.slide;
    stick = c.stick;
  }

  static T _enum<T extends Enum>(List<T> values, dynamic name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  static double _d(dynamic v, double fallback) =>
      v is num && v.isFinite ? v.toDouble() : fallback;
  static int _i(dynamic v, int fallback, int lo, int hi) =>
      (v is num ? v.toInt() : fallback).clamp(lo, hi);

  factory JkKey.fromJson(Map<String, dynamic> m) {
    var icon = (m['icon'] ?? '').toString();
    if (icon.isNotEmpty &&
        icon != 'none' &&
        icon != 'cap' &&
        jkIconDef(icon) == null) {
      icon = '';
    }
    final key = (m['key'] ?? '').toString();
    final aux = <String>[];
    if (m['aux'] is List) {
      for (final a in m['aux'] as List) {
        final c = a.toString();
        if (c.isNotEmpty &&
            _kJkKeyNames.containsKey(c) &&
            !_kLeftMods.contains(c) &&
            c != key &&
            !aux.contains(c) &&
            aux.length < kJkMaxComboKeys - 1) {
          aux.add(c);
        }
      }
    }
    var label = (m['label'] ?? '').toString();
    if (label.length > 12) label = label.substring(0, 12);
    return JkKey(
      id: (m['id'] ?? '').toString(),
      label: label,
      type: _enum(JkType.values, m['type'], JkType.key),
      key: _kJkKeyNames.containsKey(key) ? key : '',
      ctrl: m['ctrl'] == true,
      shift: m['shift'] == true,
      alt: m['alt'] == true,
      meta: m['meta'] == true,
      aux: aux,
      trigger: _enum(JkTrigger.values, m['trigger'], JkTrigger.tap),
      repeat: m['repeat'] == true,
      mouse: _enum(MouseButtons.values, m['mouse'], MouseButtons.left),
      clicks: _i(m['clicks'], 1, 1, 3),
      x: _d(m['x'], 0.1).clamp(0.0, 1.0),
      y: _d(m['y'], 0.1).clamp(0.0, 1.0),
      w: _d(m['w'], 36).clamp(16.0, 400.0),
      h: _d(m['h'], 36).clamp(16.0, 400.0),
      opacity: _d(m['opacity'], 0.8),
      float: m['float'] != false,
      size: _i(m['size'], 0, 0, 10),
      icon: icon,
      iconMode: _i(m['iconMode'], kJkIconWithText, 0, 2),
      color: _i(m['color'], 0, 0, kJkColors.length - 1),
      shape: _i(m['shape'], 0, 0, 3),
      wheel: _i(m['wheel'], 0, -1, 1),
      slide: _i(m['slide'], 0, 0, 5),
      stick: _i(m['stick'], 0, 0, 1),
    );
  }
}

/// A ready-made shortcut for the key editor.
class JkCombo {
  final String name;
  final String key;
  final bool ctrl, shift, alt, meta;
  const JkCombo(this.name, this.key,
      {this.ctrl = false, this.shift = false, this.alt = false, this.meta = false});
}

List<JkCombo> jkCombos(bool mac) {
  final list = <JkCombo>[];
  if (mac) {
    list.addAll(const [
      JkCombo('复制', 'VK_C', meta: true),
      JkCombo('粘贴', 'VK_V', meta: true),
      JkCombo('剪切', 'VK_X', meta: true),
      JkCombo('撤销', 'VK_Z', meta: true),
      JkCombo('重做', 'VK_Z', meta: true, shift: true),
      JkCombo('全选', 'VK_A', meta: true),
      JkCombo('保存', 'VK_S', meta: true),
      JkCombo('查找', 'VK_F', meta: true),
      JkCombo('切换应用', 'VK_TAB', meta: true),
      JkCombo('关闭窗口', 'VK_W', meta: true),
      JkCombo('退出应用', 'VK_Q', meta: true),
      JkCombo('新建标签', 'VK_T', meta: true),
      JkCombo('刷新', 'VK_R', meta: true),
      JkCombo('Spotlight', 'VK_SPACE', meta: true),
      JkCombo('区域截图', 'VK_4', meta: true, shift: true),
      JkCombo('全屏截图', 'VK_3', meta: true, shift: true),
      JkCombo('强制退出', 'VK_ESCAPE', meta: true, alt: true),
      JkCombo('锁屏', 'VK_Q', meta: true, ctrl: true),
      JkCombo('调度中心', 'VK_UP', ctrl: true),
      JkCombo('移到废纸篓', 'VK_BACK', meta: true),
      JkCombo('行首', 'VK_LEFT', meta: true),
      JkCombo('行尾', 'VK_RIGHT', meta: true),
      JkCombo('按词左移', 'VK_LEFT', alt: true),
      JkCombo('按词右移', 'VK_RIGHT', alt: true),
    ]);
  } else {
    list.addAll(const [
      JkCombo('复制', 'VK_C', ctrl: true),
      JkCombo('粘贴', 'VK_V', ctrl: true),
      JkCombo('剪切', 'VK_X', ctrl: true),
      JkCombo('撤销', 'VK_Z', ctrl: true),
      JkCombo('重做', 'VK_Y', ctrl: true),
      JkCombo('全选', 'VK_A', ctrl: true),
      JkCombo('保存', 'VK_S', ctrl: true),
      JkCombo('查找', 'VK_F', ctrl: true),
      JkCombo('切换应用', 'VK_TAB', alt: true),
      JkCombo('关闭标签', 'VK_W', ctrl: true),
      JkCombo('关闭窗口', 'VK_F4', alt: true),
      JkCombo('新建标签', 'VK_T', ctrl: true),
      JkCombo('刷新', 'VK_F5'),
      JkCombo('开始菜单', '', meta: true),
      JkCombo('显示桌面', 'VK_D', meta: true),
      JkCombo('资源管理器', 'VK_E', meta: true),
      JkCombo('运行', 'VK_R', meta: true),
      JkCombo('锁屏', 'VK_L', meta: true),
      JkCombo('截图', 'VK_S', meta: true, shift: true),
      JkCombo('任务管理器', 'VK_ESCAPE', ctrl: true, shift: true),
      JkCombo('行首', 'VK_HOME'),
      JkCombo('行尾', 'VK_END'),
      JkCombo('按词左移', 'VK_LEFT', ctrl: true),
      JkCombo('按词右移', 'VK_RIGHT', ctrl: true),
    ]);
  }
  for (var f = 1; f <= 12; f++) {
    list.add(JkCombo('F$f', 'VK_F$f'));
  }
  for (final k in const [
    'VK_ESCAPE',
    'VK_RETURN',
    'VK_TAB',
    'VK_SPACE',
    'VK_BACK',
    'VK_DELETE',
    'VK_PRIOR',
    'VK_NEXT'
  ]) {
    list.add(JkCombo(_kJkKeyNames[k]!, k));
  }
  return list;
}

/// Sends key and mouse events for the overlay and remembers everything that
/// is currently held, so it can all be released at once.
class JkSender {
  final FFI ffi;
  final Map<String, int> _modCount = {};

  JkSender(this.ffi);

  bool get _allowed => ffi.ffiModel.keyboard && !ffi.ffiModel.viewOnly;

  void _raw(String name,
      {required bool down, required bool press, List<String> mods = const []}) {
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

  /// Short gap between the events of a combination. macOS only runs system
  /// shortcuts (⌃← switch desktop, Mission Control, …) for real key-down
  /// events in order, not for one key event with modifier flags.
  static const _gap = Duration(milliseconds: 15);

  Future<void> keyTap(JkKey k) async {
    if (!_allowed) return;
    final mods = k.mods;
    final pre = [...mods, ...k.aux];
    if (pre.isEmpty) {
      if (k.key.isEmpty) return;
      // A single key: one press event (modifiers held by a hold/toggle key
      // ride along as flags and stay down on their own).
      _raw(k.key, down: true, press: true, mods: _modCount.keys.toList());
      return;
    }
    // A combination, pressed the way fingers do it: first key down, second
    // key down, …, main key down and up, then let go in reverse order.
    if (await _mapCombo([...pre, if (k.key.isNotEmpty) k.key])) return;
    for (final m in pre) {
      _modDown(m);
      await Future.delayed(_gap);
    }
    if (k.key.isNotEmpty) {
      final held = _modCount.keys.toList();
      _raw(k.key, down: true, press: false, mods: held);
      await Future.delayed(_gap);
      _raw(k.key, down: false, press: false, mods: held);
      await Future.delayed(_gap);
    }
    for (final m in pre.reversed) {
      _modUp(m);
    }
  }

  /// Physical keys (USB HID usage) for map-mode sending.
  static final Map<String, PhysicalKeyboardKey> _phys = () {
    final m = <String, PhysicalKeyboardKey>{
      'VK_CONTROL': PhysicalKeyboardKey.controlLeft,
      'VK_SHIFT': PhysicalKeyboardKey.shiftLeft,
      'VK_MENU': PhysicalKeyboardKey.altLeft,
      'Meta': PhysicalKeyboardKey.metaLeft,
      'RControl': PhysicalKeyboardKey.controlRight,
      'RShift': PhysicalKeyboardKey.shiftRight,
      'RAlt': PhysicalKeyboardKey.altRight,
      'RWin': PhysicalKeyboardKey.metaRight,
      'VK_CAPITAL': PhysicalKeyboardKey.capsLock,
      'VK_ESCAPE': PhysicalKeyboardKey.escape,
      'VK_TAB': PhysicalKeyboardKey.tab,
      'VK_RETURN': PhysicalKeyboardKey.enter,
      'VK_SPACE': PhysicalKeyboardKey.space,
      'VK_BACK': PhysicalKeyboardKey.backspace,
      'VK_DELETE': PhysicalKeyboardKey.delete,
      'VK_INSERT': PhysicalKeyboardKey.insert,
      'VK_UP': PhysicalKeyboardKey.arrowUp,
      'VK_DOWN': PhysicalKeyboardKey.arrowDown,
      'VK_LEFT': PhysicalKeyboardKey.arrowLeft,
      'VK_RIGHT': PhysicalKeyboardKey.arrowRight,
      'VK_HOME': PhysicalKeyboardKey.home,
      'VK_END': PhysicalKeyboardKey.end,
      'VK_PRIOR': PhysicalKeyboardKey.pageUp,
      'VK_NEXT': PhysicalKeyboardKey.pageDown,
      'VK_MINUS': PhysicalKeyboardKey.minus,
      'VK_PLUS': PhysicalKeyboardKey.equal,
      'VK_LBRACKET': PhysicalKeyboardKey.bracketLeft,
      'VK_RBRACKET': PhysicalKeyboardKey.bracketRight,
      'VK_BACKSLASH': PhysicalKeyboardKey.backslash,
      'VK_SEMICOLON': PhysicalKeyboardKey.semicolon,
      'VK_QUOTE': PhysicalKeyboardKey.quote,
      'VK_COMMA': PhysicalKeyboardKey.comma,
      'VK_SLASH': PhysicalKeyboardKey.slash,
      'VK_SNAPSHOT': PhysicalKeyboardKey.printScreen,
      'VK_PAUSE': PhysicalKeyboardKey.pause,
      'VK_SCROLL': PhysicalKeyboardKey.scrollLock,
      'Apps': PhysicalKeyboardKey.contextMenu,
      'VK_ADD': PhysicalKeyboardKey.numpadAdd,
      'VK_SUBTRACT': PhysicalKeyboardKey.numpadSubtract,
      'VK_MULTIPLY': PhysicalKeyboardKey.numpadMultiply,
      'VK_DIVIDE': PhysicalKeyboardKey.numpadDivide,
      'VK_DECIMAL': PhysicalKeyboardKey.numpadDecimal,
      'VK_ENTER': PhysicalKeyboardKey.numpadEnter,
    };
    const letters = [
      PhysicalKeyboardKey.keyA, PhysicalKeyboardKey.keyB,
      PhysicalKeyboardKey.keyC, PhysicalKeyboardKey.keyD,
      PhysicalKeyboardKey.keyE, PhysicalKeyboardKey.keyF,
      PhysicalKeyboardKey.keyG, PhysicalKeyboardKey.keyH,
      PhysicalKeyboardKey.keyI, PhysicalKeyboardKey.keyJ,
      PhysicalKeyboardKey.keyK, PhysicalKeyboardKey.keyL,
      PhysicalKeyboardKey.keyM, PhysicalKeyboardKey.keyN,
      PhysicalKeyboardKey.keyO, PhysicalKeyboardKey.keyP,
      PhysicalKeyboardKey.keyQ, PhysicalKeyboardKey.keyR,
      PhysicalKeyboardKey.keyS, PhysicalKeyboardKey.keyT,
      PhysicalKeyboardKey.keyU, PhysicalKeyboardKey.keyV,
      PhysicalKeyboardKey.keyW, PhysicalKeyboardKey.keyX,
      PhysicalKeyboardKey.keyY, PhysicalKeyboardKey.keyZ,
    ];
    for (var i = 0; i < 26; i++) {
      m['VK_${String.fromCharCode(65 + i)}'] = letters[i];
    }
    const digits = [
      PhysicalKeyboardKey.digit0, PhysicalKeyboardKey.digit1,
      PhysicalKeyboardKey.digit2, PhysicalKeyboardKey.digit3,
      PhysicalKeyboardKey.digit4, PhysicalKeyboardKey.digit5,
      PhysicalKeyboardKey.digit6, PhysicalKeyboardKey.digit7,
      PhysicalKeyboardKey.digit8, PhysicalKeyboardKey.digit9,
    ];
    const numpad = [
      PhysicalKeyboardKey.numpad0, PhysicalKeyboardKey.numpad1,
      PhysicalKeyboardKey.numpad2, PhysicalKeyboardKey.numpad3,
      PhysicalKeyboardKey.numpad4, PhysicalKeyboardKey.numpad5,
      PhysicalKeyboardKey.numpad6, PhysicalKeyboardKey.numpad7,
      PhysicalKeyboardKey.numpad8, PhysicalKeyboardKey.numpad9,
    ];
    for (var i = 0; i < 10; i++) {
      m['VK_$i'] = digits[i];
      m['VK_NUMPAD$i'] = numpad[i];
    }
    const fkeys = [
      PhysicalKeyboardKey.f1, PhysicalKeyboardKey.f2, PhysicalKeyboardKey.f3,
      PhysicalKeyboardKey.f4, PhysicalKeyboardKey.f5, PhysicalKeyboardKey.f6,
      PhysicalKeyboardKey.f7, PhysicalKeyboardKey.f8, PhysicalKeyboardKey.f9,
      PhysicalKeyboardKey.f10, PhysicalKeyboardKey.f11, PhysicalKeyboardKey.f12,
    ];
    for (var i = 0; i < 12; i++) {
      m['VK_F${i + 1}'] = fkeys[i];
    }
    return m;
  }();

  Future<void> _mapChain = Future.value();

  /// Sends a combination as physical key presses ("map" keyboard mode), the
  /// way a real keyboard would. The computer then builds its own native key
  /// events, so system shortcuts work: on a Mac, ⌃← (switch desktop) and
  /// ⌃↑ need the Fn flag a real arrow key carries, which the legacy key
  /// path does not set. Returns false if this path can't be used.
  Future<bool> _mapCombo(List<String> codes) async {
    if (codes.isEmpty || !codes.every(_phys.containsKey)) return false;
    final sid = ffi.sessionId;
    if (!bind.sessionIsKeyboardModeSupported(
        sessionId: sid, mode: kKeyMapMode)) {
      return false;
    }
    final done = Completer<void>();
    final prev = _mapChain;
    _mapChain = done.future;
    await prev;
    try {
      final old = await bind.sessionGetKeyboardMode(sessionId: sid);
      if (old != kKeyMapMode) {
        await bind.sessionSetKeyboardMode(sessionId: sid, value: kKeyMapMode);
      }
      void hid(String c, bool down) => bind.sessionHandleFlutterKeyEvent(
          sessionId: sid,
          character: '',
          usbHid: _phys[c]!.usbHidUsage & 0xFFFF,
          lockModes: 0,
          downOrUp: down);
      for (var i = 0; i < codes.length; i++) {
        hid(codes[i], true);
        await Future.delayed(_gap);
      }
      for (final c in codes.reversed) {
        hid(c, false);
        await Future.delayed(_gap);
      }
      if (old != null && old != kKeyMapMode) {
        await bind.sessionSetKeyboardMode(sessionId: sid, value: old);
      }
    } finally {
      done.complete();
    }
    return true;
  }

  /// Holds [mods] down around a mouse click (e.g. Ctrl+click).
  Future<void> mouseTapWith(JkKey k, Iterable<String> mods) async {
    if (!_allowed) return;
    final list = mods.toList();
    for (final m in list) {
      _modDown(m);
    }
    if (list.isNotEmpty) await Future.delayed(_gap);
    await mouseTap(k);
    if (list.isNotEmpty) await Future.delayed(_gap);
    for (final m in list.reversed) {
      _modUp(m);
    }
  }

  void keyDown(JkKey k) {
    if (!_allowed) return;
    final mods = k.mods;
    for (final m in mods) {
      _modDown(m);
    }
    for (final a in k.aux) {
      _modDown(a);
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
    for (final a in k.aux.reversed) {
      _modUp(a);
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

  /// Positive scrolls up.
  void scroll(int steps) {
    if (!_allowed || steps == 0) return;
    ffi.inputModel.scroll(steps);
  }

  void hscroll(int steps) {
    if (!_allowed || steps == 0) return;
    bind.sessionSendMouse(
        sessionId: ffi.sessionId,
        msg: jsonEncode({'type': 'wheel', 'x': '$steps', 'y': '0'}));
  }

  void zoom(double factor, Offset focal) {
    ffi.canvasModel.updateScale(factor, focal);
  }
}

/// An action in the floating ball's quick menu, supplied by the remote page.
class JkBallItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  const JkBallItem(this.icon, this.label, this.onTap, {this.active = false});
}

/// The floating ball's quick menu: a grid of actions.
class JkBallMenu extends StatelessWidget {
  final List<JkBallItem> items;
  final double cell;
  final VoidCallback? onPicked;
  const JkBallMenu(
      {Key? key, required this.items, this.cell = 64, this.onPicked})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE61E2330),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          children: [
            for (final it in items)
              SizedBox(
                width: cell,
                height: cell,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    onPicked?.call();
                    it.onTap();
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(it.icon,
                          size: 22,
                          color:
                              it.active ? Colors.amberAccent : Colors.white),
                      const SizedBox(height: 4),
                      Text(it.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 10,
                              color: it.active
                                  ? Colors.amberAccent
                                  : Colors.white70)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class JakartaKeysOverlay extends StatefulWidget {
  final FFI ffi;
  final String peerId;

  /// Opens the phone's own keyboard for live typing.
  final VoidCallback? onSystemKeyboard;

  /// Session actions for the floating ball's menu (display, super screen,
  /// more, disconnect...).
  final List<JkBallItem> Function()? ballItems;

  const JakartaKeysOverlay(
      {Key? key,
      required this.ffi,
      required this.peerId,
      this.onSystemKeyboard,
      this.ballItems})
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
  String? _selected;
  String? _loadedFor;
  Size _size = Size.zero;

  /// Release callbacks of keys that are currently pressed, by key id.
  final Map<String, VoidCallback> _held = {};
  final Map<String, Timer> _repeatTimers = {};

  // Transient touch state of wheels, slide buttons and joysticks.
  final Map<String, int> _wheelHalf = {};
  final Map<String, double> _wheelStart = {};
  final Map<String, int> _wheelSent = {};
  final Set<String> _wheelDragging = {};
  final Map<String, double> _slideLast = {};
  final Map<String, int> _slideTime = {};
  final Map<String, double> _slideVel = {};
  final Map<String, double> _slideLines = {};
  final Map<String, double> _slidePhase = {};
  final Map<String, int> _slideTicks = {};
  final Map<String, Offset> _knob = {};
  final Map<String, List<bool>> _stickDown = {};

  // Edit mode drag start.
  Offset? _dragStart;
  Offset? _dragOrigin;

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

  bool get _isMac => widget.ffi.ffiModel.pi.platform == kPeerPlatformMacOS;

  bool get _touchMode => widget.ffi.ffiModel.touchMode;

  String get _orient => _size.height >= _size.width ? 'portrait' : 'landscape';

  String _layoutKeyFor(String orient) => 'jk-keys-${widget.peerId}-$orient';
  String get _layoutKey => _layoutKeyFor(_orient);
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
        // Always parked on a side edge now.
        final x = (m['x'] as num).toDouble();
        _switchPos = Offset(
            x < 0.5 ? 0 : 1, (m['y'] as num).toDouble().clamp(0.06, 0.94));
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
    _wheelHalf.clear();
    _wheelDragging.clear();
    _knob.clear();
    _stickDown.clear();
    _slideVel.clear();
  }

  // ---------------------------------------------------------------- storage

  void _ensureLoaded(Size size) {
    _size = size;
    final key = _layoutKey;
    if (_loadedFor == key) return;
    _releaseAll();
    _selected = null;
    _loadedFor = key;
    _keys = _loadList(key) ?? _defaults(_orient == 'landscape', size);
  }

  List<JkKey>? _loadList(String key) {
    final s = bind.mainGetLocalOption(key: key);
    if (s.isEmpty) return null;
    try {
      final list = jsonDecode(s) as List<dynamic>;
      return list
          .map((e) => JkKey.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((k) => k.id.isNotEmpty)
          .take(kJkMaxKeys)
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
  String _newId() => 'k${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

  /// Size of the overlay in the given orientation.
  Size _sizeFor(bool landscape) {
    final s = _size;
    final isLand = s.width > s.height;
    return isLand == landscape ? s : Size(s.height, s.width);
  }

  /// Places [k] so its centre sits at ([cx], [cy]) fractions of [s].
  JkKey _at(JkKey k, double cx, double cy, Size s) {
    k.normalize();
    final w = math.max(s.width, 1.0), h = math.max(s.height, 1.0);
    k.x = ((cx * w - k.w / 2) / w).clamp(0.0, math.max(0.0, 1 - k.w / w));
    k.y = ((cy * h - k.h / 2) / h).clamp(0.0, math.max(0.0, 1 - k.h / h));
    return k;
  }

  JkKey _kKey(String label, String key, bool hold,
      {bool ctrl = false,
      bool shift = false,
      bool alt = false,
      bool meta = false,
      int size = 4}) {
    return JkKey(
        id: _newId(),
        label: label,
        key: key,
        ctrl: ctrl,
        shift: shift,
        alt: alt,
        meta: meta,
        trigger: hold ? JkTrigger.hold : JkTrigger.tap,
        repeat: hold,
        size: size);
  }

  JkKey _kSpecial(JkType t, {int size = 4}) =>
      JkKey(id: _newId(), type: t, size: size);

  JkKey _kMouse(MouseButtons b, {int size = 4}) => JkKey(
      id: _newId(),
      type: JkType.mouse,
      mouse: b,
      trigger: JkTrigger.hold,
      color: 1,
      size: size);

  /// Platform default: mode switch, Esc, copy, paste, app switch, a scroll
  /// slider, mouse buttons and arrows.
  List<JkKey> _defaults(bool landscape, Size s) {
    final mac = _isMac;
    final keys = <JkKey>[];
    void add(JkKey k, double cx, double cy) => keys.add(_at(k, cx, cy, s));
    final copy = mac
        ? _kKey('', 'VK_C', false, meta: true)
        : _kKey('', 'VK_C', false, ctrl: true);
    final paste = mac
        ? _kKey('', 'VK_V', false, meta: true)
        : _kKey('', 'VK_V', false, ctrl: true);
    final sw = mac
        ? _kKey('', 'VK_TAB', false, meta: true)
        : _kKey('', 'VK_TAB', false, alt: true);
    final slider = _kSpecial(JkType.scroll)..opacity = 0.6;
    if (landscape) {
      add(_kSpecial(JkType.mode), .05, .30);
      add(_kKey('', 'VK_ESCAPE', false), .05, .44);
      add(copy, .05, .58);
      add(paste, .05, .72);
      add(sw, .05, .86);
      add(slider, .95, .32);
      add(_kMouse(MouseButtons.left), .84, .58);
      add(_kMouse(MouseButtons.right), .95, .58);
      add(_kKey('', 'VK_UP', true), .88, .74);
      add(_kKey('', 'VK_LEFT', true), .81, .88);
      add(_kKey('', 'VK_DOWN', true), .88, .88);
      add(_kKey('', 'VK_RIGHT', true), .95, .88);
    } else {
      add(_kSpecial(JkType.mode), .10, .80);
      add(_kKey('', 'VK_ESCAPE', false), .26, .80);
      add(copy, .10, .90);
      add(paste, .26, .90);
      add(sw, .42, .90);
      add(_kMouse(MouseButtons.left), .10, .70);
      add(_kMouse(MouseButtons.right), .26, .70);
      add(slider, .50, .75);
      add(_kKey('', 'VK_UP', true), .80, .80);
      add(_kKey('', 'VK_LEFT', true), .66, .90);
      add(_kKey('', 'VK_DOWN', true), .80, .90);
      add(_kKey('', 'VK_RIGHT', true), .94, .90);
    }
    return keys;
  }

  // ---------------------------------------------------------------- input

  void _onDown(JkKey k, {int wheelDir = 1}) {
    HapticFeedback.lightImpact();
    switch (k.type) {
      case JkType.key:
      case JkType.mouse:
        switch (k.trigger) {
          case JkTrigger.tap:
            // Modifiers armed earlier (panel or floating modifier keys) apply
            // to this key: tap Ctrl, then ← sends Ctrl+←.
            final armed = _activeMods;
            if (k.modifierOnly) {
              for (final m in k.allCodes) {
                _tapMod(m);
              }
              break;
            }
            if (k.type == JkType.mouse) {
              _sender.mouseTapWith(k, armed);
            } else {
              _sender.keyTap(armed.isEmpty ? k : k.withMods(armed));
            }
            if (armed.isNotEmpty) _oneShot.clear();
            _held[k.id] = () {}; // lit while the finger is down
            break;
          case JkTrigger.hold:
            final armed = _activeMods;
            _press(k.type == JkType.key && armed.isNotEmpty
                ? k.withMods(armed)
                : k);
            if (armed.isNotEmpty) _oneShot.clear();
            break;
          case JkTrigger.toggle:
            if (_held.containsKey(k.id)) {
              _release(k.id);
            } else {
              _press(k);
            }
            break;
        }
        break;
      case JkType.wheel:
        _sender.scroll(wheelDir);
        _held[k.id] = () {};
        _repeatTimers[k.id]?.cancel();
        _repeatTimers[k.id] = Timer(const Duration(milliseconds: 350), () {
          _repeatTimers[k.id] =
              Timer.periodic(const Duration(milliseconds: 80), (_) {
            _sender.scroll(wheelDir);
          });
        });
        break;
      case JkType.mode:
      case JkType.keyboard:
        _held[k.id] = () {};
        break;
      case JkType.scroll:
      case JkType.joystick:
        break;
    }
  }

  void _onUp(JkKey k, {bool completed = true}) {
    switch (k.type) {
      case JkType.key:
      case JkType.mouse:
        if (k.trigger == JkTrigger.toggle) {
          // A cancelled touch also drops a latch so nothing stays down.
          if (!completed) _release(k.id);
        } else if (k.trigger == JkTrigger.tap) {
          _held.remove(k.id);
        } else {
          _release(k.id);
        }
        break;
      case JkType.wheel:
        _release(k.id);
        break;
      case JkType.mode:
        _held.remove(k.id);
        if (completed) _toggleTouchMode();
        break;
      case JkType.keyboard:
        _held.remove(k.id);
        if (completed) widget.onSystemKeyboard?.call();
        break;
      case JkType.scroll:
      case JkType.joystick:
        break;
    }
  }

  void _toggleTouchMode() {
    widget.ffi.ffiModel.toggleTouchMode();
    bind.mainSetLocalOption(
        key: kOptionTouchMode, value: widget.ffi.ffiModel.touchMode ? 'Y' : 'N');
    showToast(widget.ffi.ffiModel.touchMode ? '已切换为触屏模式' : '已切换为触控板模式');
  }

  bool _latched(JkKey k) =>
      k.trigger == JkTrigger.toggle &&
      (k.type == JkType.key || k.type == JkType.mouse) &&
      _held.containsKey(k.id);

  /// A floating modifier key glows while its modifiers are armed.
  bool _modLit(JkKey k) =>
      k.modifierOnly && k.allCodes.every(_activeMods.contains);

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

  // Slide button -------------------------------------------------------------

  void _slideStart(JkKey k, Offset local, Duration t) {
    _repeatTimers.remove('${k.id}-fling')?.cancel();
    _slideLast[k.id] = k.horizontalSlide ? local.dx : local.dy;
    _slideTime[k.id] = t.inMilliseconds;
    _slideVel[k.id] = 0;
    _slideLines[k.id] = 0;
    _slideTicks[k.id] = 0;
  }

  void _slideMove(JkKey k, Offset local, Duration t) {
    final pos = k.horizontalSlide ? local.dx : local.dy;
    final last = _slideLast[k.id] ?? pos;
    final delta = pos - last;
    final ms = t.inMilliseconds;
    final dt = math.max(1, ms - (_slideTime[k.id] ?? ms));
    _slideLast[k.id] = pos;
    _slideTime[k.id] = ms;
    if (delta == 0) return;
    final v = (_slideVel[k.id] ?? 0) * 0.5 + (delta / dt) * 0.5;
    _slideVel[k.id] = v;
    _slidePhase[k.id] = (_slidePhase[k.id] ?? 0) + delta;
    _emitSlide(k, delta, v.abs());
  }

  void _slideEnd(JkKey k, Duration t, {bool completed = true}) {
    final v = _slideVel[k.id] ?? 0;
    final recent = t.inMilliseconds - (_slideTime[k.id] ?? 0) < 80;
    final wheel = k.slide <= 1;
    if (completed && wheel && recent && v.abs() > 0.3) {
      // A quick flick keeps scrolling and slows down, like a trackpad.
      var vel = v.clamp(-4.0, 4.0);
      var last = DateTime.now().millisecondsSinceEpoch;
      _repeatTimers['${k.id}-fling'] =
          Timer.periodic(const Duration(milliseconds: 16), (timer) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final dt = (now - last).clamp(1, 48);
        last = now;
        vel *= math.exp(-dt / 260.0);
        if (vel.abs() < 0.06 || !mounted) {
          timer.cancel();
          _repeatTimers.remove('${k.id}-fling');
          return;
        }
        final d = vel * dt;
        _slidePhase[k.id] = (_slidePhase[k.id] ?? 0) + d;
        _emitSlide(k, d, vel.abs());
        setState(() {});
      });
    } else {
      _slideVel[k.id] = 0;
    }
  }

  /// Finger (or fling) travel becomes smooth wheel lines with a speed boost,
  /// or discrete arrow/page/zoom steps.
  void _emitSlide(JkKey k, double deltaPx, double speed) {
    var acc = _slideLines[k.id] ?? 0;
    if (k.slide <= 1) {
      final boost = 1 + 2.5 * ((speed - 0.35) / 1.5).clamp(0.0, 1.0);
      acc += deltaPx * boost / 10;
      final n = acc.truncate();
      _slideLines[k.id] = acc - n;
      if (n == 0) return;
      if (k.slide == 0) {
        _sender.scroll(n);
      } else {
        _sender.hscroll(n);
      }
      final ticks = (_slideTicks[k.id] ?? 0) + n.abs();
      if (ticks >= 6) {
        HapticFeedback.selectionClick();
        _slideTicks[k.id] = 0;
      } else {
        _slideTicks[k.id] = ticks;
      }
      return;
    }
    final step = k.slide == 5 ? 14.0 : 26.0;
    acc += deltaPx / step;
    final n = acc.truncate();
    _slideLines[k.id] = acc - n;
    if (n == 0) return;
    final dir = n > 0 ? 1 : -1;
    for (var i = 0; i < n.abs(); i++) {
      switch (k.slide) {
        case 2:
          _sender.keyTap(JkKey(id: '', key: dir > 0 ? 'VK_DOWN' : 'VK_UP'));
          break;
        case 3:
          _sender.keyTap(JkKey(id: '', key: dir > 0 ? 'VK_RIGHT' : 'VK_LEFT'));
          break;
        case 4:
          _sender.keyTap(JkKey(id: '', key: dir > 0 ? 'VK_NEXT' : 'VK_PRIOR'));
          break;
        case 5:
          _sender.zoom(dir > 0 ? 1 / 1.06 : 1.06,
              Offset(_size.width / 2, _size.height / 2));
          break;
      }
    }
    HapticFeedback.selectionClick();
  }

  // Joystick -----------------------------------------------------------------

  void _stick(JkKey k, Offset local, Size box) {
    final cx = box.width / 2, cy = box.height / 2;
    final r = math.min(box.width, box.height) / 2;
    var dx = local.dx - cx, dy = local.dy - cy;
    final dist = math.sqrt(dx * dx + dy * dy);
    final limit = r * 0.6;
    if (dist > limit) {
      dx = dx / dist * limit;
      dy = dy / dist * limit;
    }
    _knob[k.id] = Offset(dx, dy);
    final nx = dx / limit, ny = dy / limit;
    final live = dist > r * 0.22;
    // 8-way: an axis engages past ~22° from the other axis.
    final next = [
      live && ny < -.38,
      live && nx < -.38,
      live && ny > .38,
      live && nx > .38
    ];
    final codes = k.stick == 1
        ? const ['VK_W', 'VK_A', 'VK_S', 'VK_D']
        : const ['VK_UP', 'VK_LEFT', 'VK_DOWN', 'VK_RIGHT'];
    final down =
        _stickDown.putIfAbsent(k.id, () => [false, false, false, false]);
    for (var i = 0; i < 4; i++) {
      if (next[i] == down[i]) continue;
      down[i] = next[i];
      final id = '${k.id}-s$i';
      if (next[i]) {
        _press(JkKey(id: id, key: codes[i], trigger: JkTrigger.hold));
      } else {
        _release(id);
      }
    }
  }

  void _stickEnd(JkKey k) {
    for (var i = 0; i < 4; i++) {
      _release('${k.id}-s$i');
    }
    _stickDown.remove(k.id);
    _knob.remove(k.id);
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
            onTap: () => setState(() => _selected = null),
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
      if (_editing) {
        children.add(_buildToolbar());
        final insp = _buildInspector(size);
        if (insp != null) children.add(insp);
      }
      final ball = _buildSwitch(size);
      if (_ballOpen && !_editing) {
        children.add(Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _ballOpen = false),
          ),
        ));
        children.add(_buildBallMenu(size, _ballRect, _ballAtRight));
      }
      children.add(ball);
      return Stack(clipBehavior: Clip.none, children: children);
    });
  }

  Rect _rectOf(JkKey k, Size size) {
    final w = math.min(k.w, size.width);
    final h = math.min(k.h, size.height);
    final left = (k.x * size.width).clamp(0.0, math.max(0.0, size.width - w));
    final top = (k.y * size.height).clamp(0.0, math.max(0.0, size.height - h));
    return Rect.fromLTWH(left.toDouble(), top.toDouble(), w, h);
  }

  /// Name shown on the key.
  String _title(JkKey k) {
    if (k.type == JkType.mode &&
        (k.label.isEmpty || k.label == '触控板' || k.label == '触屏')) {
      return _touchMode ? '触屏' : '触控板';
    }
    if ((k.type == JkType.joystick || k.type == JkType.scroll) &&
        k.label.isEmpty) {
      return '';
    }
    return k.label.isEmpty ? k.describe(_isMac) : k.label;
  }

  /// Icon id for the key, or null to show text only.
  String? _iconOf(JkKey k) {
    if (k.type == JkType.scroll || k.type == JkType.joystick) return null;
    if (k.icon == 'none' || k.iconMode == kJkTextOnly) return null;
    if (k.icon.isEmpty) {
      return jkAutoIcon(k, mac: _isMac, touchMode: _touchMode);
    }
    return k.icon;
  }

  /// Keys drawn on a plate; everything else is the bare icon with a halo.
  bool _plated(JkKey k, String? icon) =>
      k.type == JkType.wheel ||
      k.type == JkType.scroll ||
      k.type == JkType.joystick ||
      icon == null ||
      k.isArrow;

  /// The look of a key. [lit] = pressed or latched.
  Widget _face(JkKey k, {required bool lit, double? opacity}) {
    final icon = _iconOf(k);
    final plated = _plated(k, icon);
    final title = _title(k);
    final w = k.w, h = k.h;
    final side = math.min(w, h);
    final redundant = title.runes.length <= 1 ||
        (k.type == JkType.wheel && k.label.isEmpty && k.wheel == 0);
    final iconText =
        icon != null && k.iconMode == kJkIconWithText && !redundant && h >= 40;
    final base = kJkColors[k.color.clamp(0, kJkColors.length - 1)];
    final fg =
        (k.color == 7 && plated && !lit) ? const Color(0xFF2B3036) : Colors.white;
    final layers = <Widget>[];

    if (plated) {
      final inset = k.type == JkType.scroll ? 10.0 : 1.0;
      double radius;
      if (k.type == JkType.joystick ||
          k.type == JkType.scroll ||
          k.type == JkType.wheel) {
        radius = side;
      } else {
        switch (k.shape) {
          case 1:
          case 2:
            radius = side;
            break;
          case 3:
            radius = 4;
            break;
          default:
            radius = side * 0.24;
        }
      }
      final circle = k.type == JkType.joystick;
      layers.add(Positioned.fill(
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: lit && k.type != JkType.joystick ? _kJkLit : base,
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circle ? null : BorderRadius.circular(radius),
              border: Border.all(
                  color: _editing
                      ? const Color(0xCCFFC56D)
                      : Colors.white.withOpacity(0.35),
                  width: 1),
            ),
          ),
        ),
      ));
    } else if (lit) {
      layers.add(Positioned.fill(
          child: DecoratedBox(
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: _kJkLit.withOpacity(0.7)))));
    } else if (_editing) {
      layers.add(Positioned.fill(
          child: DecoratedBox(
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: const Color(0x99FFC56D), width: 1)))));
    }

    if (k.type == JkType.scroll) {
      layers.add(Positioned.fill(
          child: CustomPaint(
              painter: _JkSliderPainter(
                  k.horizontalSlide, _slidePhase[k.id] ?? 0, fg))));
      if (title.isNotEmpty) {
        layers.add(Center(
            child: Text(title,
                style: TextStyle(
                    color: fg, fontSize: 10, fontWeight: FontWeight.w600))));
      }
    } else if (k.type == JkType.joystick) {
      layers.add(Positioned.fill(
          child: CustomPaint(
              painter: _JkStickPainter(
                  _knob[k.id] ?? Offset.zero,
                  _stickDown[k.id] ?? const [false, false, false, false],
                  _knob.containsKey(k.id)))));
    } else if (icon != null) {
      final halo = !plated;
      if (iconText) {
        final fs = (h / 4.6).clamp(9.0, 13.0);
        final iconSize = math.min(side * (plated ? .5 : .56), h - fs - 8);
        layers.add(Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            jkIcon(icon, k, iconSize, fg, halo: halo),
            const SizedBox(height: 1),
            SizedBox(
              width: w - 4,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title,
                    maxLines: 1,
                    style: TextStyle(
                        color: fg,
                        fontSize: fs,
                        fontWeight: FontWeight.w700,
                        shadows: halo
                            ? const [
                                Shadow(color: Color(0xF0000000), blurRadius: 3)
                              ]
                            : null)),
              ),
            ),
          ]),
        ));
      } else {
        final s =
            k.type == JkType.wheel ? side * .78 : side * (plated ? .56 : .72);
        layers.add(Center(child: jkIcon(icon, k, s, fg, halo: halo)));
        if (k.type == JkType.wheel &&
            k.wheel == 0 &&
            _wheelHalf[k.id] != null) {
          // Mark the half being pressed on a two-way wheel.
          final top = _wheelHalf[k.id] == 0;
          layers.add(Positioned(
              left: 2,
              right: 2,
              top: top ? 2 : h / 2,
              height: h / 2 - 2,
              child: IgnorePointer(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.22),
                          borderRadius: BorderRadius.circular(side / 2))))));
        }
      }
    } else {
      layers.add(Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title.isEmpty ? '·' : title,
                maxLines: 1,
                style: TextStyle(
                    color: fg, fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
      ));
    }
    if (_latched(k)) {
      layers.add(const Positioned(
          right: 3,
          top: 3,
          width: 6,
          height: 6,
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: Color(0xFFFFC56D), shape: BoxShape.circle))));
    }
    final a = opacity ??
        (_editing
            ? math.max(0.2, k.opacity)
            : (lit ? math.max(0.85, k.opacity) : k.opacity));
    return Opacity(
      opacity: a.clamp(0.05, 1.0),
      child: SizedBox(
          width: w,
          height: h,
          child: Stack(clipBehavior: Clip.none, children: layers)),
    );
  }

  Widget _buildKey(JkKey k, Size size) {
    final r = _rectOf(k, size);
    if (_editing) {
      final sel = _selected == k.id;
      return Positioned(
        left: r.left,
        top: r.top,
        width: r.width,
        height: r.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (sel) {
              _openEditor(k);
            } else {
              setState(() => _selected = k.id);
            }
          },
          onPanStart: (d) {
            _dragStart = d.globalPosition;
            _dragOrigin = Offset(r.left, r.top);
            if (!sel) setState(() => _selected = k.id);
          },
          onPanUpdate: (d) => setState(() {
            final o = _dragOrigin ?? Offset(r.left, r.top);
            final delta = d.globalPosition - (_dragStart ?? d.globalPosition);
            final cur = _rectOf(k, size);
            k.x = ((o.dx + delta.dx) / size.width)
                .clamp(0.0, math.max(0.0, 1.0 - cur.width / size.width));
            k.y = ((o.dy + delta.dy) / size.height)
                .clamp(0.0, math.max(0.0, 1.0 - cur.height / size.height));
          }),
          onPanEnd: (_) => _save(),
          child: Stack(clipBehavior: Clip.none, children: [
            _face(k, lit: false),
            if (sel)
              Positioned(
                left: -5,
                top: -5,
                right: -5,
                bottom: -5,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: const Color(0xFFFFC56D), width: 2),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
    }

    Widget child;
    switch (k.type) {
      case JkType.scroll:
        child = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _slideStart(k, e.localPosition, e.timeStamp),
          onPointerMove: (e) =>
              setState(() => _slideMove(k, e.localPosition, e.timeStamp)),
          onPointerUp: (e) => setState(() => _slideEnd(k, e.timeStamp)),
          onPointerCancel: (e) =>
              setState(() => _slideEnd(k, e.timeStamp, completed: false)),
          child: _face(k, lit: false),
        );
        break;
      case JkType.joystick:
        child = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            HapticFeedback.lightImpact();
            setState(() => _stick(k, e.localPosition, r.size));
          },
          onPointerMove: (e) =>
              setState(() => _stick(k, e.localPosition, r.size)),
          onPointerUp: (_) => setState(() => _stickEnd(k)),
          onPointerCancel: (_) => setState(() => _stickEnd(k)),
          child: _face(k, lit: false),
        );
        break;
      case JkType.wheel:
        child = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            final dir = k.wheel != 0
                ? k.wheel
                : (e.localPosition.dy < r.height / 2 ? 1 : -1);
            if (k.wheel == 0) _wheelHalf[k.id] = dir > 0 ? 0 : 1;
            _wheelStart[k.id] = e.localPosition.dy;
            _wheelSent[k.id] = 0;
            _wheelDragging.remove(k.id);
            setState(() => _onDown(k, wheelDir: dir));
          },
          onPointerMove: (e) {
            if (k.wheel != 0) return;
            // Dragging on a two-way wheel scrolls toward where the finger
            // moves, one line per 16 px.
            final start = _wheelStart[k.id] ?? e.localPosition.dy;
            final dy = e.localPosition.dy - start;
            if (!_wheelDragging.contains(k.id)) {
              if (dy.abs() < 14) return;
              _wheelDragging.add(k.id);
              _repeatTimers.remove(k.id)?.cancel();
              _wheelStart[k.id] = e.localPosition.dy;
              _wheelSent[k.id] = 0;
              return;
            }
            final steps = (-dy / 16).truncate() - (_wheelSent[k.id] ?? 0);
            if (steps == 0) return;
            _wheelSent[k.id] = (_wheelSent[k.id] ?? 0) + steps;
            _sender.scroll(steps);
            HapticFeedback.selectionClick();
            setState(() => _wheelHalf[k.id] = steps > 0 ? 0 : 1);
          },
          onPointerUp: (_) => setState(() {
            _wheelHalf.remove(k.id);
            _onUp(k);
          }),
          onPointerCancel: (_) => setState(() {
            _wheelHalf.remove(k.id);
            _onUp(k, completed: false);
          }),
          child: _face(k, lit: _held.containsKey(k.id) || _modLit(k)),
        );
        break;
      default:
        child = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => setState(() => _onDown(k)),
          onPointerUp: (_) => setState(() => _onUp(k)),
          onPointerCancel: (_) => setState(() => _onUp(k, completed: false)),
          child: _face(k, lit: _held.containsKey(k.id) || _modLit(k)),
        );
    }
    return Positioned(
        left: r.left,
        top: r.top,
        width: r.width,
        height: r.height,
        child: child);
  }

  // ---------------------------------------------------------------- edit UI

  Widget _toolBtn(IconData icon, String text, VoidCallback onTap,
      {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: color ?? Colors.white),
        label: Text(text,
            style: TextStyle(color: color ?? Colors.white, fontSize: 13)),
        style: TextButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(0.10),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 34),
          visualDensity: VisualDensity.compact,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _buildToolbar() {
    return Positioned(
      top: 8,
      left: 8,
      right: 8,
      child: Center(
        child: Material(
          color: const Color(0xF0202428),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _toolBtn(Icons.add, '添加', () => _openPresets(context)),
                _toolBtn(Icons.dashboard_customize_outlined, '方案', _schemes),
                _toolBtn(Icons.photo_size_select_large, '整体大小', _bulkStyle),
                _toolBtn(Icons.restart_alt, '恢复默认', _resetDefaults),
                _toolBtn(Icons.visibility_off_outlined, '隐藏按键', () {
                  _save();
                  setState(() {
                    _editing = false;
                    _selected = null;
                  });
                  _setVisible(false);
                  showToast('按键已隐藏，轻点悬浮球 →「显示按键」可恢复');
                }),
                _toolBtn(Icons.check, '完成', _finishEditing,
                    color: const Color(0xFFFFC56D)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _levelRow(int count, int selected, String Function(int) name,
      void Function(int) onTap,
      {bool dark = true}) {
    final fg = dark ? Colors.white : const Color(0xFF2B3036);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                constraints: const BoxConstraints(minWidth: 34),
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == selected ? const Color(0xFF2E6FD0) : null,
                  borderRadius: BorderRadius.circular(8),
                  border: i == selected
                      ? null
                      : Border.all(
                          color: dark ? Colors.white38 : Colors.black26,
                          width: 1),
                ),
                child: Text(name(i),
                    style: TextStyle(
                        color: i == selected ? Colors.white : fg,
                        fontSize: 13,
                        fontWeight: i == selected
                            ? FontWeight.bold
                            : FontWeight.normal)),
              ),
            ),
          ),
      ]),
    );
  }

  /// Changes [k]'s size and keeps its centre in place.
  void _resizeKeep(JkKey k, void Function() change) {
    final old = _rectOf(k, _size);
    change();
    k.normalize();
    _at(k, old.center.dx / math.max(1, _size.width),
        old.center.dy / math.max(1, _size.height), _size);
  }

  /// Quick panel for the selected key: size, opacity, more, copy, delete.
  Widget? _buildInspector(Size size) {
    final k = _keys.where((e) => e.id == _selected).firstOrNull;
    if (k == null) return null;
    final r = _rectOf(k, size);
    final onTop = r.center.dy > size.height / 2;
    final w = math.min(size.width - 16, 380.0);
    Widget label(String t) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 3),
        child: Text(t,
            style: const TextStyle(color: Colors.white70, fontSize: 12)));
    return Positioned(
      left: (size.width - w) / 2,
      width: w,
      top: onTop ? 58 : null,
      bottom: onTop ? null : 8,
      child: Material(
        color: const Color(0xF0202428),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_title(k).isEmpty ? k.describe(_isMac) : _title(k),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              label('大小'),
              _levelRow(10, k.size - 1, (i) => '${i + 1}', (i) {
                setState(() => _resizeKeep(k, () => k.size = i + 1));
                _save();
              }),
              label('不透明度 %'),
              _levelRow(10, (k.opacity * 10).round() - 1,
                  (i) => '${(i + 1) * 10}', (i) {
                setState(() => k.opacity = (i + 1) / 10);
                _save();
              }),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _toolBtn(Icons.tune, '更多设置', () => _openEditor(k)),
                  _toolBtn(Icons.content_copy, '复制', () => _duplicate(k)),
                  _toolBtn(Icons.delete_outline, '删除', () {
                    _release(k.id);
                    setState(() {
                      _keys.removeWhere((e) => e.id == k.id);
                      _selected = null;
                    });
                    _save();
                  }, color: const Color(0xFFFF8A80)),
                  _toolBtn(
                      Icons.check, '完成', () => setState(() => _selected = null)),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _duplicate(JkKey k) {
    if (_keys.length >= kJkMaxKeys) {
      showToast('最多 $kJkMaxKeys 个按键');
      return;
    }
    final c = k.copy()
      ..id = _newId()
      ..x = math.min(0.95, k.x + 0.05)
      ..y = math.min(0.95, k.y + 0.05);
    setState(() {
      _keys.add(c);
      _selected = c.id;
    });
    _save();
  }

  bool _switchDragging = false;

  Widget _buildSwitch(Size size) {
    // Parked on the left or right edge, half tucked off screen so it covers
    // as little of the picture as possible. Drag it anywhere; on release it
    // snaps back to the nearest side.
    final atLeft = _switchPos.dx <= 0.0;
    final atRight = _switchPos.dx >= 1.0;
    final tuck = _switchDragging || _editing ? 0.0 : _switchSize * 0.45;
    double left;
    if (_switchDragging) {
      left = _switchPos.dx * size.width - _switchSize / 2;
    } else if (atLeft) {
      left = -tuck;
    } else if (atRight) {
      left = size.width - _switchSize + tuck;
    } else {
      left = (_switchPos.dx * size.width - _switchSize / 2)
          .clamp(0.0, math.max(0.0, size.width - _switchSize));
    }
    var top = (_switchPos.dy * size.height - _switchSize / 2)
        .clamp(0.0, math.max(0.0, size.height - _switchSize));
    // Keep the switch clear of the open panel.
    final panelTop = _panelTop(size);
    if (panelTop != null && top + _switchSize > panelTop - 4) {
      top = math.max(0.0, panelTop - _switchSize - 8);
    }
    final active = _switchDragging || _editing || _ballOpen;
    _ballRect = Rect.fromLTWH(left, top.toDouble(), _switchSize, _switchSize);
    _ballAtRight = _switchPos.dx >= 0.5;
    return AnimatedPositioned(
      duration: _switchDragging
          ? Duration.zero
          : const Duration(milliseconds: 180),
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
          setState(() => _ballOpen = !_ballOpen);
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          _ballOpen = false;
          if (_editing) {
            _finishEditing();
          } else {
            _releaseAll();
            setState(() {
              _editing = true;
              _selected = null;
            });
          }
        },
        onPanStart: (_) => setState(() {
          _switchDragging = true;
          _ballOpen = false;
        }),
        onPanUpdate: (d) => setState(() {
          _switchPos = Offset(
            (_switchPos.dx.clamp(0.0, 1.0) + d.delta.dx / size.width)
                .clamp(0.0, 1.0),
            (_switchPos.dy + d.delta.dy / size.height).clamp(0.0, 1.0),
          );
        }),
        onPanEnd: (_) {
          setState(() {
            _switchDragging = false;
            _switchPos = Offset(_switchPos.dx < 0.5 ? 0 : 1,
                _switchPos.dy.clamp(0.06, 0.94));
          });
          _saveSwitch();
        },
        onPanCancel: () => setState(() => _switchDragging = false),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: active ? 1.0 : 0.55,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _editing
                  ? Colors.amber
                  : const Color(0xFF2E6FD0).withOpacity(0.85),
              border: Border.all(color: Colors.white70, width: 1.2),
            ),
            child: Align(
              // Keep the icon in the visible half while tucked.
              alignment: active
                  ? Alignment.center
                  : (atLeft
                      ? const Alignment(0.45, 0)
                      : atRight
                          ? const Alignment(-0.45, 0)
                          : Alignment.center),
              child: Icon(
                _editing
                    ? Icons.check
                    : Icons.apps,
                size: active ? 22 : 18,
                color: _editing ? Colors.black : Colors.white,
              ),
            ),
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
      _selected = null;
    });
    _setVisible(true);
  }

  /// Shows or hides the on-screen keys.
  void _setVisible(bool v) {
    if (_visible != v) setState(() => _visible = v);
    bind.mainSetLocalOption(key: _visibleKey, value: v ? 'Y' : 'N');
  }

  // ------------------------------------------------------------ ball menu

  bool _ballOpen = false;
  Rect _ballRect = Rect.zero;
  bool _ballAtRight = true;

  List<JkBallItem> _ballItemsAll() {
    final touch = widget.ffi.ffiModel.touchMode;
    return [
      if (widget.onSystemKeyboard != null)
        JkBallItem(Icons.keyboard, '打字', widget.onSystemKeyboard!),
      JkBallItem(Icons.dashboard_customize_outlined, '快捷键面板',
          () => jkPanelOpen.value = !jkPanelOpen.value,
          active: jkPanelOpen.value),
      JkBallItem(_visible ? Icons.visibility_off_outlined : Icons.visibility,
          _visible ? '隐藏按键' : '显示按键', () {
        _releaseAll();
        _setVisible(!_visible);
      }),
      JkBallItem(touch ? Icons.touch_app : Icons.mouse,
          touch ? '触屏模式' : '触控板模式', _toggleTouchMode),
      JkBallItem(Icons.edit_outlined, '编辑按键', () {
        _releaseAll();
        setState(() {
          _editing = true;
          _selected = null;
        });
      }),
      ...?widget.ballItems?.call(),
    ];
  }

  Widget _buildBallMenu(Size size, Rect ball, bool atRight) {
    final items = _ballItemsAll();
    const cols = 5;
    const cell = 64.0;
    final rows = (items.length / cols).ceil();
    final w = cell * math.min(cols, items.length) + 16;
    final h = cell * rows + 16;
    double left = atRight ? ball.left - w - 8 : ball.right + 8;
    left = left.clamp(4.0, math.max(4.0, size.width - w - 4));
    final top = (ball.center.dy - h / 2)
        .clamp(4.0, math.max(4.0, size.height - h - 4))
        .toDouble();
    return Positioned(
      left: left,
      top: top,
      width: w,
      height: h,
      child: JkBallMenu(
          items: items,
          cell: cell,
          onPicked: () => setState(() => _ballOpen = false)),
    );
  }

  void _addKey({bool float = true}) {
    if (_keys.length >= kJkMaxKeys) {
      showToast('最多 $kJkMaxKeys 个按键');
      return;
    }
    final k = _at(JkKey(id: _newId(), key: 'VK_ESCAPE', float: float, size: 5),
        0.5, 0.4, _size);
    _openEditor(k, isNew: true);
  }
}

/// Grip lines that travel with the finger, plus arrow heads at both ends.
class _JkSliderPainter extends CustomPainter {
  final bool horizontal;
  final double phase;
  final Color color;
  _JkSliderPainter(this.horizontal, this.phase, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    if (box.width <= 0 || box.height <= 0) return;
    final p = Paint()
      ..color = color.withOpacity(0.7)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const spacing = 8.0;
    final ph = (phase % spacing + spacing) % spacing;
    final cx = box.center.dx, cy = box.center.dy;
    final half = math.min(box.width, box.height) * .22;
    final length = (horizontal ? box.width : box.height) * .5 - 14;
    if (length > 0) {
      canvas.save();
      canvas.clipRect(horizontal
          ? Rect.fromLTRB(cx - length, box.top, cx + length, box.bottom)
          : Rect.fromLTRB(box.left, cy - length, box.right, cy + length));
      for (var t = -length - spacing + ph;
          t <= length + spacing;
          t += spacing) {
        if (horizontal) {
          canvas.drawLine(
              Offset(cx + t, cy - half), Offset(cx + t, cy + half), p);
        } else {
          canvas.drawLine(
              Offset(cx - half, cy + t), Offset(cx + half, cy + t), p);
        }
      }
      canvas.restore();
    }
    final f = Paint()..color = color.withOpacity(0.8);
    const a = 4.0, m = 6.0;
    final path = Path();
    if (horizontal) {
      path
        ..moveTo(box.left + m, cy)
        ..lineTo(box.left + m + a, cy - a)
        ..lineTo(box.left + m + a, cy + a)
        ..close()
        ..moveTo(box.right - m, cy)
        ..lineTo(box.right - m - a, cy - a)
        ..lineTo(box.right - m - a, cy + a)
        ..close();
    } else {
      path
        ..moveTo(cx, box.top + m)
        ..lineTo(cx - a, box.top + m + a)
        ..lineTo(cx + a, box.top + m + a)
        ..close()
        ..moveTo(cx, box.bottom - m)
        ..lineTo(cx - a, box.bottom - m - a)
        ..lineTo(cx + a, box.bottom - m - a)
        ..close();
    }
    canvas.drawPath(path, f);
  }

  @override
  bool shouldRepaint(covariant _JkSliderPainter old) =>
      old.phase != phase || old.horizontal != horizontal || old.color != color;
}

class _JkStickPainter extends CustomPainter {
  final Offset knob;
  final List<bool> down;
  final bool active;
  _JkStickPainter(this.knob, this.down, this.active);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final r = math.min(size.width, size.height) / 2;
    final a = r * .14;
    for (var i = 0; i < 4; i++) {
      final dx = i == 1 ? -1.0 : (i == 3 ? 1.0 : 0.0);
      final dy = i == 0 ? -1.0 : (i == 2 ? 1.0 : 0.0);
      canvas.drawCircle(Offset(cx + dx * r * .72, cy + dy * r * .72), a,
          Paint()..color = down[i] ? _kJkLit : const Color(0x88FFFFFF));
    }
    canvas.drawCircle(Offset(cx + knob.dx, cy + knob.dy), r * .32,
        Paint()..color = active ? _kJkLit : const Color(0xCCFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _JkStickPainter old) => true;
}
