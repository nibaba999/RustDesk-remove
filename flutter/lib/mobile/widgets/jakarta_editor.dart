// Jakarta fork: key editor, icon picker, bulk size, schemes.
//
// Every dialog here that has a text field runs inside jkWithLocalInput, so
// the phone keyboard types into the field instead of the remote computer.

part of 'jakarta_keys.dart';

ThemeData _jkDarkTheme(BuildContext context) => ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF5B9BF0),
        secondary: Color(0xFF5B9BF0),
        surface: Color(0xFF1F2328),
      ),
      useMaterial3: true,
    );

class _JkScheme {
  String name;
  String platform; // 'mac' or 'win'
  List<JkKey> land;
  List<JkKey> port;
  _JkScheme(this.name, this.platform, this.land, this.port);

  Map<String, dynamic> toJson() => {
        'name': name,
        'platform': platform,
        'land': land.map((e) => e.toJson()).toList(),
        'port': port.map((e) => e.toJson()).toList(),
        'v': 1,
      };

  static List<JkKey> _keys(dynamic a) {
    if (a is! List) return [];
    final out = <JkKey>[];
    for (final e in a) {
      if (e is Map && out.length < kJkMaxKeys) {
        final k = JkKey.fromJson(Map<String, dynamic>.from(e));
        if (k.id.isNotEmpty) out.add(k);
      }
    }
    return out;
  }

  static _JkScheme? fromJson(dynamic m) {
    if (m is! Map) return null;
    var name = (m['name'] ?? '').toString().trim();
    if (name.length > 24) name = name.substring(0, 24);
    final s = _JkScheme(name, (m['platform'] ?? '').toString(),
        _keys(m['land']), _keys(m['port']));
    if (s.name.isEmpty || (s.land.isEmpty && s.port.isEmpty)) return null;
    return s;
  }
}

const _kJkShare = 'JKKEYS1:';
const _kJkSchemesKey = 'jk-schemes';

extension _JkEditor on _JakartaKeysOverlayState {
  // ---------------------------------------------------------------- editor

