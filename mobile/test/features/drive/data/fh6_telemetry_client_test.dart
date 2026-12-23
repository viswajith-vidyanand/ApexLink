import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/fh6_telemetry_client.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';

void main() {
  test('factory listens for FH6 dashboard packets on UDP 20129', () async {
    final telemetryController =
        StreamController<DashboardTelemetry>.broadcast();
    final rumbleController =
        StreamController<({int large, int small})>.broadcast();
    final client = await TelemetryClientFactory.createClient(
      game: Game.fh6,
      telemetryController: telemetryController,
      rumbleController: rumbleController,
    );
    addTearDown(() async {
      await client.close();
      await telemetryController.close();
      await rumbleController.close();
    });

    // 20127 is PC game input. The bridge forwards phone telemetry to 20129.
    expect(client.port, 20129);
  });

  test(
    'receives UDP telemetry and builds a trail from live positions',
    () async {
      final client = await Fh6TelemetryClient.bind(port: 0);
      addTearDown(client.close);
      final socket = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(socket.close);
      final events = client.telemetry.take(2).toList();

      String message(double x) => jsonEncode(<String, Object?>{
        'type': 'telemetry',
        'status': 'live',
        'timestampMs': 1,
        'rpm': 5000,
        'maxRpm': 8000,
        'gear': '3',
        'speedKph': 100,
        'positionX': x,
        'positionZ': 0,
      });
      socket.send(
        utf8.encode(message(0)),
        InternetAddress.loopbackIPv4,
        client.port,
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      socket.send(
        utf8.encode(message(2)),
        InternetAddress.loopbackIPv4,
        client.port,
      );

      final telemetry = await events.timeout(const Duration(seconds: 2));
      expect(telemetry.length, 2);
      expect(telemetry.last.rpm, 5000);
      expect(telemetry.last.isLive, isTrue);
      expect(telemetry.last.miniMap.visible, isTrue);
      expect(telemetry.last.miniMap.isDemo, isFalse);
    },
  );

  test('receives rumble packets separately from telemetry', () async {
    final client = await Fh6TelemetryClient.bind(port: 0);
    addTearDown(client.close);
    final socket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(socket.close);
    final rumbles = client.rumble.take(2).toList();

    socket.send(
      utf8.encode('{"type":"rumble","large":200,"small":40}'),
      InternetAddress.loopbackIPv4,
      client.port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    socket.send(
      utf8.encode('{"type":"rumble","large":0,"small":0}'),
      InternetAddress.loopbackIPv4,
      client.port,
    );

    final received = await rumbles.timeout(const Duration(seconds: 5));
    expect(received[0].large, 200);
    expect(received[0].small, 40);
    expect(received[1].large, 0);
    expect(received[1].small, 0);
  });
}
