import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/lan_discovery.dart';

void main() {
  test('discover returns bridge replies with latency', () async {
    final responder = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      LanDiscovery.discoveryPort,
    );
    addTearDown(responder.close);
    responder.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = responder.receive();
      if (datagram == null) return;
      final text = utf8.decode(datagram.data);
      if (!text.startsWith(LanDiscovery.probePayload)) return;
      responder.send(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'app': 'ApexLink',
            'v': 1,
            'name': 'TEST-RIG',
            'session': 424242,
            'game': 'sekiro',
          }),
        ),
        datagram.address,
        datagram.port,
      );
    });

    final hosts = await LanDiscovery.discover(
      timeout: const Duration(milliseconds: 700),
      broadcastAddress: InternetAddress.loopbackIPv4,
    );

    expect(hosts, hasLength(1));
    expect(hosts.single.name, 'TEST-RIG');
    expect(hosts.single.host, '127.0.0.1');
    expect(hosts.single.sessionId, 424242);
    expect(hosts.single.gameId, 'sekiro');
    expect(hosts.single.latencyMs, greaterThanOrEqualTo(0));
  });

  test('discover tolerates bridges that omit the game field', () async {
    final responder = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      LanDiscovery.discoveryPort,
    );
    addTearDown(responder.close);
    responder.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = responder.receive();
      if (datagram == null) return;
      final text = utf8.decode(datagram.data);
      if (!text.startsWith(LanDiscovery.probePayload)) return;
      responder.send(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'app': 'ApexLink',
            'v': 1,
            'name': 'OLD-RIG',
            'session': 77,
            'game': '   ',
          }),
        ),
        datagram.address,
        datagram.port,
      );
    });

    final hosts = await LanDiscovery.discover(
      timeout: const Duration(milliseconds: 700),
      broadcastAddress: InternetAddress.loopbackIPv4,
    );

    expect(hosts, hasLength(1));
    expect(hosts.single.name, 'OLD-RIG');
    expect(hosts.single.gameId, isNull);
  });
}
