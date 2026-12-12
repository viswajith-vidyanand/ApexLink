import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';

void main() {
  group('digitalSteering', () {
    test('left and right holds produce full-lock directions', () {
      expect(digitalSteering(leftPressed: true, rightPressed: false), -1.0);
      expect(digitalSteering(leftPressed: false, rightPressed: true), 1.0);
    });

    test('release or opposing buttons return to center', () {
      expect(digitalSteering(leftPressed: false, rightPressed: false), 0.0);
      expect(digitalSteering(leftPressed: true, rightPressed: true), 0.0);
    });
  });

  group('gyroSteering', () {
    test('maps the configured angle to analog steering', () {
      expect(gyroSteering(22.5, fullLockDegrees: 45), 0.5);
      expect(gyroSteering(-22.5, fullLockDegrees: 45), -0.5);
    });

    test('clamps full lock and applies a center dead zone', () {
      expect(gyroSteering(90, fullLockDegrees: 45), 1.0);
      expect(gyroSteering(-90, fullLockDegrees: 45), -1.0);
      expect(gyroSteering(0.25, fullLockDegrees: 45), 0.0);
    });

    test('rejects invalid configuration and non-finite input', () {
      expect(() => gyroSteering(10, fullLockDegrees: 0), throwsArgumentError);
      expect(gyroSteering(double.nan), 0.0);
    });
  });

  group('pedalTravel', () {
    test('maps top to full and bottom to released', () {
      expect(pedalTravel(0, height: 200), 1.0);
      expect(pedalTravel(100, height: 200), 0.5);
      expect(pedalTravel(200, height: 200), 0.0);
    });

    test('clamps drag positions outside the pedal', () {
      expect(pedalTravel(-20, height: 200), 1.0);
      expect(pedalTravel(220, height: 200), 0.0);
    });

    test('rejects invalid geometry and non-finite input', () {
      expect(() => pedalTravel(10, height: 0), throwsArgumentError);
      expect(pedalTravel(double.nan, height: 200), 0.0);
    });
  });

  group('applySteeringResponse', () {
    test('returns exact zero inside deadzone and boosts small inputs', () {
      expect(applySteeringResponse(0.0), 0.0);
      expect(applySteeringResponse(double.nan), 0.0);
      final boosted = applySteeringResponse(0.1);
      expect(boosted, greaterThan(0.25));
      expect(boosted, lessThan(0.6));
    });

    test('preserves negative symmetry and clamps at unit bounds', () {
      final pos = applySteeringResponse(0.25, sensitivity: 1.45, antiDeadzone: 0.14);
      final neg = applySteeringResponse(-0.25, sensitivity: 1.45, antiDeadzone: 0.14);
      expect(neg, closeTo(-pos, 1e-9));
      expect(applySteeringResponse(2.0), 1.0);
      expect(applySteeringResponse(-2.0), -1.0);
    });
  });
}