  Widget _section(String title, Widget child) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            child,
          ],
        ),
      );

  Widget _chips<T>(List<(T, String)> items, T value, void Function(T) onSel) {
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final it in items)
        ChoiceChip(
          label: Text(it.$2),
          selected: it.$1 == value,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => onSel(it.$1),
        ),
    ]);
  }

  Future<void> _openEditor(JkKey k, {bool isNew = false}) async {
    _releaseAll();
    final e = k.copy();
    final mac = _isMac;
    final oldRect = isNew ? null : _rectOf(k, _size);
    final nameCtl = TextEditingController(text: e.label);
    var result = 0; // 0 cancel, 1 save, 2 delete

    await jkWithLocalInput(() => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: const Color(0xFF1F2328),
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
          builder: (ctx) => Theme(
            data: _jkDarkTheme(ctx),
            child: StatefulBuilder(builder: (ctx, setSheet) {
              void upd(VoidCallback f) {
                f();
                e.normalize();
                setSheet(() {});
              }

              final mq = MediaQuery.of(ctx);
              final auto = e.type == JkType.mode
                  ? (_touchMode ? '触屏' : '触控板')
                  : e.describe(mac);
              final autoIcon =
                  jkAutoIcon(e, mac: mac, touchMode: _touchMode);
              final iconCapable =
                  e.type != JkType.scroll && e.type != JkType.joystick;
              final shownIcon = e.icon.isEmpty ? autoIcon : e.icon;

              final sections = <Widget>[
                _section(
                    '功能',
                    _chips<JkType>([
                      for (final t in const [
                        JkType.key,
                        JkType.mouse,
                        JkType.wheel,
                        JkType.scroll,
                        JkType.joystick,
                        JkType.mode,
                        JkType.keyboard,
                      ])
                        (t, kJkTypeNames[t]!)
                    ], e.type, (t) {
                      upd(() {
                        if (e.type == t) return;
                        e.type = t;
                        e.icon = '';
                        if (t == JkType.mouse) e.trigger = JkTrigger.hold;
                        if (t == JkType.key) e.trigger = JkTrigger.tap;
                        if (t == JkType.scroll || t == JkType.joystick) {
                          e.opacity = math.min(e.opacity, 0.6);
                        }
                      });
                    })),
              ];

              if (e.type == JkType.key) {
                final combos = jkCombos(mac);
                sections.add(_section(
                    '常用组合（点一下直接套用）',
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final c in combos)
                        ChoiceChip(
                          label: Text(c.name),
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          selected: e.key == c.key &&
                              e.aux.isEmpty &&
                              e.ctrl == c.ctrl &&
                              e.shift == c.shift &&
                              e.alt == c.alt &&
                              e.meta == c.meta,
                          onSelected: (_) => upd(() {
                            final wasPreset = e.label.isEmpty ||
                                combos.any((x) => x.name == e.label);
                            e.key = c.key;
                            e.aux = [];
                            e.ctrl = c.ctrl;
                            e.shift = c.shift;
                            e.alt = c.alt;
                            e.meta = c.meta;
                            e.icon = '';
                            if (wasPreset) {
                              // Name it after the shortcut, unless the
                              // automatic name says the same.
                              e.label = c.name == e.mainName ? '' : c.name;
                              nameCtl.text = e.label;
                            }
                          }),
                        ),
                    ])));
                final combo = e.auxAll;
                final full = e.comboSize >= kJkMaxComboKeys;
                Widget slot(String text,
                        {required VoidCallback onTap,
                        VoidCallback? onDelete,
                        bool main = false}) =>
                    InputChip(
                      label: Text(text,
                          style: TextStyle(
                              fontWeight:
                                  main ? FontWeight.bold : FontWeight.normal)),
                      backgroundColor:
                          main ? const Color(0xFF2E4A6E) : null,
                      visualDensity: VisualDensity.compact,
                      onPressed: onTap,
                      onDeleted: onDelete,
                    );
                const plus = Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2),
                    child: Text('+',
                        style: TextStyle(color: Colors.white54, fontSize: 16)));
                sections.add(_section(
                    '自定义组合键（辅键 + 主键，最多 $kJkMaxComboKeys 个键）',
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                              spacing: 4,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (var i = 0; i < combo.length; i++) ...[
                                  slot('辅键${i + 1}：${jkKeyName(combo[i], mac)}',
                                      onTap: () async {
                                    final v = await _pickKey(ctx,
                                        title: '更换辅键${i + 1}',
                                        current: combo[i],
                                        taken: {...combo, e.key}..remove(combo[i]));
                                    if (v != null && v.isNotEmpty) {
                                      upd(() {
                                        final l = e.auxAll;
                                        l[i] = v;
                                        e.auxAll = l;
                                        e.icon = '';
                                      });
                                    }
                                  }, onDelete: () => upd(() {
                                        final l = e.auxAll..removeAt(i);
                                        e.auxAll = l;
                                        e.icon = '';
                                      })),
                                  plus,
                                ],
                                slot(
                                    e.key.isEmpty
                                        ? '主键：（无）'
                                        : '主键：${jkKeyName(e.key, mac)}',
                                    main: true, onTap: () async {
                                  final v = await _pickKey(ctx,
                                      title: '选择主键',
                                      current: e.key,
                                      allowNone: true,
                                      taken: combo.toSet());
                                  if (v != null) {
                                    upd(() {
                                      e.key = v;
                                      e.auxAll = e.auxAll;
                                      e.icon = '';
                                    });
                                  }
                                }),
                              ]),
                          const SizedBox(height: 8),
                          Row(children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.add, size: 18),
                              label: Text(full
                                  ? '已满 $kJkMaxComboKeys 个键'
                                  : '添加辅键'),
                              onPressed: full
                                  ? null
                                  : () async {
                                      final v = await _pickKey(ctx,
                                          title: '添加辅键',
                                          current: '',
                                          taken: {...combo, e.key});
                                      if (v != null && v.isNotEmpty) {
                                        upd(() {
                                          e.auxAll = [...e.auxAll, v];
                                          e.icon = '';
                                        });
                                      }
                                    },
                            ),
                            const SizedBox(width: 8),
                            if (combo.isNotEmpty || e.key.isNotEmpty)
                              TextButton(
                                onPressed: () => upd(() {
                                  e.auxAll = [];
                                  e.key = '';
                                  e.icon = '';
                                }),
                                child: const Text('清空'),
                              ),
                          ]),
                          const SizedBox(height: 4),
                          Text(
                              '当前：${e.describe(mac)}（共 ${e.comboSize} 个键）\n'
                              '按下时：辅键依次按住 → 按主键 → 倒序松开。点键名可更换，点 × 删除。'
                              '${e.modifierOnly ? '\n只有修饰键：点一下会先「预按」它，再点任意按键就组成组合（如先点 Ctrl 再点 ← = Ctrl+←）。想单独发送（如 Shift 切输入法），把高级里的触发方式改成「按住」。' : ''}',
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                        ])));
              } else if (e.type == JkType.mouse) {
                sections.add(_section(
                    '鼠标按键',
                    _chips<MouseButtons>(const [
                      (MouseButtons.left, '左键'),
                      (MouseButtons.right, '右键'),
                      (MouseButtons.wheel, '中键'),
                    ], e.mouse, (v) => upd(() => e.mouse = v))));
                if (e.trigger == JkTrigger.tap) {
                  sections.add(_section(
                      '点击次数',
                      _chips<int>(const [(1, '单击'), (2, '双击'), (3, '三击')],
                          e.clicks, (v) => upd(() => e.clicks = v))));
                }
              } else if (e.type == JkType.wheel) {
                sections.add(_section(
                    '滚动方向',
                    _chips<int>(const [
                      (0, '双向（上半向上，下半向下）'),
                      (1, '仅向上'),
                      (-1, '仅向下'),
                    ], e.wheel, (v) => upd(() {
                          e.wheel = v;
                          e.icon = '';
                        }))));
              } else if (e.type == JkType.scroll) {
                sections.add(_section(
                    '滑动时发送',
                    _chips<int>([
                      for (var i = 0; i < kJkSlideNames.length; i++)
                        (i, kJkSlideNames[i])
                    ], e.slide, (v) => upd(() => e.slide = v))));
              } else if (e.type == JkType.joystick) {
                sections.add(_section(
                    '摇杆发送',
                    _chips<int>(const [(0, '方向键 ↑←↓→'), (1, 'WASD')],
                        e.stick, (v) => upd(() => e.stick = v))));
              } else if (e.type == JkType.mode) {
                sections.add(_section(
                    '说明',
                    const Text('点一下在「触控板」（手指移动鼠标指针）和「触屏」（点哪里就点哪里）之间切换。',
                        style: TextStyle(color: Colors.white70))));
              } else if (e.type == JkType.keyboard) {
                sections.add(_section(
                    '说明',
                    const Text('点一下打开手机输入法，逐字输入到电脑。',
                        style: TextStyle(color: Colors.white70))));
              }

              sections.add(_section(
                  '大小',
                  _levelRow(10, e.size - 1, (i) => '${i + 1}',
                      (i) => upd(() => e.size = i + 1))));
              sections.add(_section(
                  '不透明度 %',
                  _levelRow(10, (e.opacity * 10).round() - 1,
                      (i) => '${(i + 1) * 10}',
                      (i) => upd(() => e.opacity = (i + 1) / 10))));

              if (iconCapable) {
                sections.add(_section(
                    '图标',
                    Row(children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B3036),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: e.icon == 'none' || shownIcon == null
                            ? const Text('无',
                                style: TextStyle(color: Colors.white54))
                            : jkIcon(shownIcon, e, 30, Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          e.icon.isEmpty
                              ? '自动（${autoIcon == null ? '无' : jkIconName(autoIcon)}）'
                              : e.icon == 'none'
                                  ? '不显示图标'
                                  : jkIconName(e.icon),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: () async {
                          final v = await _pickIcon(ctx, e);
                          if (v != null) upd(() => e.icon = v);
                        },
                        child: const Text('更换图标'),
                      ),
                    ])));
                sections.add(_section(
                    '显示方式',
                    _chips<int>([
                      for (var i = 0; i < 3; i++) (i, kJkIconModeNames[i])
                    ], e.iconMode, (v) => upd(() => e.iconMode = v))));
                if (e.iconMode == kJkIconWithText && e.h < 40) {
                  sections.add(const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('按键较小时只显示图标；大小调到 5 以上会同时显示文字。',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ));
                }
              }

              sections.add(_section(
                  '底板颜色（文字键、方向键、滚轮、滑动条、摇杆）',
                  Wrap(spacing: 10, runSpacing: 8, children: [
                    for (var i = 0; i < kJkColors.length; i++)
                      GestureDetector(
                        onTap: () => upd(() => e.color = i),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: kJkColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: e.color == i
                                    ? const Color(0xFFFFC56D)
                                    : Colors.white30,
                                width: e.color == i ? 3 : 1),
                          ),
                        ),
                      ),
                  ])));
              if (e.type == JkType.key ||
                  e.type == JkType.mouse ||
                  e.type == JkType.mode ||
                  e.type == JkType.keyboard) {
                sections.add(_section(
                    '形状',
                    _chips<int>([
                      for (var i = 0; i < 4; i++) (i, kJkShapeNames[i])
                    ], e.shape, (v) => upd(() => e.shape = v))));
              }

              sections.add(_section(
                  '名称',
                  TextField(
                    controller: nameCtl,
                    maxLength: 12,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '留空 = 自动（$auto）',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: '清空',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          nameCtl.clear();
                          upd(() => e.label = '');
                        },
                      ),
                    ),
                    onChanged: (v) => upd(() => e.label = v.trim()),
                  )));

              final adv = <Widget>[];
              if (e.type == JkType.key || e.type == JkType.mouse) {
                adv.add(_section(
                    '触发方式',
                    _chips<JkTrigger>(const [
                      (JkTrigger.tap, '点按'),
                      (JkTrigger.hold, '按住'),
                      (JkTrigger.toggle, '切换（按一下锁定）'),
                    ], e.trigger, (v) => upd(() => e.trigger = v))));
              }
              if (e.type == JkType.key && e.trigger == JkTrigger.hold) {
                adv.add(SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('按住时连发'),
                  value: e.repeat,
                  onChanged: (v) => upd(() => e.repeat = v),
                ));
              }
              adv.add(SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('浮在画面上'),
                subtitle: const Text('关闭后只在按键面板「我的」里显示'),
                value: e.float,
                onChanged: (v) => upd(() => e.float = v),
              ));
              sections.add(Theme(
                data: Theme.of(ctx)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: const Text('高级',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  children: adv,
                ),
              ));

              final preview = Opacity(
                opacity: 1,
                child: SizedBox(
                  width: 96,
                  height: 64,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF59636E),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: _face(e, lit: false, opacity: e.opacity),
                    ),
                  ),
                ),
              );

              return ConstrainedBox(
                constraints:
                    BoxConstraints(maxHeight: mq.size.height * 0.94),
                child: Padding(
                  padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                      child: Row(children: [
                        Expanded(
                          child: Text(isNew ? '添加按键' : '编辑按键',
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold)),
                        ),
                        preview,
                      ]),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        children: sections,
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 12, 8),
                      child: Row(children: [
                        if (!isNew)
                          TextButton.icon(
                            onPressed: () {
                              result = 2;
                              Navigator.pop(ctx);
                            },
                            icon: const Icon(Icons.delete_outline,
                                color: Color(0xFFFF8A80)),
                            label: const Text('删除',
                                style: TextStyle(color: Color(0xFFFF8A80))),
                          ),
                        const Spacer(),
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('取消')),
                        const SizedBox(width: 6),
                        FilledButton(
                            onPressed: () {
                              result = 1;
                              Navigator.pop(ctx);
                            },
                            child: const Text('保存')),
                      ]),
                    ),
                  ]),
                ),
              );
            }),
          ),
        ));

    if (!mounted) return;
    if (result == 1) {
      e.label = nameCtl.text.trim();
      e.normalize();
      if (oldRect != null) {
        // Keep the key centred where it was when its size changes.
        _at(e, oldRect.center.dx / math.max(1, _size.width),
            oldRect.center.dy / math.max(1, _size.height), _size);
      }
      _set(() {
        if (isNew) {
          if (_keys.length < kJkMaxKeys) _keys.add(e);
          if (_editing) _selected = e.id;
        } else {
          k.assign(e);
        }
      });
      _save();
    } else if (result == 2) {
      _release(k.id);
      _set(() {
        _keys.removeWhere((x) => x.id == k.id);
        if (_selected == k.id) _selected = null;
      });
      _save();
    }
  }

  /// Tabbed picker over every key. Returns the chosen code ('' = none when
  /// [allowNone]), or null when cancelled. Keys in [taken] are already in the
  /// combination and can't be picked again.
  Future<String?> _pickKey(BuildContext ctx,
      {required String title,
      required String current,
      bool allowNone = false,
      Set<String> taken = const {}}) {
    final mac = _isMac;
    return showModalBottomSheet<String>(
      context: ctx,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF1F2328),
      builder: (sctx) {
        final h = MediaQuery.of(sctx).size.height;
        return Theme(
          data: _jkDarkTheme(sctx),
          child: DefaultTabController(
            length: kJkKeyGroups.length,
            child: SizedBox(
              height: math.min(h * 0.9, 460),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                  child: Row(children: [
                    Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold))),
                    if (allowNone)
                      TextButton(
                          onPressed: () => Navigator.pop(sctx, ''),
                          child: const Text('不要主键')),
                    TextButton(
                        onPressed: () => Navigator.pop(sctx),
                        child: const Text('取消')),
                  ]),
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [for (final g in kJkKeyGroups) Tab(text: g.$1)],
                ),
                Expanded(
                  child: TabBarView(children: [
                    for (final g in kJkKeyGroups)
                      SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final k in g.$2)
                            ChoiceChip(
                              label: Text(jkKeyName(k.key, mac)),
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              selected: k.key == current,
                              onSelected: taken.contains(k.key) &&
                                      k.key != current
                                  ? null
                                  : (_) => Navigator.pop(sctx, k.key),
                            ),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }

  /// Icon browser with search. Returns the chosen id ("" automatic,
  /// "none" no icon), or null when cancelled.
  Future<String?> _pickIcon(BuildContext ctx, JkKey e) async {
    final searchCtl = TextEditingController();
    final mac = _isMac;
    return jkWithLocalInput(() => showModalBottomSheet<String>(
          context: ctx,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: const Color(0xFF1F2328),
          builder: (sctx) => Theme(
            data: _jkDarkTheme(sctx),
            child: StatefulBuilder(builder: (sctx, setS) {
              final q = searchCtl.text.trim().toLowerCase();
              bool match(JkIconDef d) =>
                  q.isEmpty ||
                  d.name.toLowerCase().contains(q) ||
                  d.id.contains(q) ||
                  d.cat.contains(q);
              Widget tile(String id, String name, Widget icon) {
                final sel = e.icon == id;
                return GestureDetector(
                  onTap: () => Navigator.pop(sctx, id),
                  child: Container(
                    width: 72,
                    height: 70,
                    decoration: BoxDecoration(
                      color: sel ? const Color(0xFF2E6FD0) : const Color(0xFF2B3036),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(height: 30, child: Center(child: icon)),
                          const SizedBox(height: 4),
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.white)),
                        ]),
                  ),
                );
              }

              final auto = jkAutoIcon(e, mac: mac, touchMode: _touchMode);
              final body = <Widget>[];
              if (q.isEmpty) {
                body.add(Wrap(spacing: 8, runSpacing: 8, children: [
                  tile(
                      '',
                      '自动',
                      auto == null
                          ? const Icon(Icons.auto_awesome, size: 26)
                          : jkIcon(auto, e, 26, Colors.white)),
                  tile('none', '不显示',
                      const Icon(Icons.block, size: 26, color: Colors.white54)),
                  if (e.type == JkType.key && e.key.isNotEmpty)
                    tile('cap', '按键名', jkIcon('cap', e, 26, Colors.white)),
                ]));
              }
              for (final cat in kJkIconCats) {
                final defs =
                    kJkIcons.where((d) => d.cat == cat && match(d)).toList();
                if (defs.isEmpty) continue;
                body.add(Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Text(cat,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                ));
                body.add(Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final d in defs)
                    tile(d.id, d.name, jkIcon(d.id, e, 26, Colors.white)),
                ]));
              }
              if (body.isEmpty) {
                body.add(const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('没有找到图标'))));
              }
              final mq = MediaQuery.of(sctx);
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: mq.size.height * 0.9),
                child: Padding(
                  padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(children: [
                        const Text('选择图标',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: searchCtl,
                            decoration: const InputDecoration(
                              isDense: true,
                              prefixIcon: Icon(Icons.search),
                              hintText: '搜索：复制、鼠标、音量…',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setS(() {}),
                          ),
                        ),
                        IconButton(
                            onPressed: () => Navigator.pop(sctx),
                            icon: const Icon(Icons.close)),
                      ]),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        children: body,
                      ),
                    ),
                  ]),
                ),
              );
            }),
          ),
        ));
  }

  // ---------------------------------------------------------------- bulk

  Future<void> _bulkStyle() async {
    if (_keys.isEmpty) return;
    int common(Iterable<int> v) {
      final m = <int, int>{};
      for (final x in v) {
        m[x] = (m[x] ?? 0) + 1;
      }
      return m.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => Theme(
        data: _jkDarkTheme(ctx),
        child: StatefulBuilder(builder: (ctx, setD) {
          final size = common(_keys.map((e) => e.size));
          final op = common(_keys.map((e) => (e.opacity * 10).round()));
          return AlertDialog(
            backgroundColor: const Color(0xFF1F2328),
            title: const Text('整体大小与透明度'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('所有按键的大小', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                _levelRow(10, size - 1, (i) => '${i + 1}', (i) {
                  _set(() {
                    for (final k in _keys) {
                      _resizeKeep(k, () => k.size = i + 1);
                    }
                  });
                  _save();
                  setD(() {});
                }),
                const SizedBox(height: 14),
                const Text('所有按键的不透明度 %',
                    style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                _levelRow(10, op - 1, (i) => '${(i + 1) * 10}', (i) {
                  _set(() {
                    for (final k in _keys) {
                      k.opacity = (i + 1) / 10;
                    }
                  });
                  _save();
                  setD(() {});
                }),
                const SizedBox(height: 10),
                const Text('只改这台电脑当前方向（横屏或竖屏）的按键。',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('完成')),
            ],
          );
        }),
      ),
    );
  }

  Future<void> _resetDefaults() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('恢复这台电脑当前方向的默认按键布局？你自己加的按键会被删除。'),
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
    if (ok != true || !mounted) return;
    _releaseAll();
    _set(() {
      _keys = _defaults(_orient == 'landscape', _size);
      _selected = null;
    });
    _save();
  }

  // ---------------------------------------------------------------- schemes

  List<_JkScheme> _loadSchemes() {
    try {
      final s = bind.mainGetLocalOption(key: _kJkSchemesKey);
      if (s.isEmpty) return [];
      return (jsonDecode(s) as List)
          .map(_JkScheme.fromJson)
          .whereType<_JkScheme>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  void _storeSchemes(List<_JkScheme> list) {
    bind.mainSetLocalOption(
        key: _kJkSchemesKey,
        value: jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  void _putScheme(_JkScheme s) {
    final list = _loadSchemes();
    final i = list.indexWhere((x) => x.name == s.name);
    if (i >= 0) {
      list[i] = s;
    } else {
      list.add(s);
    }
    _storeSchemes(list);
  }

  List<JkKey> _currentFor(bool landscape) {
    final orient = landscape ? 'landscape' : 'portrait';
    if (orient == _orient) return _keys.map((e) => e.copy()).toList();
    return _loadList(_layoutKeyFor(orient)) ??
        _defaults(landscape, _sizeFor(landscape));
  }

  _JkScheme _capture(String name) => _JkScheme(name, _isMac ? 'mac' : 'win',
      _currentFor(true), _currentFor(false));

  void _applyScheme(_JkScheme s) {
    List<JkKey> fresh(List<JkKey> l) =>
        l.map((e) => e.copy()..id = _newId()).toList();
    _releaseAll();
    if (s.land.isNotEmpty) {
      bind.mainSetLocalOption(
          key: _layoutKeyFor('landscape'),
          value: jsonEncode(fresh(s.land).map((e) => e.toJson()).toList()));
    }
    if (s.port.isNotEmpty) {
      bind.mainSetLocalOption(
          key: _layoutKeyFor('portrait'),
          value: jsonEncode(fresh(s.port).map((e) => e.toJson()).toList()));
    }
    _set(() {
      _loadedFor = null;
      _selected = null;
    });
  }

  static String _export(_JkScheme s) {
    final raw = utf8.encode(jsonEncode(s.toJson()));
    return _kJkShare + base64Url.encode(zlib.encode(raw)).replaceAll('=', '');
  }

  static _JkScheme? _parse(String? text) {
    if (text == null) return null;
    text = text.trim();
    try {
      final at = text.indexOf(_kJkShare);
      if (at >= 0) {
        final m = RegExp(r'^[A-Za-z0-9_-]+')
            .firstMatch(text.substring(at + _kJkShare.length));
        if (m == null) return null;
        var b = m.group(0)!;
        if (b.length > 96 * 1024) return null;
        while (b.length % 4 != 0) {
          b += '=';
        }
        final out = zlib.decode(base64Url.decode(b));
        if (out.length > 512 * 1024) return null;
        return _JkScheme.fromJson(jsonDecode(utf8.decode(out)));
      }
      if (text.startsWith('{') && text.length < 512 * 1024) {
        return _JkScheme.fromJson(jsonDecode(text));
      }
    } catch (_) {}
    return null;
  }

  /// Built-in starting points, both orientations.
  List<_JkScheme> _templates() {
    final mac = _isMac;
    final plat = mac ? 'mac' : 'win';
    List<JkKey> both(bool land, void Function(List<JkKey>, Size, bool) f) {
      final l = <JkKey>[];
      f(l, _sizeFor(land), land);
      return l;
    }

    final office = _JkScheme('默认（办公）', plat,
        _defaults(true, _sizeFor(true)), _defaults(false, _sizeFor(false)));

    void edit(List<JkKey> keys, Size s, bool land) {
      void add(JkKey k, double cx, double cy) => keys.add(_at(k, cx, cy, s));
      add(_kSpecial(JkType.mode, size: 5), land ? .05 : .08, land ? .20 : .62);
      const names = [
        ['复制', '粘贴', '剪切'],
        ['撤销', '全选', '保存']
      ];
      const codes = [
        ['VK_C', 'VK_V', 'VK_X'],
        ['VK_Z', 'VK_A', 'VK_S']
      ];
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 3; c++) {
          add(
              _kKey(names[r][c], codes[r][c], false,
                  ctrl: !mac, meta: mac, size: 5),
              land ? .05 + r * .085 : .10 + c * .16,
              land ? .36 + c * .15 : .74 + r * .08);
        }
      }
      add(_kKey('', 'VK_BACK', true, size: 5), land ? .95 : .90,
          land ? .40 : .74);
      add(_kKey('', 'VK_RETURN', false, size: 5), land ? .95 : .90,
          land ? .55 : .82);
      add(_kSpecial(JkType.wheel, size: 5), land ? .95 : .74, .78);
      add(_kKey('', 'VK_LEFT', true, size: 5), land ? .83 : .58,
          land ? .88 : .92);
      add(_kKey('', 'VK_RIGHT', true, size: 5), land ? .89 : .74,
          land ? .88 : .92);
    }

    void game(List<JkKey> keys, Size s, bool land) {
      void add(JkKey k, double cx, double cy) => keys.add(_at(k, cx, cy, s));
      add(
          _kSpecial(JkType.joystick, size: 8)
            ..stick = 1
            ..opacity = 0.6,
          land ? .13 : .22,
          land ? .70 : .82);
      add(_kMouse(MouseButtons.left, size: 6), land ? .80 : .66,
          land ? .80 : .86);
      add(_kMouse(MouseButtons.right, size: 6), land ? .91 : .84,
          land ? .66 : .76);
      add(_kKey('', 'VK_SPACE', true, size: 6), land ? .91 : .84,
          land ? .86 : .90);
      add(_kKey('', '', true, shift: true, size: 5), land ? .80 : .66,
          land ? .64 : .74);
      add(_kKey('', 'VK_E', false, size: 5), land ? .70 : .50,
          land ? .86 : .90);
      add(_kKey('', 'VK_R', false, size: 5), land ? .70 : .50,
          land ? .72 : .80);
      add(_kKey('', 'VK_ESCAPE', false, size: 5), land ? .05 : .08,
          land ? .12 : .60);
    }

    void minimal(List<JkKey> keys, Size s, bool land) {
      void add(JkKey k, double cx, double cy) => keys.add(_at(k, cx, cy, s));
      add(_kMouse(MouseButtons.left, size: 6), land ? .84 : .70,
          land ? .82 : .88);
      add(_kMouse(MouseButtons.right, size: 6), land ? .95 : .88,
          land ? .82 : .88);
      add(_kSpecial(JkType.wheel, size: 6), land ? .95 : .88,
          land ? .58 : .76);
    }

    return [
      office,
      _JkScheme('文字编辑', plat, both(true, edit), both(false, edit)),
      _JkScheme('游戏（WASD）', plat, both(true, game), both(false, game)),
      _JkScheme('极简（鼠标+滚轮）', plat, both(true, minimal), both(false, minimal)),
    ];
  }

  Future<String?> _askText(String title,
      {String initial = '', String hint = '', int maxLength = 24, int lines = 1}) {
    final ctl = TextEditingController(text: initial);
    return jkWithLocalInput(() => showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: TextField(
              controller: ctl,
              autofocus: true,
              maxLength: maxLength,
              minLines: lines,
              maxLines: lines,
              decoration: InputDecoration(hintText: hint),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('取消')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
                  child: const Text('确定')),
            ],
          ),
        ));
  }

  Future<void> _schemes() async {
    _save();
    final saved = _loadSchemes();
    final templates = _templates();
    final pick = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('按键方案'),
        children: [
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const ListTile(
                  leading: Icon(Icons.save_outlined),
                  title: Text('保存当前布局为新方案…'))),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -2),
              child: const ListTile(
                  leading: Icon(Icons.download_outlined),
                  title: Text('从剪贴板导入方案'))),
          if (saved.isNotEmpty)
            const Padding(
                padding: EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Text('我的方案', style: TextStyle(fontSize: 12))),
          for (var i = 0; i < saved.length; i++)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, i),
                child: ListTile(
                    leading: const Icon(Icons.folder_special_outlined),
                    title: Text(saved[i].name))),
          const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Text('内置模板', style: TextStyle(fontSize: 12))),
          for (var i = 0; i < templates.length; i++)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 1000 + i),
                child: ListTile(
                    leading: const Icon(Icons.auto_awesome_mosaic_outlined),
                    title: Text(templates[i].name))),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    if (pick == -1) {
      final name = await _askText('保存为方案',
          hint: '方案名称，例如：Mac 剪辑');
      if (name == null || !mounted) return;
      final n = name.isEmpty ? '方案 ${saved.length + 1}' : name;
      _putScheme(_capture(n));
      showToast('已保存方案「$n」（含横屏和竖屏）');
    } else if (pick == -2) {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      var s = _parse(data?.text);
      if (s == null) {
        final text = await _askText('导入方案',
            hint: '粘贴以 $_kJkShare 开头的方案码', maxLength: 100000, lines: 4);
        if (text == null || !mounted) return;
        s = _parse(text);
      }
      if (s == null) {
        showToast('方案码无效或已损坏');
        return;
      }
      if (saved.any((x) => x.name == s!.name)) s.name = '${s.name}（导入）';
      _putScheme(s);
      await _confirmApply(s, imported: true);
    } else if (pick >= 1000) {
      await _confirmApply(templates[pick - 1000]);
    } else {
      await _schemeActions(saved[pick]);
    }
  }

  Future<void> _confirmApply(_JkScheme s, {bool imported = false}) async {
    final mac = _isMac;
    final other = s.platform.isNotEmpty && s.platform != (mac ? 'mac' : 'win');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(imported ? '已导入「${s.name}」' : '加载方案「${s.name}」？'),
        content: Text('这台电脑的横屏和竖屏按键布局都会被替换。'
            '${other ? '\n\n注意：这个方案是为 ${s.platform == 'mac' ? 'Mac' : 'Windows'} 做的，组合键可能需要调整。' : ''}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(imported ? '稍后' : '取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('加载')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _applyScheme(s);
    showToast('已加载「${s.name}」');
  }

  Future<void> _schemeActions(_JkScheme s) async {
    final a = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(s.name),
        children: [
          for (final (i, t) in const [
            (0, '加载到这台电脑'),
            (1, '分享 / 复制方案码'),
            (2, '用当前布局覆盖此方案'),
            (3, '重命名'),
            (4, '删除'),
          ])
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, i), child: Text(t)),
        ],
      ),
    );
    if (a == null || !mounted) return;
    switch (a) {
      case 0:
        await _confirmApply(s);
        break;
      case 1:
        final code = _export(s);
        await Clipboard.setData(ClipboardData(text: code));
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('方案码已复制'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('发给别人后，对方在 编辑按键 → 方案 → 从剪贴板导入 即可使用。'),
                  const SizedBox(height: 8),
                  SelectableText(code,
                      style: const TextStyle(fontSize: 11)),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('好')),
            ],
          ),
        );
        break;
      case 2:
        _putScheme(_capture(s.name));
        showToast('已更新「${s.name}」');
        break;
      case 3:
        final name = await _askText('重命名方案', initial: s.name);
        if (name == null || name.isEmpty) return;
        final list = _loadSchemes();
        for (final x in list) {
          if (x.name == s.name) x.name = name;
        }
        _storeSchemes(list);
        break;
      case 4:
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('删除方案「${s.name}」？'),
            content: const Text('只删除保存的方案，不影响正在使用的按键。'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('取消')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('删除')),
            ],
          ),
        );
        if (ok == true) {
          _storeSchemes(_loadSchemes()..removeWhere((x) => x.name == s.name));
        }
        break;
    }
  }
}
