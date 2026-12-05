// Jakarta fork: icons for the on-screen keys.
//
// Every key can show an icon. "" picks one from what the key does (copy,
// paste, arrows, mouse buttons...), "none" shows text only, anything else
// is an id from [kJkIcons]. Mouse icons are drawn so the pressed button is
// visible; plain letter/F keys get a keycap with the key's name.

part of 'jakarta_keys.dart';

class JkIconDef {
  final String id;
  final String name;
  final String cat;
  final IconData? icon;
  final String? glyph;
  const JkIconDef(this.id, this.name, this.cat, {this.icon, this.glyph});
}

const kJkIconCats = ['鼠标与输入', '方向与编辑', '快捷操作', '系统与窗口', '媒体', '其他'];

const List<JkIconDef> kJkIcons = [
  // 鼠标与输入
  JkIconDef('mouse_l', '鼠标左键', '鼠标与输入'),
  JkIconDef('mouse_r', '鼠标右键', '鼠标与输入'),
  JkIconDef('mouse_m', '鼠标中键', '鼠标与输入'),
  JkIconDef('wheel', '滚轮（双向）', '鼠标与输入', icon: Icons.unfold_more),
  JkIconDef('wheel_up', '滚轮向上', '鼠标与输入',
      icon: Icons.keyboard_double_arrow_up),
  JkIconDef('wheel_down', '滚轮向下', '鼠标与输入',
      icon: Icons.keyboard_double_arrow_down),
  JkIconDef('trackpad', '触控板', '鼠标与输入', icon: Icons.mouse_outlined),
  JkIconDef('touch', '触屏', '鼠标与输入', icon: Icons.touch_app_outlined),
  JkIconDef('keyboard', '键盘', '鼠标与输入', icon: Icons.keyboard_outlined),
  JkIconDef('keycap', '按键', '鼠标与输入', icon: Icons.keyboard_alt_outlined),
  JkIconDef('ctrl', 'Ctrl', '鼠标与输入', icon: Icons.keyboard_control_key),
  JkIconDef('shift', 'Shift', '鼠标与输入', glyph: '⇧'),
  JkIconDef('alt', 'Alt', '鼠标与输入', glyph: 'Alt'),
  JkIconDef('option', 'Option', '鼠标与输入', icon: Icons.keyboard_option_key),
  JkIconDef('command', 'Command', '鼠标与输入',
      icon: Icons.keyboard_command_key),
  JkIconDef('win', 'Win 键', '鼠标与输入', icon: Icons.window),
  JkIconDef('capslock', '大写锁定', '鼠标与输入', icon: Icons.keyboard_capslock),
  JkIconDef('fn', 'F 键', '鼠标与输入', glyph: 'Fn'),
  JkIconDef('esc', 'Esc', '鼠标与输入', glyph: 'Esc'),
  // 方向与编辑
  JkIconDef('up', '上', '方向与编辑', icon: Icons.arrow_upward),
  JkIconDef('down', '下', '方向与编辑', icon: Icons.arrow_downward),
  JkIconDef('left', '左', '方向与编辑', icon: Icons.arrow_back),
  JkIconDef('right', '右', '方向与编辑', icon: Icons.arrow_forward),
  JkIconDef('enter', '回车', '方向与编辑', icon: Icons.keyboard_return),
  JkIconDef('backspace', '退格', '方向与编辑', icon: Icons.backspace_outlined),
  JkIconDef('delete', '删除', '方向与编辑', icon: Icons.delete_outline),
  JkIconDef('tab', 'Tab', '方向与编辑', icon: Icons.keyboard_tab),
  JkIconDef('space', '空格', '方向与编辑', icon: Icons.space_bar),
  JkIconDef('page_up', '上翻页', '方向与编辑', icon: Icons.arrow_circle_up),
  JkIconDef('page_down', '下翻页', '方向与编辑', icon: Icons.arrow_circle_down),
  JkIconDef('home', '行首', '方向与编辑', icon: Icons.first_page),
  JkIconDef('end', '行尾', '方向与编辑', icon: Icons.last_page),
  JkIconDef('copy', '复制', '方向与编辑', icon: Icons.content_copy),
  JkIconDef('paste', '粘贴', '方向与编辑', icon: Icons.content_paste),
  JkIconDef('cut', '剪切', '方向与编辑', icon: Icons.content_cut),
  JkIconDef('undo', '撤销', '方向与编辑', icon: Icons.undo),
  JkIconDef('redo', '重做', '方向与编辑', icon: Icons.redo),
  JkIconDef('select_all', '全选', '方向与编辑', icon: Icons.select_all),
  JkIconDef('bold', '加粗', '方向与编辑', icon: Icons.format_bold),
  JkIconDef('italic', '斜体', '方向与编辑', icon: Icons.format_italic),
  JkIconDef('underline', '下划线', '方向与编辑', icon: Icons.format_underlined),
  JkIconDef('text', '文字', '方向与编辑', icon: Icons.text_fields),
  // 快捷操作
  JkIconDef('save', '保存', '快捷操作', icon: Icons.save_outlined),
  JkIconDef('search', '搜索', '快捷操作', icon: Icons.search),
  JkIconDef('switch', '切换应用', '快捷操作', icon: Icons.swap_horiz),
  JkIconDef('close', '关闭', '快捷操作', icon: Icons.close),
  JkIconDef('plus', '新建', '快捷操作', icon: Icons.add),
  JkIconDef('refresh', '刷新', '快捷操作', icon: Icons.refresh),
  JkIconDef('print', '打印', '快捷操作', icon: Icons.print_outlined),
  JkIconDef('zoom_in', '放大', '快捷操作', icon: Icons.zoom_in),
  JkIconDef('zoom_out', '缩小', '快捷操作', icon: Icons.zoom_out),
  JkIconDef('edit', '编辑', '快捷操作', icon: Icons.edit_outlined),
  JkIconDef('brush', '画笔', '快捷操作', icon: Icons.brush_outlined),
  JkIconDef('link', '链接', '快捷操作', icon: Icons.link),
  JkIconDef('share', '分享', '快捷操作', icon: Icons.share_outlined),
  JkIconDef('download', '下载', '快捷操作', icon: Icons.download),
  JkIconDef('upload', '上传', '快捷操作', icon: Icons.upload),
  JkIconDef('mail', '邮件', '快捷操作', icon: Icons.mail_outline),
  JkIconDef('chat', '聊天', '快捷操作', icon: Icons.chat_bubble_outline),
  JkIconDef('code', '代码', '快捷操作', icon: Icons.code),
  JkIconDef('bug', '调试', '快捷操作', icon: Icons.bug_report_outlined),
  // 系统与窗口
  JkIconDef('desktop', '桌面', '系统与窗口', icon: Icons.desktop_windows_outlined),
  JkIconDef('folder', '文件夹', '系统与窗口', icon: Icons.folder_outlined),
  JkIconDef('run', '运行', '系统与窗口', icon: Icons.terminal),
  JkIconDef('lock', '锁屏', '系统与窗口', icon: Icons.lock_outline),
  JkIconDef('screenshot', '截图', '系统与窗口', icon: Icons.screenshot_monitor),
  JkIconDef('activity', '任务管理', '系统与窗口', icon: Icons.monitor_heart_outlined),
  JkIconDef('fullscreen', '全屏', '系统与窗口', icon: Icons.fullscreen),
  JkIconDef('minimize', '最小化', '系统与窗口', icon: Icons.minimize),
  JkIconDef('maximize', '最大化', '系统与窗口', icon: Icons.crop_square),
  JkIconDef('apps', '应用列表', '系统与窗口', icon: Icons.apps),
  JkIconDef('settings', '设置', '系统与窗口', icon: Icons.settings_outlined),
  JkIconDef('help', '帮助', '系统与窗口', icon: Icons.help_outline),
  JkIconDef('power', '电源', '系统与窗口', icon: Icons.power_settings_new),
  JkIconDef('sleep', '睡眠', '系统与窗口', icon: Icons.bedtime_outlined),
  JkIconDef('calc', '计算器', '系统与窗口', icon: Icons.calculate_outlined),
  // 媒体
  JkIconDef('play', '播放/暂停', '媒体', icon: Icons.play_arrow),
  JkIconDef('pause', '暂停', '媒体', icon: Icons.pause),
  JkIconDef('stop', '停止', '媒体', icon: Icons.stop),
  JkIconDef('next', '下一个', '媒体', icon: Icons.skip_next),
  JkIconDef('prev', '上一个', '媒体', icon: Icons.skip_previous),
  JkIconDef('forward', '快进', '媒体', icon: Icons.fast_forward),
  JkIconDef('rewind', '快退', '媒体', icon: Icons.fast_rewind),
  JkIconDef('vol_up', '音量+', '媒体', icon: Icons.volume_up_outlined),
  JkIconDef('vol_down', '音量-', '媒体', icon: Icons.volume_down_outlined),
  JkIconDef('mute', '静音', '媒体', icon: Icons.volume_off_outlined),
  JkIconDef('mic', '麦克风', '媒体', icon: Icons.mic_none),
  JkIconDef('camera', '相机', '媒体', icon: Icons.photo_camera_outlined),
  JkIconDef('brightness', '亮度', '媒体', icon: Icons.brightness_6_outlined),
  // 其他
  JkIconDef('star', '收藏', '其他', icon: Icons.star_outline),
  JkIconDef('bolt', '闪电', '其他', icon: Icons.bolt),
  JkIconDef('game', '游戏', '其他', icon: Icons.sports_esports_outlined),
  JkIconDef('flag', '旗帜', '其他', icon: Icons.flag_outlined),
  JkIconDef('heart', '喜欢', '其他', icon: Icons.favorite_border),
  JkIconDef('check', '确认', '其他', icon: Icons.check),
  JkIconDef('home_screen', '主页', '其他', icon: Icons.home_outlined),
  JkIconDef('more', '更多', '其他', icon: Icons.more_horiz),
];

