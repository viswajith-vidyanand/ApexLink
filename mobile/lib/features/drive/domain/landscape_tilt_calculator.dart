import 'dart:math' as math;

import 'package:sim_racing_controller/features/drive/domain/control_math.dart';

enum TiltAxis {
  rollXZ('FLAT TILT (X/Z)', 'Tilt phone top/bottom relative to gravity'),
  wheelXY('WHEEL TURN (X/Y)', 'Turn upright phone like a steering wheel');

  const TiltAxis(this.label, this.description);

  final String label;
  final String description;

  static TiltAxis fromName(String? name) {
    for (final value in TiltAxis.values) {
      if (value.name == name) return value;
    }
    // Landscape wheel grip rolls around the screen-normal (Z) axis, so the
    // gravity angle must be measured in the X/Y plane. X/Z measures pitch
    // (tipping the phone forward/back), which feels erratic as a wheel.
    return TiltAxis.wheelXY;
  }
}

final class TiltSample {
  const TiltSample({
    required this.x,
    required this.y,
    required this.z,
    this.gyroX = 0,
    this.gyroY = 0,
    this.gyroZ = 0,
    this.timestampMs = 0,
  });

  /// Accelerometer gravity vector (m/s²).
  final double x;
  final double y;
  final double z;

  /// Gyroscope angular velocity (rad/s), zero when unavailable.
  final double gyroX;
  final double gyroY;
  final double gyroZ;

  /// Monotonic sample timestamp in milliseconds (0 when unknown).
  final int timestampMs;

  bool get isFinite =>
      x.isFinite &&
      y.isFinite &&
      z.isFinite &&
      gyroX.isFinite &&
      gyroY.isFinite &&
      gyroZ.isFinite;
}

/// Converts gravity-relative tilt into a stable steering angle without
/// integrating gyroscope velocity. Supports both flat-tilt (X/Z) and upright
/// steering-wheel (X/Y) axes plus optional inversion.
final class LandscapeTiltCalculator {
  const LandscapeTiltCalculator({
    required this.neutral,
    this.fullLockDegrees = 45,
    this.deadZoneDegrees = 1.5,
    this.axis = TiltAxis.wheelXY,
    this.invert = false,
  });

  final TiltSample neutral;
  final double fullLockDegrees;
  final double deadZoneDegrees;
  final TiltAxis axis;
  final bool invert;

  double steeringFor(TiltSample sample) {
    if (!neutral.isFinite || !sample.isFinite) return 0.0;

    final double neutralAngle;
    final double sampleAngle;
    switch (axis) {
      case TiltAxis.rollXZ:
        neutralAngle = math.atan2(neutral.x, neutral.z);
        sampleAngle = math.atan2(sample.x, sample.z);
      case TiltAxis.wheelXY:
        neutralAngle = math.atan2(neutral.y, neutral.x);
        sampleAngle = math.atan2(sample.y, sample.x);
    }

    var deltaDegrees = (sampleAngle - neutralAngle) * 180 / math.pi;
    while (deltaDegrees > 180) {
      deltaDegrees -= 360;
    }
    while (deltaDegrees < -180) {
      deltaDegrees += 360;
    }

    final raw = gyroSteering(
      deltaDegrees,
      fullLockDegrees: fullLockDegrees,
      deadZoneDegrees: deadZoneDegrees,
    );
    if (raw == 0.0) return 0.0;
    return invert ? -raw : raw;
  }
}
