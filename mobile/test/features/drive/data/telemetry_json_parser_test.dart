import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/telemetry_json_parser.dart';

void main() {
  test('parses live FH6 telemetry with a real trail', () {
    final telemetry = parseDashboardTelemetry(
      '{"type":"telemetry","status":"live","timestampMs":123,'
      '"rpm":6850.0,"maxRpm":8000.0,"gear":"4","speedKph":186.2,'
      '"positionX":10.0,"positionZ":20.0,"slip":true,"handbrake":false,"fuel":0.6}',
      trailPoints: const <Offset>[Offset(0.1, 0.8), Offset(0.8, 0.2)],
    );

    expect(telemetry, isNotNull);
    expect(telemetry!.rpm, 6850);
    expect(telemetry.maxRpm, 8000);
    expect(telemetry.gear, '4');
    expect(telemetry.speedKph, closeTo(186.2, 0.001));
    expect(telemetry.isLive, isTrue);
    expect(telemetry.isDemo, isFalse);
    expect(telemetry.slip, isTrue);
    expect(telemetry.handbrake, isFalse);
    expect(telemetry.fuel, closeTo(0.6, 0.001));
    expect(telemetry.miniMap.visible, isTrue);
    expect(telemetry.miniMap.isDemo, isFalse);
  });

  test('stale status discards values instead of presenting them as live', () {
    final telemetry = parseDashboardTelemetry(
      '{"type":"telemetry","status":"stale","timestampMs":123,'
      '"rpm":6850.0,"maxRpm":8000.0,"gear":"4","speedKph":186.2,'
      '"positionX":10.0,"positionZ":20.0,"slip":true,"handbrake":true}',
      trailPoints: const <Offset>[],
    );

    expect(telemetry, isNotNull);
    expect(telemetry!.isLive, isFalse);
    expect(telemetry.isStale, isTrue);
    expect(telemetry.rpm, isNull);
    expect(telemetry.gear, isNull);
    expect(telemetry.speedKph, isNull);
    expect(telemetry.slip, isNull);
    expect(telemetry.handbrake, isNull);
    expect(telemetry.miniMap.visible, isFalse);
  });

  test('unavailable status reports no signal', () {
    final telemetry = parseDashboardTelemetry(
      '{"type":"telemetry","status":"unavailable","timestampMs":0}',
      trailPoints: const <Offset>[],
    );

    expect(telemetry, isNotNull);
    expect(telemetry!.hasSignal, isFalse);
    expect(telemetry.isLive, isFalse);
    expect(telemetry.gear, isNull);
    expect(telemetry.speedKph, isNull);
  });

  test('malformed or irrelevant messages are ignored', () {
    expect(parseDashboardTelemetry('not json', trailPoints: const []), isNull);
    expect(
      parseDashboardTelemetry(
        '{"type":"other","status":"live"}',
        trailPoints: const [],
      ),
      isNull,
    );
  });
}
