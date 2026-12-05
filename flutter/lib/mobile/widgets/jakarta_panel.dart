// Jakarta fork: the docked key panel.
//
// One panel replaces RustDesk's small key strip and works alongside the
// floating keys. Pages: common shortcuts, a full keyboard with sticky
// modifiers (tap = next key only, double tap = lock), function/system keys,
// and the user's own keys. Text can be typed with the phone's input method
// and sent in one go. In landscape every row is split into a left and a
// right half so the middle of the remote screen stays visible.

part of 'jakarta_keys.dart';

enum _PKind { key, mod, scroll, gap }

class _PK {
  final _PKind kind;
  final JkKey? k;
  final String mod;
  final String label;
  final int dir;
  final double flex;

  _PK.key(JkKey key, {this.flex = 1, String? text})
      : kind = _PKind.key,
        k = key,
        mod = '',
        label = text ?? key.label,
        dir = 0;
  _PK.mod(this.mod, this.label, {this.flex = 1})
      : kind = _PKind.mod,
        k = null,
        dir = 0;
  _PK.scroll(this.label, this.dir, {this.flex = 1})
      : kind = _PKind.scroll,
        k = null,
        mod = '';
  _PK.gap({this.flex = 1})
      : kind = _PKind.gap,
        k = null,
        mod = '',
        label = '',
        dir = 0;

  String get id => k?.id ?? 'p-${kind.name}-$mod$dir$label';
}

const _kPanelTabs = ['常用', '键盘', '功能', '我的'];

extension _JkPanel on _JakartaKeysOverlayState {
  // ---------------------------------------------------------------- state

  void _onPanelToggle() {
    if (!mounted) return;
    if (!jkPanelOpen.value) {
      _releaseAll();
      _oneShot.clear();
    }
    _refresh();
  }

  void _loadPanel() {
    try {
      final s = bind.mainGetLocalOption(key: _JakartaKeysOverlayState._panelKey);
      if (s.isEmpty) return;
      final m = jsonDecode(s) as Map<String, dynamic>;
      _panelPage = ((m['page'] as num?)?.toInt() ?? 0).clamp(0, 3);
      _panelHP = ((m['hp'] as num?)?.toDouble() ?? 0.40).clamp(0.2, 0.75);
      _panelHL = ((m['hl'] as num?)?.toDouble() ?? 0.45).clamp(0.3, 0.85);
      _panelAlpha = ((m['a'] as num?)?.toDouble() ?? 0.85).clamp(0.3, 1.0);
    } catch (_) {}
  }

  void _savePanel() {
    bind.mainSetLocalOption(
        key: _JakartaKeysOverlayState._panelKey,
        value: jsonEncode({
          'page': _panelPage,
          'hp': _panelHP,
          'hl': _panelHL,
          'a': _panelAlpha,
        }));
  }

  void _refresh() => _set(() {});

  void _set(VoidCallback fn) {
    // ignore: invalid_use_of_protected_member
    setState(fn);
  }

  // ---------------------------------------------------------------- keys

  String get _pm => _isMac ? _kModMeta : _kModCtrl;

  JkKey _pk(String label, String key,
      {List<String> mods = const [],
      bool repeat = false,
      String? id}) {
    return JkKey(
      id: 'p-${id ?? '$key${mods.join()}'}',
      label: label,
      key: key,
      ctrl: mods.contains(_kModCtrl),
      shift: mods.contains(_kModShift),
      alt: mods.contains(_kModAlt),
      meta: mods.contains(_kModMeta),
      trigger: repeat ? JkTrigger.hold : JkTrigger.tap,
      repeat: repeat,
    );
  }

  /// Shortcut with the platform's main modifier (⌘ on Mac, Ctrl elsewhere).
  _PK _sc(String name, String key, String letter, {bool shift = false}) {
    final mac = _isMac;
    final combo = mac
        ? '${shift ? '⇧' : ''}⌘$letter'
        : 'Ctrl+${shift ? 'Shift+' : ''}$letter';
    return _PK.key(_pk('$name\n$combo', key,
        mods: [_pm, if (shift) _kModShift]));
  }

  _PK _mouse(String label, MouseButtons b,
      {bool hold = false, int clicks = 1}) {
    return _PK.key(JkKey(
      id: 'p-mouse-${b.name}-$clicks',
      label: label,
      type: JkType.mouse,
      mouse: b,
      clicks: clicks,
      trigger: hold ? JkTrigger.hold : JkTrigger.tap,
    ));
  }

