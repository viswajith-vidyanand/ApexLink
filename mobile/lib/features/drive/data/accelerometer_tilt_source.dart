import 'package:sensors_plus/sensors_plus.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';

Stream<TiltSample> accelerometerTiltSamples() {
  return accelerometerEventStream(
    samplingPeriod: const Duration(microseconds: 16667),
  ).map(
    (event) => TiltSample(x: event.x, y: event.y, z: event.z),
  );
}
