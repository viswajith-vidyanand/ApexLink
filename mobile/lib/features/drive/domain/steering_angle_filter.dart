import 'dart:math' as math;

/// Complementary filter for steering angle.
///
/// The gyroscope supplies fast, smooth rotation; the accelerometer gravity
/// angle supplies slow absolute correction. Translating (panning) the phone
/// produces accelerometer spikes with no matching gyro rotation, so the
/// filter mostly ignores them. Sustained tilt still converges quickly
/// because the gyro integrates the actual rotation.
///
/// Angles are in the accelerometer's measurement plane (e.g. `atan2(y, x)`
/// for wheel roll). A world-fixed gravity vector appears to rotate opposite
/// to the device, so the predicted gravity angle advances by
/// `-gyroRate * dt` — callers pass the device angular velocity about the
/// measurement axis in rad/s.
final class SteeringAngleFilter {
  SteeringAngleFilter({this.correctionGain = 0.04});

  /// Fraction of the accelerometer disagreement corrected per sample.
  final double correctionGain;

  double? _angleRad;

  double update({
    required double accelAngleRad,
    required double gyroRateRadPerSec,
    required double dtSeconds,
  }) {
    final current = _angleRad;
    if (current == null) {
      _angleRad = accelAngleRad;
      return accelAngleRad;
    }
    final dt = dtSeconds.clamp(0.0, 0.1);
    final predicted = current - gyroRateRadPerSec * dt;
    final error = wrapAngleRadians(accelAngleRad - predicted);
    _angleRad = wrapAngleRadians(predicted + correctionGain * error);
    return _angleRad!;
  }

  void reset() => _angleRad = null;
}

/// Wraps an angle to [-π, π].
double wrapAngleRadians(double angle) {
  var wrapped = angle % (2 * math.pi);
  if (wrapped > math.pi) wrapped -= 2 * math.pi;
  if (wrapped < -math.pi) wrapped += 2 * math.pi;
  return wrapped;
}