final Map<String, JkIconDef> _jkIconById = {
  for (final d in kJkIcons) d.id: d,
};

JkIconDef? jkIconDef(String id) => _jkIconById[id];

/// Display name of an icon id, for the editor.
String jkIconName(String id) {
  if (id == 'cap') return '按键名';
  return _jkIconById[id]?.name ?? id;
}

/// Icon that matches what the key does; "cap" means a keycap with the
/// key's own name. Null for slide buttons and joysticks.
String? jkAutoIcon(JkKey k, {required bool mac, required bool touchMode}) {
  switch (k.type) {
    case JkType.mouse:
      return k.mouse == MouseButtons.right
          ? 'mouse_r'
          : k.mouse == MouseButtons.wheel
              ? 'mouse_m'
              : 'mouse_l';
    case JkType.wheel:
      return k.wheel == 0 ? 'wheel' : (k.wheel > 0 ? 'wheel_up' : 'wheel_down');
    case JkType.mode:
      return touchMode ? 'touch' : 'trackpad';
    case JkType.keyboard:
      return 'keyboard';
    case JkType.scroll:
    case JkType.joystick:
      return null;
    case JkType.key:
      if (k.aux.isNotEmpty) return _jkFallback(k, mac);
      return _jkForKey(k, mac) ?? _jkFallback(k, mac);
  }
}

