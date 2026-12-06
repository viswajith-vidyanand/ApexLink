enum SteeringMode {
  gyro('GYRO'),
  wheel('WHEEL'),
  buttons('BUTTONS');

  const SteeringMode(this.label);

  final String label;
}
