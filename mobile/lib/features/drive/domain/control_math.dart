import 'dart:math' as math;

double digitalSteering({
  required bool leftPressed,
  required bool rightPressed,
}) {
  if (leftPressed == rightPressed) return 0.0;
  return leftPressed ? -1.0 : 1.0;
}

double gyroSteering(
  double angleDegrees, {
  double fullLockDegrees = 45,
  double deadZoneDegrees = 0.5,
}) {
  if (!fullLockDegrees.isFinite || fullLockDegrees <= 0) {
    throw ArgumentError.value(
      fullLockDegrees,
      'fullLockDegrees',
      'Must be a finite positive angle.',
    );
  }
  if (!deadZoneDegrees.isFinite || deadZoneDegrees < 0) {
    throw ArgumentError.value(
      deadZoneDegrees,
      'deadZoneDegrees',
      'Must be a finite non-negative angle.',
    );
  }
  if (!angleDegrees.isFinite || angleDegrees.abs() <= deadZoneDegrees) {
    return 0.0;
  }
  return (angleDegrees / fullLockDegrees).clamp(-1.0, 1.0);
}

/// Applies a racing steering response curve with inner stick anti-deadzone
/// so subtle wheel or gyro angles overcome the game's Xbox controller
/// deadzone while preserving strict zero at center.
double applySteeringResponse(
  double steering, {
  double sensitivity = 1.45,
  double antiDeadzone = 0.14,
}) {
  if (!steering.isFinite || steering == 0.0) return 0.0;
  final clamped = steering.clamp(-1.0, 1.0);
  final safeSens = sensitivity.isFinite && sensitivity > 0 ? sensitivity : 1.0;
  final safeFloor = antiDeadzone.isFinite ? antiDeadzone.clamp(0.0, 0.35) : 0.0;
  final mag = clamped.abs();
  final curved = math.pow(mag, 1.0 / safeSens).toDouble();
  final shaped = (safeFloor + (1.0 - safeFloor) * curved).clamp(0.0, 1.0);
  return clamped.isNegative ? -shaped : shaped;
}

double pedalTravel(double localDy, {required double height}) {
  if (!height.isFinite || height <= 0) {
    throw ArgumentError.value(height, 'height', 'Must be positive and finite.');
  }
  if (!localDy.isFinite) return 0.0;
  return (1.0 - (localDy / height)).clamp(0.0, 1.0);
}
