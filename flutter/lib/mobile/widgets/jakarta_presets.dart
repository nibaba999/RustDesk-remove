// Jakarta: ready-made Windows / macOS shortcuts with icon and description,
// added as on-screen keys with one tap.

part of 'jakarta_keys.dart';

class JkPreset {
  final String name;
  final String desc;
  final String icon;

  /// Keys in press order; the last one is the main key.
  final List<String> codes;

  /// Sent on its own (Win key alone opens Start) instead of arming.
  final bool alone;

  const JkPreset(this.name, this.icon, this.codes, this.desc,
      {this.alone = false});

  JkKey toKey(String id) {
    final k = JkKey(
      id: id,
      key: codes.last,
      label: name.length > 12 ? name.substring(0, 12) : name,
      icon: icon,
      size: 5,
      trigger: alone ? JkTrigger.hold : JkTrigger.tap,
    );
    k.auxAll = codes.sublist(0, codes.length - 1);
    return k;
  }

  /// "⌃ + ←" / "Ctrl + ←"
  String combo(bool mac) =>
      codes.map((c) => jkKeyName(c, mac, short: true)).join(' + ');
}

const _C = 'VK_CONTROL', _S = 'VK_SHIFT', _A = 'VK_MENU', _M = 'Meta';

const List<(String, List<JkPreset>)> kJkMacPresets = [
  ('桌面与系统', [
    JkPreset('左边桌面', 'left', [_C, 'VK_LEFT'], '切换到左边的桌面（调度中心里的空间）'),
    JkPreset('右边桌面', 'right', [_C, 'VK_RIGHT'], '切换到右边的桌面'),
    JkPreset('调度中心', 'apps', [_C, 'VK_UP'], '显示所有窗口和桌面'),
    JkPreset('应用窗口', 'more', [_C, 'VK_DOWN'], '显示当前应用的所有窗口'),
    JkPreset('显示桌面', 'desktop', ['VK_F11'], '推开所有窗口，露出桌面'),
    JkPreset('聚焦搜索', 'search', [_M, 'VK_SPACE'], 'Spotlight 搜索应用和文件'),
    JkPreset('切换应用', 'switch', [_M, 'VK_TAB'], '在打开的应用之间切换'),
    JkPreset('切换输入法', 'keyboard', [_C, 'VK_SPACE'], '切换中英文输入法'),
    JkPreset('强制退出', 'activity', [_A, _M, 'VK_ESCAPE'], '打开「强制退出应用」窗口'),
    JkPreset('锁屏', 'lock', [_C, _M, 'VK_Q'], '立即锁定屏幕'),
  ]),
  ('窗口与应用', [
    JkPreset('关闭窗口', 'close', [_M, 'VK_W'], '关闭当前窗口或标签页'),
    JkPreset('退出应用', 'power', [_M, 'VK_Q'], '完全退出当前应用'),
    JkPreset('隐藏应用', 'minimize', [_M, 'VK_H'], '隐藏当前应用的所有窗口'),
    JkPreset('最小化', 'minimize', [_M, 'VK_M'], '把当前窗口收进程序坞'),
    JkPreset('全屏', 'fullscreen', [_C, _M, 'VK_F'], '进入或退出全屏'),
    JkPreset('新建', 'plus', [_M, 'VK_N'], '新建窗口或文档'),
    JkPreset('偏好设置', 'settings', [_M, 'VK_COMMA'], '打开当前应用的设置'),
  ]),
  ('编辑', [
    JkPreset('复制', 'copy', [_M, 'VK_C'], '复制选中内容'),
    JkPreset('粘贴', 'paste', [_M, 'VK_V'], '粘贴'),
    JkPreset('剪切', 'cut', [_M, 'VK_X'], '剪切选中内容'),
    JkPreset('撤销', 'undo', [_M, 'VK_Z'], '撤销上一步'),
    JkPreset('重做', 'redo', [_S, _M, 'VK_Z'], '恢复撤销的操作'),
    JkPreset('全选', 'select_all', [_M, 'VK_A'], '选中全部内容'),
    JkPreset('保存', 'save', [_M, 'VK_S'], '保存当前文件'),
    JkPreset('查找', 'search', [_M, 'VK_F'], '在当前页面或文档里查找'),
    JkPreset('纯文本粘贴', 'paste', [_A, _S, _M, 'VK_V'], '粘贴时去掉格式'),
    JkPreset('行首', 'home', [_M, 'VK_LEFT'], '光标移到行首'),
    JkPreset('行尾', 'end', [_M, 'VK_RIGHT'], '光标移到行尾'),
    JkPreset('文首', 'page_up', [_M, 'VK_UP'], '光标移到文档开头'),
    JkPreset('文末', 'page_down', [_M, 'VK_DOWN'], '光标移到文档末尾'),
    JkPreset('按词左移', 'left', [_A, 'VK_LEFT'], '光标向左跳一个词'),
    JkPreset('按词右移', 'right', [_A, 'VK_RIGHT'], '光标向右跳一个词'),
    JkPreset('删到行首', 'backspace', [_M, 'VK_BACK'], '删除光标前的整行文字'),
  ]),
  ('截图', [
    JkPreset('全屏截图', 'screenshot', [_S, _M, 'VK_3'], '截取整个屏幕，存到桌面'),
    JkPreset('区域截图', 'screenshot', [_S, _M, 'VK_4'], '拖动选择区域截图'),
    JkPreset('截图工具', 'camera', [_S, _M, 'VK_5'], '打开截图和录屏工具栏'),
    JkPreset('截图到剪贴板', 'screenshot', [_C, _S, _M, 'VK_4'], '区域截图，直接放进剪贴板'),
  ]),
  ('浏览器与访达', [
    JkPreset('刷新', 'refresh', [_M, 'VK_R'], '重新加载网页'),
    JkPreset('地址栏', 'link', [_M, 'VK_L'], '选中地址栏'),
    JkPreset('新标签', 'plus', [_M, 'VK_T'], '打开新标签页'),
    JkPreset('重开标签', 'undo', [_S, _M, 'VK_T'], '重新打开刚关闭的标签页'),
    JkPreset('下个标签', 'next', [_C, 'VK_TAB'], '切到右边的标签页'),
    JkPreset('上个标签', 'prev', [_C, _S, 'VK_TAB'], '切到左边的标签页'),
    JkPreset('后退', 'rewind', [_M, 'VK_LBRACKET'], '返回上一页'),
    JkPreset('前进', 'forward', [_M, 'VK_RBRACKET'], '前进到下一页'),
    JkPreset('放大', 'zoom_in', [_M, 'VK_PLUS'], '放大页面'),
    JkPreset('缩小', 'zoom_out', [_M, 'VK_MINUS'], '缩小页面'),
    JkPreset('移到废纸篓', 'delete', [_M, 'VK_BACK'], '访达里删除选中的文件'),
    JkPreset('新建文件夹', 'folder', [_S, _M, 'VK_N'], '访达里新建文件夹'),
  ]),
];

