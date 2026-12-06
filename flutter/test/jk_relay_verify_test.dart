// Network check of relay verification (skipped unless JK_RELAY is set).
//   JK_RELAY=host:relayPort [JK_RELAY_KEY=key] [JK_ID_PORT=idServerPort]
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common/jk_relay.dart';

void main() {
  final env = Platform.environment;
  final target = env['JK_RELAY'];
  test('relay verify', () async {
    final i = target!.lastIndexOf(':');
    final host = target.substring(0, i);
    final port = int.parse(target.substring(i + 1));
    final key = env['JK_RELAY_KEY'] ?? kJkDefaultKey;
    JkRelay r(int p, String k) =>
        JkRelay(id: 't', name: 't', host: host, port: p, key: k);
    final good = await JkRelayManager.verifyRelay(r(port, key));
    final bad = await JkRelayManager.verifyRelay(r(port, 'wrong-key'));
    final down = await JkRelayManager.verifyRelay(JkRelay(
        id: 'd', name: 'd', host: '127.0.0.1', port: 1, key: 'x'));
    print('good=${good.state}/${good.ms} bad=${bad.state} down=${down.state}');
    expect(good.state, 'ok');
    expect(good.fixedPort, isNull);
    expect(bad.state, 'key');
    expect(down.state, 'down');
    final idPort = env['JK_ID_PORT'];
    if (idPort != null) {
      // The ID server's port is told apart and corrected to the relay's.
      final wrong = await JkRelayManager.verifyRelay(r(int.parse(idPort), key));
      print('idPort=${wrong.state} fixed=${wrong.fixedPort} "${wrong.label}"');
      expect(wrong.state, 'ok');
      expect(wrong.fixedPort, port);
    }
  }, skip: target == null, timeout: const Timeout(Duration(seconds: 40)));
}