  List<List<_PK>> _pageCommon() {
    final mac = _isMac;
    return [
      [
        _PK.key(_pk('Esc', 'VK_ESCAPE')),
        _sc('撤销', 'VK_Z', 'Z'),
        _sc('复制', 'VK_C', 'C'),
        _sc('粘贴', 'VK_V', 'V'),
        _sc('剪切', 'VK_X', 'X'),
        _sc('全选', 'VK_A', 'A'),
      ],
      [
        _PK.key(_pk('Tab', 'VK_TAB')),
        _PK.key(mac
            ? _pk('切换应用\n⌘Tab', 'VK_TAB', mods: [_kModMeta])
            : _pk('切换窗口\nAlt+Tab', 'VK_TAB', mods: [_kModAlt])),
        _sc('保存', 'VK_S', 'S'),
        _sc('查找', 'VK_F', 'F'),
        _sc('关闭', 'VK_W', 'W'),
        _PK.key(_pk('⌫', 'VK_BACK', repeat: true)),
      ],
      [
        _mouse('左键\n按住拖动', MouseButtons.left, hold: true),
        _mouse('右键', MouseButtons.right),
        _PK.gap(),
        _PK.key(_pk('↑', 'VK_UP', repeat: true)),
        _PK.gap(),
        _PK.scroll('滚动\n▲', 1),
      ],
      [
        _mouse('双击', MouseButtons.left, clicks: 2),
        _PK.key(_pk('回车', 'VK_RETURN')),
        _PK.key(_pk('←', 'VK_LEFT', repeat: true)),
        _PK.key(_pk('↓', 'VK_DOWN', repeat: true)),
        _PK.key(_pk('→', 'VK_RIGHT', repeat: true)),
        _PK.scroll('滚动\n▼', -1),
      ],
    ];
  }

  List<List<_PK>> _pageKeyboard() {
    final mac = _isMac;
    final shifted = _oneShot.contains(_kModShift) || _locked.contains(_kModShift);
    _PK c(String label, String key, {double flex = 1, bool repeat = false}) {
      final l = (shifted && label.length == 1) ? label.toUpperCase() : label;
      return _PK.key(_pk(l, key, repeat: repeat, id: 'kb-$key'), flex: flex);
    }

    _PK letter(String ch) => c(ch, 'VK_${ch.toUpperCase()}');
    final ctrl = _PK.mod(_kModCtrl, mac ? '⌃' : 'Ctrl', flex: 1.6);
    final alt = _PK.mod(_kModAlt, mac ? '⌥' : 'Alt', flex: 1.3);
    final cmd = _PK.mod(_kModMeta, mac ? '⌘' : 'Win', flex: 1.3);
    return [
      [
        c('`', '`'),
        for (final d in '1234567890'.split('')) c(d, 'VK_$d'),
        c('-', 'VK_MINUS'),
        c('=', 'VK_PLUS'),
        c('⌫', 'VK_BACK', flex: 1.5, repeat: true),
      ],
      [
        c('Tab', 'VK_TAB', flex: 1.5),
        for (final ch in 'qwertyuiop'.split('')) letter(ch),
        c('[', 'VK_LBRACKET'),
        c(']', 'VK_RBRACKET'),
        c('\\', 'VK_BACKSLASH'),
      ],
      [
        c('Esc', 'VK_ESCAPE', flex: 1.6),
        for (final ch in 'asdfghjkl'.split('')) letter(ch),
        c(';', 'VK_SEMICOLON'),
        c("'", 'VK_QUOTE'),
        c('回车', 'VK_RETURN', flex: 1.9),
      ],
      [
        _PK.mod(_kModShift, '⇧', flex: 2.1),
        for (final ch in 'zxcvbnm'.split('')) letter(ch),
        c(',', 'VK_COMMA'),
        c('.', '.'),
        c('/', 'VK_SLASH'),
        c('↑', 'VK_UP', repeat: true),
        c('Del', 'VK_DELETE', repeat: true),
      ],
      [
        ctrl,
        if (mac) alt else cmd,
        if (mac) cmd else alt,
        c('空格', 'VK_SPACE', flex: 5.5, repeat: true),
        c('←', 'VK_LEFT', repeat: true),
        c('↓', 'VK_DOWN', repeat: true),
        c('→', 'VK_RIGHT', repeat: true),
      ],
    ];
  }