const List<(String, List<JkPreset>)> kJkWinPresets = [
  ('桌面与系统', [
    JkPreset('显示桌面', 'desktop', [_M, 'VK_D'], '最小化所有窗口，显示桌面'),
    JkPreset('任务视图', 'apps', [_M, 'VK_TAB'], '显示所有窗口和虚拟桌面'),
    JkPreset('切换窗口', 'switch', [_A, 'VK_TAB'], '在打开的窗口之间切换'),
    JkPreset('左边桌面', 'left', [_M, _C, 'VK_LEFT'], '切换到左边的虚拟桌面'),
    JkPreset('右边桌面', 'right', [_M, _C, 'VK_RIGHT'], '切换到右边的虚拟桌面'),
    JkPreset('新建桌面', 'plus', [_M, _C, 'VK_D'], '新建一个虚拟桌面'),
    JkPreset('关闭桌面', 'close', [_M, _C, 'VK_F4'], '关闭当前虚拟桌面'),
    JkPreset('开始菜单', 'win', [_M], '打开开始菜单', alone: true),
    JkPreset('搜索', 'search', [_M, 'VK_S'], '打开 Windows 搜索'),
    JkPreset('文件管理器', 'folder', [_M, 'VK_E'], '打开文件资源管理器'),
    JkPreset('运行', 'run', [_M, 'VK_R'], '打开「运行」对话框'),
    JkPreset('设置', 'settings', [_M, 'VK_I'], '打开 Windows 设置'),
    JkPreset('任务管理器', 'activity', [_C, _S, 'VK_ESCAPE'], '直接打开任务管理器'),
    JkPreset('锁屏', 'lock', [_M, 'VK_L'], '立即锁定电脑'),
    JkPreset('剪贴板历史', 'paste', [_M, 'VK_V'], '查看复制过的内容'),
    JkPreset('切换输入法', 'keyboard', [_M, 'VK_SPACE'], '切换输入法'),
  ]),
  ('窗口', [
    JkPreset('关闭窗口', 'close', [_A, 'VK_F4'], '关闭当前窗口'),
    JkPreset('最大化', 'maximize', [_M, 'VK_UP'], '最大化当前窗口'),
    JkPreset('最小化', 'minimize', [_M, 'VK_DOWN'], '还原或最小化当前窗口'),
    JkPreset('靠左半屏', 'left', [_M, 'VK_LEFT'], '窗口贴到屏幕左半边'),
    JkPreset('靠右半屏', 'right', [_M, 'VK_RIGHT'], '窗口贴到屏幕右半边'),
    JkPreset('全部最小化', 'minimize', [_M, 'VK_M'], '最小化所有窗口'),
    JkPreset('全屏', 'fullscreen', ['VK_F11'], '浏览器等进入或退出全屏'),
    JkPreset('重命名', 'edit', ['VK_F2'], '重命名选中的文件'),
  ]),
  ('编辑', [
    JkPreset('复制', 'copy', [_C, 'VK_C'], '复制选中内容'),
    JkPreset('粘贴', 'paste', [_C, 'VK_V'], '粘贴'),
    JkPreset('剪切', 'cut', [_C, 'VK_X'], '剪切选中内容'),
    JkPreset('撤销', 'undo', [_C, 'VK_Z'], '撤销上一步'),
    JkPreset('重做', 'redo', [_C, 'VK_Y'], '恢复撤销的操作'),
    JkPreset('全选', 'select_all', [_C, 'VK_A'], '选中全部内容'),
    JkPreset('保存', 'save', [_C, 'VK_S'], '保存当前文件'),
    JkPreset('查找', 'search', [_C, 'VK_F'], '在当前页面或文档里查找'),
    JkPreset('打印', 'print', [_C, 'VK_P'], '打印'),
    JkPreset('文首', 'page_up', [_C, 'VK_HOME'], '光标移到文档开头'),
    JkPreset('文末', 'page_down', [_C, 'VK_END'], '光标移到文档末尾'),
    JkPreset('按词左移', 'left', [_C, 'VK_LEFT'], '光标向左跳一个词'),
    JkPreset('按词右移', 'right', [_C, 'VK_RIGHT'], '光标向右跳一个词'),
    JkPreset('删除一个词', 'backspace', [_C, 'VK_BACK'], '删除光标前的一个词'),
  ]),
  ('截图', [
    JkPreset('截图工具', 'screenshot', [_M, _S, 'VK_S'], '拖动选择区域截图'),
    JkPreset('全屏截图', 'screenshot', [_M, 'VK_SNAPSHOT'], '截取全屏并保存到「图片」'),
    JkPreset('窗口截图', 'camera', [_A, 'VK_SNAPSHOT'], '截取当前窗口到剪贴板'),
  ]),
  ('浏览器', [
    JkPreset('刷新', 'refresh', ['VK_F5'], '重新加载网页'),
    JkPreset('强制刷新', 'refresh', [_C, 'VK_F5'], '不用缓存重新加载'),
    JkPreset('地址栏', 'link', [_C, 'VK_L'], '选中地址栏'),
    JkPreset('新标签', 'plus', [_C, 'VK_T'], '打开新标签页'),
    JkPreset('关闭标签', 'close', [_C, 'VK_W'], '关闭当前标签页'),
    JkPreset('重开标签', 'undo', [_C, _S, 'VK_T'], '重新打开刚关闭的标签页'),
    JkPreset('下个标签', 'next', [_C, 'VK_TAB'], '切到右边的标签页'),
    JkPreset('上个标签', 'prev', [_C, _S, 'VK_TAB'], '切到左边的标签页'),
    JkPreset('后退', 'rewind', [_A, 'VK_LEFT'], '返回上一页'),
    JkPreset('前进', 'forward', [_A, 'VK_RIGHT'], '前进到下一页'),
    JkPreset('放大', 'zoom_in', [_C, 'VK_PLUS'], '放大页面'),
    JkPreset('缩小', 'zoom_out', [_C, 'VK_MINUS'], '缩小页面'),
  ]),
];

