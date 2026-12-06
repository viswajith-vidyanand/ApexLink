import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';

void main() {
  test('demo telemetry is explicitly not live', () {
    final telemetry = DashboardTelemetry.demo();

    expect(telemetry.isDemo, isTrue);
    expect(telemetry.isLive, isFalse);
  });
}
