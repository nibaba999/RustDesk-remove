// Network check of the relay key login (skipped unless JK_RELAY is set,
// e.g. JK_RELAY=host:21117).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common/jk_relay.dart';

void main() {
  final target = Platform.environment['JK_RELAY'];
  test('relay verify', () async {
    final i = target!.lastIndexOf(':');
    JkRelay r(String key) => JkRelay(
        id: 't',
        name: 't',
        host: target.substring(0, i),
        port: int.parse(target.substring(i + 1)),
        key: key);
    final good = await JkRelayManager.verifyRelay(r(kJkDefaultKey));
    final bad = await JkRelayManager.verifyRelay(r('wrong-key'));
    final down = await JkRelayManager.verifyRelay(JkRelay(
        id: 'd', name: 'd', host: '127.0.0.1', port: 1, key: 'x'));
    print('good=${good.state}/${good.ms} bad=${bad.state} down=${down.state}');
    expect(good.state, 'ok');
    expect(bad.state, 'key');
    expect(down.state, 'down');
  }, skip: target == null, timeout: const Timeout(Duration(seconds: 20)));
}