extension _JkPresets on _JakartaKeysOverlayState {
  /// Shortcut library. With [onPick] the sheet returns one preset (used by
  /// the key editor); without it each "+" adds a floating key right away.
  Future<void> _openPresets(BuildContext ctx,
      {void Function(JkPreset p)? onPick}) {
    final mac = _isMac;
    var added = 0;
    return showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF1F2328),
      builder: (sctx) {
        final h = MediaQuery.of(sctx).size.height;
        return Theme(
          data: _jkDarkTheme(sctx),
          child: DefaultTabController(
            length: 2,
            initialIndex: mac ? 1 : 0,
            child: SizedBox(
              height: h * 0.9,
              child: StatefulBuilder(builder: (sctx, setSheet) {
                Widget list(List<(String, List<JkPreset>)> groups, bool isMac) =>
                    ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        for (final g in groups) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(g.$1,
                                style: const TextStyle(
                                    color: Colors.white60, fontSize: 12)),
                          ),
                          for (final p in g.$2)
                            ListTile(
                              dense: true,
                              leading: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2B3036),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: jkIcon(p.icon, p.toKey(''), 24,
                                    Colors.white),
                              ),
                              title: Row(children: [
                                Flexible(
                                    child: Text(p.name,
                                        overflow: TextOverflow.ellipsis)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Colors.white24),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(p.combo(isMac),
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFFFC56D))),
                                ),
                              ]),
                              subtitle: Text(p.desc,
                                  style:
                                      const TextStyle(color: Colors.white54)),
                              trailing: onPick != null
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.add_circle,
                                          color: Color(0xFF4C8DFF)),
                                      onPressed: () {
                                        if (_addPreset(p, added)) {
                                          added++;
                                          showToast('已添加「${p.name}」');
                                        }
                                      },
                                    ),
                              onTap: onPick == null
                                  ? null
                                  : () {
                                      Navigator.pop(sctx);
                                      onPick(p);
                                    },
                            ),
                        ],
                      ],
                    );
                return Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                            onPick != null ? '选择快捷键' : '快捷键库（点 + 添加到画面）',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      if (onPick == null)
                        TextButton(
                          onPressed: () {
                            Navigator.pop(sctx);
                            _addKey();
                          },
                          child: const Text('自定义按键'),
                        ),
                      TextButton(
                          onPressed: () => Navigator.pop(sctx),
                          child: Text(onPick != null ? '取消' : '完成')),
                    ]),
                  ),
                  const TabBar(tabs: [
                    Tab(text: 'Windows'),
                    Tab(text: 'Mac'),
                  ]),
                  Expanded(
                    child: TabBarView(children: [
                      list(kJkWinPresets, false),
                      list(kJkMacPresets, true),
                    ]),
                  ),
                ]);
              }),
            ),
          ),
        );
      },
    );
  }

  bool _addPreset(JkPreset p, int n) {
    if (_keys.length >= kJkMaxKeys) {
      showToast('最多 $kJkMaxKeys 个按键');
      return false;
    }
    final k = _at(p.toKey(_newId()), 0.3 + (n % 5) * 0.1,
        0.3 + ((n ~/ 5) % 4) * 0.12, _size);
    _set(() => _keys.add(k));
    _save();
    return true;
  }
}
