import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';

/// Fused motion stream: each accelerometer sample is paired with the most
/// recent gyroscope reading so the steering filter can tell rotation (tilt)
/// apart from translation (panning). If the gyroscope is unavailable the
/// stream degrades gracefully to accelerometer-only samples.
Stream<TiltSample> motionTiltSamples() async* {
  var gyroX = 0.0;
  var gyroY = 0.0;
  var gyroZ = 0.0;
  final gyroSubscription =
      gyroscopeEventStream(
        samplingPeriod: const Duration(microseconds: 16667),
      ).listen(
        (event) {
          gyroX = event.x;
          gyroY = event.y;
          gyroZ = event.z;
        },
        onError: (Object error, StackTrace stackTrace) {
          // No gyroscope on this device: keep emitting accelerometer-only
          // samples (gyro components stay at their last values, starting at 0).
        },
      );
  final clock = Stopwatch()..start();
  try {
    await for (final event in accelerometerEventStream(
      samplingPeriod: const Duration(microseconds: 16667),
    )) {
      yield TiltSample(
        x: event.x,
        y: event.y,
        z: event.z,
        gyroX: gyroX,
        gyroY: gyroY,
        gyroZ: gyroZ,
        timestampMs: clock.elapsedMilliseconds,
      );
    }
  } finally {
    await gyroSubscription.cancel();
  }
}
