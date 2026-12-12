import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

const _neutralPose = TiltSample(x: 0, y: 1, z: 0);

/// Builds a wheelXY accelerometer sample whose gravity angle is [degrees],
/// with the matching gyroscope Z rate for a phone rotating through it.
TiltSample _poseAtAngle(
  double degrees, {
  double gyroZ = 0,
  required int timestampMs,
}) {
  final rad = degrees * math.pi / 180;
  return TiltSample(
    x: math.cos(rad),
    y: math.sin(rad),
    z: 0,
    gyroZ: gyroZ,
    timestampMs: timestampMs,
  );
}

Future<void> _feed(
  WidgetTester tester,
  StreamController<TiltSample> samples,
  TiltSample Function(int index) sampleAt,
  int count,
) async {
  for (var i = 0; i < count; i++) {
    samples.add(sampleAt(i));
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'gyro averages calibration, ignores pan spikes, tracks rotation, trims, and Recenter Gyro recalibrates',
    (tester) async {
      final samples = StreamController<TiltSample>();
      addTearDown(samples.close);
      final values = <double>[];
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: DriveScreen(
            telemetry: DashboardTelemetry.demo(),
            initialMode: SteeringMode.gyro,
            tiltSamples: samples.stream,
            onSteeringChanged: values.add,
          ),
        ),
      );

      // No wheel in gyro mode; pedals own the screen edges.
      expect(
        find.byKey(const ValueKey<String>('steering-panel')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('throttle-pedal')),
        findsOneWidget,
      );

      // Neutral is established by averaging 12 samples.
      await _feed(
        tester,
        samples,
        (i) => TiltSample(x: 0, y: 1, z: 0, timestampMs: i * 17),
        12,
      );

      // Panning the phone (accelerometer spike, no rotation) barely steers.
      await _feed(
        tester,
        samples,
        (i) => _poseAtAngle(125, timestampMs: 200 + i * 17),
        5,
      );
      expect(values, isNotEmpty);
      expect(values.every((v) => v.abs() <= 0.35), isTrue);

      // Rotating like a wheel (accelerometer + matching gyro) steers fully.
      await _feed(
        tester,
        samples,
        (i) => _poseAtAngle(
          90 + 45 * (i + 1) / 20,
          gyroZ: -2.35,
          timestampMs: 300 + i * 17,
        ),
        20,
      );
      await _feed(
        tester,
        samples,
        (i) => _poseAtAngle(135, timestampMs: 700 + i * 17),
        10,
      );
      expect(values.last, closeTo(1.0, 0.05));

      await tester.tap(find.text('Recenter Gyro'));
      await tester.pump();
      expect(values.last, 0.0);

      // After Recenter Gyro, the rolled pose becomes the new neutral.
      await _feed(
        tester,
        samples,
        (i) => _poseAtAngle(135, timestampMs: 900 + i * 17),
        15,
      );
      expect(values.last, 0.0);

      // The HUD +15° trim button biases steering without recalibrating.
      await tester.tap(find.text('+15°'));
      await tester.pump();
      await _feed(
        tester,
        samples,
        (i) => _poseAtAngle(135, timestampMs: 1200 + i * 17),
        25,
      );
      expect(values.last, greaterThan(0.35));
      expect(values.last, lessThanOrEqualTo(1.0));
    },
  );

  testWidgets('valid tilt samples clear a previous sensor error', (
    tester,
  ) async {
    final samples = StreamController<TiltSample>();
    addTearDown(samples.close);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          initialMode: SteeringMode.gyro,
          tiltSamples: samples.stream,
        ),
      ),
    );

    samples.addError(StateError('sensor unavailable'));
    await tester.pump();
    expect(find.textContaining('CENTER'), findsNothing);
    expect(find.text('—'), findsWidgets);

    samples.add(_neutralPose);
    await tester.pump();
    expect(find.textContaining('CENTER'), findsOneWidget);
  });
}
