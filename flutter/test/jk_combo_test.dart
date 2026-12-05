import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/jakarta_keys.dart';

void main() {
  test('combo keys', () {
    final k = JkKey(id: 'a', key: 'VK_DELETE');
    k.auxAll = ['VK_CONTROL', 'VK_MENU'];
    expect(k.ctrl && k.alt && k.aux.isEmpty, true);
    expect(k.describe(false), 'Ctrl+Alt+Delete');
    k.auxAll = [...k.auxAll, 'RShift', 'VK_A', 'VK_DELETE', 'VK_A'];
    expect(k.aux, ['RShift', 'VK_A']); // main + dup removed
    expect(k.comboSize, 5);
    expect(k.describe(false), 'Ctrl+Alt+右Shift+A+Delete');
    final r = JkKey.fromJson(k.toJson());
    expect(r.aux, ['RShift', 'VK_A']);
    expect(r.ctrl && r.alt, true);
    final m = JkKey(id: 'b', key: 'VK_C', meta: true);
    expect(m.describe(true), '⌘C');
    m.auxAll = ['Meta', 'VK_SHIFT', 'VK_F5'];
    expect(m.describe(true), '⇧+⌘+F5+C');
    // modifier as main key, number pad, symbols all valid
    for (final c in ['VK_CONTROL', 'VK_NUMPAD5', 'VK_SLASH', 'Apps', 'VK_F12']) {
      expect(JkKey.fromJson({'id': 'x', 'key': c}).key, c);
    }
    // bad / too many aux dropped
    final j = JkKey.fromJson({'id': 'y', 'key': 'VK_Z', 'aux': ['bogus', 'VK_1', 'VK_2', 'VK_3', 'VK_4', 'VK_5', 'VK_6', 'VK_7']});
    expect(j.aux, ['VK_1', 'VK_2', 'VK_3', 'VK_4', 'VK_5']);
    expect(kJkMainKeys.length > 100, true);
    // old layouts without aux still load
    expect(JkKey.fromJson({'id': 'z', 'key': 'VK_V', 'ctrl': true}).aux, isEmpty);
    // armed modifiers merge into a floating key
    final left = JkKey(id: 'l', key: 'VK_LEFT');
    final cl = left.withMods({'VK_CONTROL', 'RShift'});
    expect(cl.ctrl, true);
    expect(cl.aux, ['RShift']);
    expect(cl.describe(true), '⌃+右⇧+←');
    expect(left.ctrl, false); // original untouched
    expect(JkKey(id: 'm', ctrl: true).modifierOnly, true);
    expect(JkKey(id: 'm', key: 'RShift').modifierOnly, true);
    expect(JkKey(id: 'm', key: 'VK_C', ctrl: true).modifierOnly, false);
    expect(JkKey(id: 'm', ctrl: true, trigger: JkTrigger.hold).modifierOnly, false);
  });
  test('preset library', () {
    var n = 0;
    for (final lib in [kJkMacPresets, kJkWinPresets]) {
      for (final g in lib) {
        for (final p in g.$2) {
          final k = p.toKey('x');
          final r = JkKey.fromJson(k.toJson());
          expect(r.allCodes.toSet(), p.codes.toSet(), reason: p.name);
          expect(r.allCodes.last, p.codes.last, reason: p.name);
          expect(r.icon, p.icon, reason: p.name);
          n++;
        }
      }
    }
    expect(n > 80, true);
    final sw = kJkMacPresets.first.$2.first; // 左边桌面
    expect(sw.combo(true), '⌃ + ←');
  });
}