String? _jkForKey(JkKey k, bool mac) {
  final c = k.ctrl, s = k.shift, a = k.alt, m = k.meta;
  final none = !c && !s && !a && !m;
  bool only({bool ctrl = false, bool shift = false, bool alt = false,
          bool meta = false}) =>
      c == ctrl && s == shift && a == alt && m == meta;
  final key = k.key;
  if (none) {
    switch (key) {
      case 'VK_UP':
        return 'up';
      case 'VK_DOWN':
        return 'down';
      case 'VK_LEFT':
        return 'left';
      case 'VK_RIGHT':
        return 'right';
      case 'VK_RETURN':
        return 'enter';
      case 'VK_BACK':
        return 'backspace';
      case 'VK_DELETE':
        return 'delete';
      case 'VK_TAB':
        return 'tab';
      case 'VK_SPACE':
        return 'space';
      case 'VK_PRIOR':
        return 'page_up';
      case 'VK_NEXT':
        return 'page_down';
      case 'VK_HOME':
        return 'home';
      case 'VK_END':
        return 'end';
      case 'VK_F5':
        return 'refresh';
      case 'VK_ESCAPE':
        return 'esc';
    }
    return null;
  }
  final primary = mac ? only(meta: true) : only(ctrl: true);
  if (primary) {
    switch (key) {
      case 'VK_C':
        return 'copy';
      case 'VK_V':
        return 'paste';
      case 'VK_X':
        return 'cut';
      case 'VK_Z':
        return 'undo';
      case 'VK_Y':
        return 'redo';
      case 'VK_A':
        return 'select_all';
      case 'VK_S':
        return 'save';
      case 'VK_F':
        return 'search';
      case 'VK_W':
      case 'VK_Q':
        return 'close';
      case 'VK_T':
      case 'VK_N':
        return 'plus';
      case 'VK_R':
        return 'refresh';
      case 'VK_P':
        return 'print';
      case 'VK_B':
        return 'bold';
      case 'VK_I':
        return 'italic';
      case 'VK_U':
        return 'underline';
      case 'VK_SPACE':
        return 'search';
      case 'VK_TAB':
        return 'switch';
      case 'VK_BACK':
        return 'delete';
      case 'VK_LEFT':
        return 'home';
      case 'VK_RIGHT':
        return 'end';
    }
  }
  if ((only(ctrl: true, shift: true) || only(meta: true, shift: true)) &&
      key == 'VK_Z') return 'redo';
  if (only(alt: true) && key == 'VK_TAB') return 'switch';
  if (only(alt: true) && key == 'VK_F4') return 'close';
  if (only(meta: true) && key == 'VK_D') return 'desktop';
  if (only(meta: true) && key == 'VK_E') return 'folder';
  if (only(meta: true) && key == 'VK_L') return 'lock';
  if (only(ctrl: true, meta: true) && key == 'VK_Q') return 'lock';
  if (only(meta: true) && key == 'VK_R') return 'run';
  if (only(meta: true, shift: true) &&
      (key == 'VK_S' || key == 'VK_3' || key == 'VK_4' || key == 'VK_5')) {
    return 'screenshot';
  }
  if (only(ctrl: true, shift: true) && key == 'VK_ESCAPE') return 'activity';
  if (only(alt: true, meta: true) && key == 'VK_ESCAPE') return 'activity';
  if (only(ctrl: true) && key == 'VK_UP') return 'desktop';
  return null;
}

