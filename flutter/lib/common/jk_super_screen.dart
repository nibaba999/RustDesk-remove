// Jakarta "super screen": the computer shows its desktop on a screen shaped
// like the controlling device (a phone's landscape screen, or this
// computer's own screen). Used by the phone and the desktop remote window.
//
// In order:
// 1. a screen of the computer already shaped like it: switch to it;
// 2. make one: Jakarta on macOS 14+ (CGVirtualDisplay, built in, any size)
//    or an installed Windows peer with a virtual display driver; switch to
//    it and size it;
// 3. otherwise the closest resolution of the current monitor.

import 'dart:async';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// The computer can make a screen by itself.
bool jkCanMakeScreen(PeerInfo pi) =>
    pi.platformAdditions['jk_vd'] == true ||
    (pi.platform == kPeerPlatformWindows &&
        pi.isInstalled &&
        (pi.isRustDeskIdd || pi.isAmyuniIdd));

// Sessions (by peer id) showing a screen they made.
final Set<String> _made = {};

bool jkMadeScreen(FFI ffi) => _made.contains(ffi.id);

/// Called when the session closes.
void jkForgetMadeScreen(FFI ffi, {bool plugOut = false}) {
  if (!_made.remove(ffi.id) || !plugOut) return;
  unawaited(bind.sessionToggleVirtualDisplay(
      sessionId: ffi.sessionId, index: kAllVirtualDisplay, on: false));
}

/// Makes the computer show a [w]x[h] screen (or the closest it can).
/// [what] names the target in messages ("手机", "本机屏幕").
Future<String> jkFitScreenTo(FFI ffi, int w, int h, {String what = ''}) async {
  final pi = ffi.ffiModel.pi;
  if (w <= 0 || h <= 0) return '无法读取屏幕尺寸';
  final aspect = w / h;
  if (pi.displays.length > 1) {
    for (var i = 0; i < pi.displays.length; i++) {
      final d = pi.displays[i];
      if (d.height <= 0) continue;
      if (((d.width / d.height) - aspect).abs() < 0.06) {
        if (i == pi.currentDisplay) return '已经在与$what比例匹配的屏幕上';
        openMonitorInTheSameTab(i, ffi, pi);
        return '已切换到与$what比例匹配的屏幕 ${i + 1}（${d.width}x${d.height}）';
      }
    }
  }
  if (!ffi.ffiModel.keyboard) return '没有控制权限，无法使用超级屏';
  if (jkCanMakeScreen(pi)) {
    final r = await _makeScreen(ffi, w, h, what);
    if (r != null) return r;
  }
  return _fitCurrent(ffi, w, h, what);
}

Future<String?> _makeScreen(FFI ffi, int w, int h, String what) async {
  final pi = ffi.ffiModel.pi;
  final mac = pi.platformAdditions['jk_vd'] == true;
  final before = pi.displays
      .map((d) => '${d.x},${d.y},${d.width},${d.height}')
      .toList();
  final n = pi.displays.length;
  int index = 0; // Amyuni: 0 = add one
  if (mac) {
    index = 1;
  } else if (pi.isRustDeskIdd) {
    final used = pi.RustDeskVirtualDisplays;
    index = List.generate(kMaxVirtualDisplayCount, (i) => i + 1)
        .firstWhere((i) => !used.contains(i), orElse: () => 0);
    if (index == 0) return null;
  }
  showToast('正在创建$what屏幕…');
  await bind.sessionToggleVirtualDisplay(
      sessionId: ffi.sessionId, index: index, on: true);
  for (var t = 0; t < 40 && pi.displays.length <= n; t++) {
    await Future.delayed(const Duration(milliseconds: 250));
  }
  if (pi.displays.length <= n) {
    return '电脑没有创建出新屏幕（Mac 需 macOS 14 以上并装 Jakarta Desk；Windows 需安装版并支持虚拟显示器）';
  }
  _made.add(ffi.id);
  var idx = pi.displays.length - 1;
  for (var i = 0; i < pi.displays.length; i++) {
    final d = pi.displays[i];
    if (!before.contains('${d.x},${d.y},${d.width},${d.height}') &&
        (!mac || (d.width == 1776 && d.height == 800))) {
      idx = i;
      break;
    }
  }
  openMonitorInTheSameTab(idx, ffi, pi);
  await Future.delayed(const Duration(milliseconds: 1200));
  if (mac) {
    // Our Mac screen takes any size.
    final hh = h.clamp(480, 2160);
    final ww = ((hh * w / h) / 8).round() * 8;
    await bind.sessionChangeResolution(
        sessionId: ffi.sessionId, display: idx, width: ww, height: hh);
    return '超级屏已开启：电脑新建了 ${ww}x$hh 的$what屏幕（已设为主屏幕）';
  }
  return '超级屏已开启。${await _fitCurrent(ffi, w, h, what)}';
}

Future<String> _fitCurrent(FFI ffi, int tw, int th, String what) async {
  final pi = ffi.ffiModel.pi;
  final display = pi.tryGetDisplayIfNotAllDisplay(display: pi.currentDisplay);
  if (display == null) return '请先选择单个显示器';
  final aspect = tw / th;
  int w, h;
  if (display.isVirtualDisplayResolution) {
    h = th.clamp(720, 1440);
    w = ((h * aspect) / 8).round() * 8;
  } else {
    final list = pi.resolutions
        .where((r) => r.width >= 800 && r.height >= 500 && r.width > r.height)
        .toList();
    if (list.isEmpty) return '这台电脑没有提供可选分辨率';
    double cost(Resolution r) =>
        (r.width / r.height - aspect).abs() * 10 + (r.height - th).abs() / th;
    list.sort((a, b) => cost(a).compareTo(cost(b)));
    w = list.first.width;
    h = list.first.height;
  }
  if (display.width == w && display.height == h) {
    return '已经是最适合的分辨率 ${w}x$h';
  }
  await bind.sessionChangeResolution(
      sessionId: ffi.sessionId, display: pi.currentDisplay, width: w, height: h);
  final exact =
      display.isVirtualDisplayResolution || ((w / h) - aspect).abs() < 0.05;
  return exact
      ? '已按$what比例切换为 ${w}x$h'
      : '电脑显示器不支持$what的比例，已切换为最接近的 ${w}x$h';
}

/// Removes the screen this session made and goes back to the first one.
Future<String> jkCloseMadeScreen(FFI ffi) async {
  final pi = ffi.ffiModel.pi;
  if (pi.displays.isNotEmpty) openMonitorInTheSameTab(0, ffi, pi);
  await Future.delayed(const Duration(milliseconds: 500));
  await bind.sessionToggleVirtualDisplay(
      sessionId: ffi.sessionId, index: kAllVirtualDisplay, on: false);
  _made.remove(ffi.id);
  return '已关闭超级屏';
}

Future<String> jkRestoreResolution(FFI ffi) async {
  final pi = ffi.ffiModel.pi;
  final d = pi.tryGetDisplayIfNotAllDisplay(display: pi.currentDisplay);
  if (d == null || !d.isOriginalResolutionSet || d.isVirtualDisplayResolution) {
    return '没有可恢复的原分辨率';
  }
  await bind.sessionChangeResolution(
      sessionId: ffi.sessionId,
      display: pi.currentDisplay,
      width: d.originalWidth,
      height: d.originalHeight);
  return '已恢复 ${d.originalWidth}x${d.originalHeight}';
}
