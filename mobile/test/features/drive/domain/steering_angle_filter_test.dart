import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_angle_filter.dart';

void main() {
  group('SteeringAngleFilter', () {
    test('converges to a sustained tilt', () {
      final filter = SteeringAngleFilter();
      var angle = filter.update(
        accelAngleRad: 0,
        gyroRateRadPerSec: 0,
        dtSeconds: 0.0167,
      );
      for (var i = 0; i < 120; i++) {
        angle = filter.update(
          accelAngleRad: 1.0,
          gyroRateRadPerSec: 0,
          dtSeconds: 0.0167,
        );
      }

      expect(angle, closeTo(1.0, 0.01));
    });

    test('brief pan spike barely moves the filtered angle', () {
      final filter = SteeringAngleFilter();
      for (var i = 0; i < 20; i++) {
        filter.update(
          accelAngleRad: 0,
          gyroRateRadPerSec: 0,
          dtSeconds: 0.0167,
        );
      }

      var angle = 0.0;
      for (var i = 0; i < 5; i++) {
        angle = filter.update(
          accelAngleRad: 0.8,
          gyroRateRadPerSec: 0,
          dtSeconds: 0.0167,
        );
      }
      expect(angle, lessThan(0.25));

      for (var i = 0; i < 100; i++) {
        angle = filter.update(
          accelAngleRad: 0,
          gyroRateRadPerSec: 0,
          dtSeconds: 0.0167,
        );
      }
      expect(angle, closeTo(0, 0.02));
    });

    test('tracks continuous rotation from the gyroscope', () {
      final filter = SteeringAngleFilter();
      filter.update(accelAngleRad: 0, gyroRateRadPerSec: 0, dtSeconds: 0.0167);

      const steps = 60;
      const dt = 1 / 60;
      var angle = 0.0;
      for (var i = 1; i <= steps; i++) {
        angle = filter.update(
          accelAngleRad: 0.8 * i / steps,
          // Gravity angle advances +0.8 rad/s while the device rotates
          // clockwise, i.e. gyro rate about the axis is -0.8 rad/s.
          gyroRateRadPerSec: -0.8,
          dtSeconds: dt,
        );
      }

      expect(angle, closeTo(0.8, 0.15));
    });

    test('wraps across the +pi/-pi boundary without swinging through zero', () {
      final filter = SteeringAngleFilter();
      var angle = filter.update(
        accelAngleRad: 3.0,
        gyroRateRadPerSec: 0,
        dtSeconds: 0.0167,
      );
      for (var i = 0; i < 100; i++) {
        angle = filter.update(
          accelAngleRad: -3.0,
          gyroRateRadPerSec: 0,
          dtSeconds: 0.0167,
        );
      }

      expect(angle, closeTo(-3.0, 0.1));
      expect(
        wrapAngleRadians(4.0),
        closeTo(4.0 - 2 * 3.141592653589793, 0.0001),
      );
    });
  });
}