  List<List<_PK>> _pageFunction() {
    final mac = _isMac;
    _PK f(String label, String key, {List<String> mods = const []}) =>
        _PK.key(_pk(label, key, mods: mods));
    return [
      [for (var i = 1; i <= 6; i++) f('F$i', 'VK_F$i')],
      [for (var i = 7; i <= 12; i++) f('F$i', 'VK_F$i')],
      [
        f('Home', 'VK_HOME'),
        f('End', 'VK_END'),
        f('PgUp', 'VK_PRIOR'),
        f('PgDn', 'VK_NEXT'),
        f('Ins', 'VK_INSERT'),
        f('Del', 'VK_DELETE'),
      ],
      if (mac)
        [
          f('搜索\n⌘空格', 'VK_SPACE', mods: [_kModMeta]),
          f('调度中心\n⌃↑', 'VK_UP', mods: [_kModCtrl]),
          f('截屏\n⇧⌘4', 'VK_4', mods: [_kModMeta, _kModShift]),
          f('强制退出\n⌥⌘Esc', 'VK_ESCAPE', mods: [_kModMeta, _kModAlt]),
          f('退出\n⌘Q', 'VK_Q', mods: [_kModMeta]),
          f('锁屏', 'LOCK_SCREEN'),
        ]
      else
        [
          f('桌面\nWin+D', 'VK_D', mods: [_kModMeta]),
          f('文件\nWin+E', 'VK_E', mods: [_kModMeta]),
          f('任务管理器', 'VK_ESCAPE', mods: [_kModCtrl, _kModShift]),
          f('关闭\nAlt+F4', 'VK_F4', mods: [_kModAlt]),
          f('截图\nWin+⇧S', 'VK_S', mods: [_kModMeta, _kModShift]),
          f('锁屏', 'LOCK_SCREEN'),
        ],
      if (!mac)
        [
          f('Ctrl+Alt\n+Del', 'CTRL_ALT_DEL'),
          f('PrtScr', 'VK_SNAPSHOT'),
          f('开始\nWin', 'Meta'),
          f('运行\nWin+R', 'VK_R', mods: [_kModMeta]),
          f('设置\nWin+I', 'VK_I', mods: [_kModMeta]),
          f('菜单', 'Apps'),
        ],
    ];
  }

  // ---------------------------------------------------------------- input

  Set<String> get _activeMods => {..._oneShot, ..._locked};

  void _tapMod(String m) {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    if (_locked.contains(m)) {
      _locked.remove(m);
    } else if (_oneShot.contains(m)) {
      final last = _modTapAt[m];
      _oneShot.remove(m);
      if (last != null && now.difference(last).inMilliseconds < 450) {
        _locked.add(m);
      }
    } else {
      _oneShot.add(m);
    }
    _modTapAt[m] = now;
    _refresh();
  }

  void _pDown(_PK p) {
    switch (p.kind) {
      case _PKind.mod:
        _tapMod(p.mod);
        return;
      case _PKind.scroll:
        HapticFeedback.lightImpact();
        _sender.scroll(p.dir);
        _repeatTimers[p.id]?.cancel();
        _repeatTimers[p.id] = Timer(const Duration(milliseconds: 350), () {
          _repeatTimers[p.id] =
              Timer.periodic(const Duration(milliseconds: 70), (_) {
            _sender.scroll(p.dir);
          });
        });
        _held[p.id] = () {};
        _refresh();
        return;
      case _PKind.gap:
        return;
      case _PKind.key:
        var k = p.k!;
        final mods = _activeMods;
        if (k.type == JkType.key && mods.isNotEmpty) k = k.withMods(mods);
        _onDown(k);
        if (_oneShot.isNotEmpty && k.type == JkType.key) _oneShot.clear();
        _refresh();
    }
  }

  void _pUp(_PK p) {
    if (p.kind == _PKind.scroll) {
      _release(p.id);
    } else if (p.kind == _PKind.key) {
      _onUp(p.k!);
    }
    _refresh();
  }

  // ---------------------------------------------------------------- text

