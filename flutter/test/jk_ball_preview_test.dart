// Renders the floating ball menu to a PNG for a visual check.
// Run: flutter test test/jk_ball_preview_test.dart --update-goldens
// (only produces the picture; skipped unless JK_PREVIEW is set).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/jakarta_keys.dart';

Future<void> _font(String family, String path) async {
  final l = FontLoader(family)
    ..addFont(Future.value(
        ByteData.sublistView(File(path).readAsBytesSync())));
  await l.load();
}

void main() {
  final out = Platform.environment['JK_PREVIEW'];
  testWidgets('ball menu preview', (t) async {
    final fonts = Platform.environment['JK_FONTS']!;
    await _font('Jk', '/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    await _font('MaterialIcons', '$fonts/MaterialIcons-Regular.otf');
    t.view.physicalSize = const Size(2400, 1080);
    t.view.devicePixelRatio = 3;
    void nop() {}
    final items = [
      JkBallItem(Icons.keyboard, '打字', nop),
      JkBallItem(Icons.dashboard_customize_outlined, '快捷键面板', nop),
      JkBallItem(Icons.visibility_off_outlined, '隐藏按键', nop),
      JkBallItem(Icons.mouse, '触控板模式', nop),
      JkBallItem(Icons.edit_outlined, '编辑按键', nop),
      JkBallItem(Icons.fit_screen, '超级屏', nop),
      JkBallItem(Icons.tv, '显示', nop),
      JkBallItem(Icons.message_outlined, '聊天', nop),
      JkBallItem(Icons.more_horiz, '更多', nop),
      JkBallItem(Icons.power_settings_new, '断开', nop),
    ];
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Jk'),
      home: Scaffold(
        body: Stack(children: [
          Container(color: const Color(0xFF3A6EA5)),
          const Positioned(
              left: 40,
              top: 30,
              child: Text('（这里是电脑画面）',
                  style: TextStyle(color: Colors.white, fontSize: 18))),
          Positioned(
              right: 44,
              top: 180 - 88,
              width: 64 * 5 + 16,
              height: 64 * 2 + 16,
              child: JkBallMenu(items: items)),
          Positioned(
            right: -20,
            top: 180 - 22,
            width: 44,
            height: 44,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2E6FD0),
                border: Border.all(color: Colors.white70, width: 1.2),
              ),
              child: const Icon(Icons.apps, color: Colors.white, size: 22),
            ),
          ),
        ]),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(out!));
  }, skip: out == null);
}
