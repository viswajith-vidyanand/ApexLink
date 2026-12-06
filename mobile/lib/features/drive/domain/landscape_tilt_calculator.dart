import 'dart:math' as math;

import 'package:sim_racing_controller/features/drive/domain/control_math.dart';

final class TiltSample {
  const TiltSample({required this.x, required this.y, required this.z});

  final double x;
  final double y;
  final double z;

  bool get isFinite => x.isFinite && y.isFinite && z.isFinite;
}

/// Converts gravity-relative roll into a stable steering angle without
/// integrating gyroscope velocity. Axis direction is verified per device.
final class LandscapeTiltCalculator {
  const LandscapeTiltCalculator({
    required this.neutral,
    this.fullLockDegrees = 45,
    this.deadZoneDegrees = 0.5,
  });

  final TiltSample neutral;
  final double fullLockDegrees;
  final double deadZoneDegrees;

  double steeringFor(TiltSample sample) {
    if (!neutral.isFinite || !sample.isFinite) return 0.0;

    final neutralAngle = math.atan2(neutral.x, neutral.z);
    final sampleAngle = math.atan2(sample.x, sample.z);
    var deltaDegrees = (sampleAngle - neutralAngle) * 180 / math.pi;
    while (deltaDegrees > 180) {
      deltaDegrees -= 360;
    }
    while (deltaDegrees < -180) {
      deltaDegrees += 360;
    }

    return gyroSteering(
      deltaDegrees,
      fullLockDegrees: fullLockDegrees,
      deadZoneDegrees: deadZoneDegrees,
    );
  }
}