  Future<void> _sendText() async {
    final ctl = TextEditingController();
    _set(() => _textOpen = true);
    final res = await jkWithLocalInput(() => showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        content: TextField(
          controller: ctl,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(
              labelText: '输入文字',
              hintText: '打好后一次发送到电脑当前光标处'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 0),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 2),
              child: const Text('发送并回车')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, 1),
              child: const Text('发送')),
        ],
      ),
    ));
    if (mounted) _set(() => _textOpen = false);
    final text = ctl.text;
    if (res == null || res == 0 || !_sender._allowed) return;
    if (text.isNotEmpty) {
      bind.sessionInputString(sessionId: widget.ffi.sessionId, value: text);
    }
    if (res == 2) {
      _sender.keyTap(_pk('', 'VK_RETURN'));
    }
  }

  // ---------------------------------------------------------------- build

  Widget _pFace(_PK p) {
    final held = _held.containsKey(p.id) ||
        (p.k != null && _held.containsKey(p.k!.id));
    Color bg = const Color(0xFF2B2B2B);
    Color fg = Colors.white;
    if (p.kind == _PKind.mod) {
      if (_locked.contains(p.mod)) {
        bg = Colors.amber;
        fg = Colors.black;
      } else if (_oneShot.contains(p.mod)) {
        bg = const Color(0xFF2196F3);
      } else {
        bg = const Color(0xFF3A3A3A);
      }
    } else if (held) {
      bg = const Color(0xFF2196F3);
    } else if (p.k?.type == JkType.mouse || p.kind == _PKind.scroll) {
      bg = const Color(0xFF263238);
    }
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.white24, width: 0.8),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          p.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: TextStyle(
              color: fg, fontSize: 15, height: 1.15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _pButton(_PK p) {
    if (p.kind == _PKind.gap) return const SizedBox.expand();
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _pDown(p),
      onPointerUp: (_) => _pUp(p),
      onPointerCancel: (_) {
        if (p.kind == _PKind.key) {
          _release(p.k!.id);
        } else {
          _release(p.id);
        }
        _refresh();
      },
      child: Padding(padding: const EdgeInsets.all(2), child: _pFace(p)),
    );
  }

  Widget _pRows(List<List<_PK>> rows) {
    return Column(children: [
      for (final r in rows)
        Expanded(
          child: Row(children: [
            for (final p in r)
              Expanded(flex: (p.flex * 10).round(), child: _pButton(p)),
          ]),
        ),
    ]);
  }

  /// Splits each row at half its total flex.
  (List<List<_PK>>, List<List<_PK>>) _split(List<List<_PK>> rows) {
    final l = <List<_PK>>[], r = <List<_PK>>[];
    for (final row in rows) {
      final total = row.fold<double>(0, (a, p) => a + p.flex);
      var acc = 0.0;
      final a = <_PK>[], b = <_PK>[];
      for (final p in row) {
        if (acc + p.flex / 2 <= total / 2) {
          a.add(p);
        } else {
          b.add(p);
        }
        acc += p.flex;
      }
      l.add(a);
      r.add(b);
    }
    return (l, r);
  }

  /// A user key in the 「我的」 grid, labelled like the floating key.
  _PK _mineKey(JkKey k) {
    final t = _title(k);
    return _PK.key(k, text: t.isEmpty ? k.describe(_isMac) : t);
  }

  Widget _pMine(bool landscape) {
    final keys = _keys;
    Widget tool(IconData icon, String text, VoidCallback onTap,
            {bool on = false}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: OutlinedButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 16, color: on ? Colors.black : Colors.white),
            label: Text(text,
                style: TextStyle(color: on ? Colors.black : Colors.white)),
            style: OutlinedButton.styleFrom(
              backgroundColor: on ? Colors.amber : null,
              side: const BorderSide(color: Colors.white38),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
        );
    final cols = landscape ? 8 : 5;
    final grid = <Widget>[];
    for (var i = 0; i < keys.length; i += cols) {
      final row = keys.sublist(i, math.min(i + cols, keys.length));
      grid.add(SizedBox(
        height: 52,
        child: Row(children: [
          for (final k in row)
            Expanded(
              child: _myEdit
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openEditor(k),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Stack(children: [
                          Positioned.fill(child: _pFace(_mineKey(k))),
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(7),
                                border:
                                    Border.all(color: Colors.amber, width: 1.5),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    )
                  : (k.type == JkType.scroll || k.type == JkType.joystick)
                      ? Padding(
                          padding: const EdgeInsets.all(2),
                          child: _pFace(_mineKey(k)))
                      : _pButton(_mineKey(k)),
            ),
          for (var j = row.length; j < cols; j++) const Expanded(child: SizedBox()),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          tool(Icons.edit, _myEdit ? '编辑中（点按键修改）' : '编辑',
              () => _set(() => _myEdit = !_myEdit),
              on: _myEdit),
          tool(Icons.add, '添加', () => _addKey(float: false)),
          tool(Icons.open_with, '摆放悬浮键', () {
            _releaseAll();
            _set(() {
              _myEdit = false;
              _editing = true;
            });
          }),
          tool(Icons.restart_alt, '恢复默认', _resetDefaults),
        ]),
      ),
      Expanded(
        child: keys.isEmpty
            ? const Center(
                child: Text('还没有自定义按键，点「添加」',
                    style: TextStyle(color: Colors.white70)))
            : ListView(padding: EdgeInsets.zero, children: grid),
      ),
    ]);
  }

  Widget _pHeader(Size size, bool landscape) {
    Widget tab(int i) {
      final on = _panelPage == i && !_panelCollapsed;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _releaseAll();
          _set(() {
            _panelPage = i;
            _panelCollapsed = false;
            _myEdit = false;
          });
          _savePanel();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: on ? const Color(0xFF2196F3) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(_kPanelTabs[i],
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ),
      );
    }

    Widget icon(IconData i, String tip, VoidCallback onTap) => IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
          icon: Icon(i, color: Colors.white, size: 20),
          onPressed: onTap,
        );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Drag the header up/down to resize the panel.
      onVerticalDragUpdate: (d) => _set(() {
        final dh = -d.delta.dy / size.height;
        if (landscape) {
          _panelHL = (_panelHL + dh).clamp(0.3, 0.85);
        } else {
          _panelHP = (_panelHP + dh).clamp(0.2, 0.75);
        }
        _panelCollapsed = false;
      }),
      onVerticalDragEnd: (_) => _savePanel(),
      child: SizedBox(
        height: 40,
        child: Row(children: [
          const SizedBox(width: 2),
          const Icon(Icons.drag_handle, color: Colors.white54, size: 18),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [for (var i = 0; i < 4; i++) tab(i)]),
            ),
          ),
          icon(Icons.text_fields, '输入文字', _sendText),
          if (widget.onSystemKeyboard != null)
            icon(Icons.keyboard_alt_outlined, '手机键盘（逐字输入）', () {
              jkPanelOpen.value = false;
              widget.onSystemKeyboard!();
            }),
          icon(Icons.opacity, '透明度', () {
            _set(() {
              _panelAlpha = _panelAlpha > 0.8
                  ? 0.6
                  : (_panelAlpha > 0.5 ? 0.35 : 0.9);
            });
            _savePanel();
          }),
          icon(_panelCollapsed ? Icons.expand_less : Icons.expand_more,
              _panelCollapsed ? '展开' : '收起',
              () => _set(() => _panelCollapsed = !_panelCollapsed)),
          icon(Icons.close, '关闭', () => jkPanelOpen.value = false),
        ]),
      ),
    );
  }

  /// Top edge of the open panel, or null when closed.
  double? _panelTop(Size size) {
    if (!jkPanelOpen.value || _editing || _textOpen) return null;
    if (_panelCollapsed) return size.height - 40;
    final landscape = size.width > size.height;
    return size.height - (landscape ? _panelHL : _panelHP) * size.height - 40;
  }

  Widget _buildPanel(Size size) {
    final landscape = size.width > size.height;
    final bg = Colors.black.withOpacity(_panelAlpha);
    final header = Container(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(math.max(_panelAlpha, 0.7)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: _pHeader(size, landscape),
    );
    if (_panelCollapsed) {
      return Positioned(left: 0, right: 0, bottom: 0, child: header);
    }
    final h = (landscape ? _panelHL : _panelHP) * size.height;

    Widget body;
    if (_panelPage == 3) {
      body = Container(
          color: bg,
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: _pMine(landscape));
    } else {
      final rows = _panelPage == 0
          ? _pageCommon()
          : _panelPage == 1
              ? _pageKeyboard()
              : _pageFunction();
      if (landscape) {
        final (l, r) = _split(rows);
        // The middle stays empty (and lets touches through to the remote).
        body = Row(children: [
          Expanded(
              flex: 38,
              child: Container(
                  color: bg,
                  padding: const EdgeInsets.all(3),
                  child: _pRows(l))),
          const Spacer(flex: 24),
          Expanded(
              flex: 38,
              child: Container(
                  color: bg,
                  padding: const EdgeInsets.all(3),
                  child: _pRows(r))),
        ]);
      } else {
        body = Container(
            color: bg,
            padding: const EdgeInsets.fromLTRB(3, 2, 3, 4),
            child: _pRows(rows));
      }
    }
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: h + 40,
      child: Column(children: [header, Expanded(child: body)]),
    );
  }
}
