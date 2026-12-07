import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';

void main() {
  group('LandscapeTiltCalculator', () {
    test('returns center at the calibrated neutral pose', () {
      final calculator = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 0, y: 0, z: 9.8),
        axis: TiltAxis.rollXZ,
      );

      expect(calculator.steeringFor(const TiltSample(x: 0, y: 0, z: 9.8)), 0);
    });

    test('maps relative landscape roll through gyro steering math', () {
      final calculator = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 0, y: 0, z: 1),
        fullLockDegrees: 45,
        axis: TiltAxis.rollXZ,
      );

      expect(
        calculator.steeringFor(const TiltSample(x: 1, y: 0, z: 1)),
        closeTo(1.0, 0.0001),
      );
      expect(
        calculator.steeringFor(const TiltSample(x: -1, y: 0, z: 1)),
        closeTo(-1.0, 0.0001),
      );
    });

    test('normalizes angle wraparound without a full-lock jump', () {
      final calculator = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 0.01, y: 0, z: -10),
        fullLockDegrees: 45,
        axis: TiltAxis.rollXZ,
      );

      final steering = calculator.steeringFor(
        const TiltSample(x: -0.01, y: 0, z: -10),
      );

      expect(steering.abs(), lessThan(0.1));
    });

    test('returns center for non-finite sensor data', () {
      final calculator = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 0, y: 0, z: 1),
      );

      expect(
        calculator.steeringFor(const TiltSample(x: double.nan, y: 0, z: 1)),
        0,
      );
    });

    test('supports upright wheelXY axis and steering inversion', () {
      final calculator = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 9.8, y: 0, z: 0),
        fullLockDegrees: 45,
        axis: TiltAxis.wheelXY,
      );
      expect(
        calculator.steeringFor(const TiltSample(x: 9.8, y: 9.8, z: 0)),
        closeTo(1.0, 0.0001),
      );

      final inverted = LandscapeTiltCalculator(
        neutral: const TiltSample(x: 9.8, y: 0, z: 0),
        fullLockDegrees: 45,
        axis: TiltAxis.wheelXY,
        invert: true,
      );
      expect(
        inverted.steeringFor(const TiltSample(x: 9.8, y: 9.8, z: 0)),
        closeTo(-1.0, 0.0001),
      );
    });
  });
}
