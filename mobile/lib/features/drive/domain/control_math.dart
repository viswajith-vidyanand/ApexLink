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

double pedalTravel(double localDy, {required double height}) {
  if (!height.isFinite || height <= 0) {
    throw ArgumentError.value(height, 'height', 'Must be positive and finite.');
  }
  if (!localDy.isFinite) return 0.0;
  return (1.0 - (localDy / height)).clamp(0.0, 1.0);
}
