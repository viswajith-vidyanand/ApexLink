import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

const _neutralPose = TiltSample(x: 0, y: 1, z: 0);
const _rolledRightPose = TiltSample(x: -1, y: 1, z: 0);

Future<void> _feed(
  WidgetTester tester,
  StreamController<TiltSample> samples,
  TiltSample sample,
  int count,
) async {
  for (var i = 0; i < count; i++) {
    samples.add(sample);
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'gyro averages neutral calibration, steers smoothly, and CENTER recalibrates',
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

      // Neutral is established by averaging, not one noisy sample.
      await _feed(tester, samples, _neutralPose, 12);
      await _feed(tester, samples, _rolledRightPose, 20);
      expect(values, isNotEmpty);
      expect(values.last, closeTo(1.0, 0.03));

      await tester.tap(find.text('CENTER'));
      await tester.pump();
      expect(values.last, 0.0);

      // After CENTER, the rolled pose becomes the new neutral.
      await _feed(tester, samples, _rolledRightPose, 15);
      expect(values.last, 0.0);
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
    expect(find.text('CENTER'), findsNothing);
    expect(find.text('—'), findsWidgets);

    samples.add(_neutralPose);
    await tester.pump();
    expect(find.text('CENTER'), findsOneWidget);
  });
}