/// Every keyboard key gets something: modifier glyphs, or a keycap with the
/// key's name.
String _jkFallback(JkKey k, bool mac) {
  final mods = [k.ctrl, k.shift, k.alt, k.meta].where((e) => e).length;
  if (k.key.isEmpty && mods == 1) {
    if (k.shift) return 'shift';
    if (k.ctrl) return 'ctrl';
    if (k.alt) return mac ? 'option' : 'alt';
    return mac ? 'command' : 'win';
  }
  if (mods == 0) return 'cap';
  if (mac && k.meta) return 'command';
  if (k.ctrl) return 'ctrl';
  if (k.meta) return 'win';
  if (k.alt) return mac ? 'option' : 'alt';
  return 'shift';
}

/// Draws icon [id] in [color]. [halo] adds a soft dark outline so a bare
/// icon reads on any picture.
Widget jkIcon(String id, JkKey k, double size, Color color,
    {bool halo = false}) {
  final shadows = halo
      ? const [
          Shadow(color: Color(0xCC000000), blurRadius: 3),
          Shadow(color: Color(0x99000000), blurRadius: 1, offset: Offset(0, 1)),
        ]
      : null;
  if (id.startsWith('mouse_')) {
    final b = id == 'mouse_r' ? 1 : (id == 'mouse_m' ? 2 : 0);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _JkMousePainter(b, color, halo)),
    );
  }
  String? glyph;
  final def = _jkIconById[id];
  if (id == 'cap') {
    glyph = k.mainName;
    if (glyph.isEmpty && k.aux.isNotEmpty) glyph = jkKeyName(k.aux.last, false);
    if (glyph.isEmpty) glyph = '?';
  } else {
    glyph = def?.glyph;
  }
  if (def?.icon != null) {
    return Icon(def!.icon, size: size, color: color, shadows: shadows);
  }
  if (glyph == null) {
    return Icon(Icons.help_outline, size: size, color: color, shadows: shadows);
  }
  // Keycap: rounded outline with the key's name inside.
  return Container(
    width: size,
    height: size * 0.86,
    padding: EdgeInsets.symmetric(horizontal: size * 0.08),
    decoration: BoxDecoration(
      border: Border.all(color: color, width: math.max(1.2, size * 0.06)),
      borderRadius: BorderRadius.circular(size * 0.2),
      boxShadow: halo
          ? const [BoxShadow(color: Color(0x66000000), blurRadius: 3)]
          : null,
    ),
    alignment: Alignment.center,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(glyph,
          style: TextStyle(
              color: color,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
              shadows: shadows)),
    ),
  );
}

/// A mouse with the pressed button filled in.
class _JkMousePainter extends CustomPainter {
  final int button; // 0 left, 1 right, 2 middle
  final Color color;
  final bool halo;
  _JkMousePainter(this.button, this.color, this.halo);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final w = s * 0.56, h = s * 0.86;
    final body = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2), width: w, height: h),
        Radius.circular(w / 2));
    final splitY = body.top + h * 0.42;
    final cx = size.width / 2;
    void draw(Color c, double stroke) {
      final p = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawRRect(body, p);
      canvas.drawLine(Offset(body.left, splitY), Offset(body.right, splitY), p);
      canvas.drawLine(Offset(cx, body.top), Offset(cx, splitY), p);
      final fill = Paint()..color = c;
      canvas.save();
      canvas.clipRRect(body);
      if (button == 0) {
        canvas.drawRect(Rect.fromLTRB(body.left, body.top, cx, splitY), fill);
      } else if (button == 1) {
        canvas.drawRect(Rect.fromLTRB(cx, body.top, body.right, splitY), fill);
      }
      canvas.restore();
      if (button == 2) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset(cx, body.top + h * 0.22),
                    width: w * 0.22,
                    height: h * 0.24),
                Radius.circular(w * 0.11)),
            fill);
      }
    }

    if (halo) draw(const Color(0x88000000), s * 0.13);
    draw(color, s * 0.07);
  }

  @override
  bool shouldRepaint(covariant _JkMousePainter old) =>
      old.button != button || old.color != color || old.halo != halo;
}
