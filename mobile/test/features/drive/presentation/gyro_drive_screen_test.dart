import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

void main() {
  testWidgets('gyro samples steer and recenter establishes a new neutral', (
    tester,
  ) async {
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

    samples.add(const TiltSample(x: 0, y: 0, z: 1));
    await tester.pump();
    samples.add(const TiltSample(x: 1, y: 0, z: 1));
    await tester.pump();
    expect(values, isNotEmpty);
    expect(values.last, closeTo(1.0, 0.001));

    await tester.tap(find.text('RECENTER'));
    await tester.pump();
    expect(values.last, 0.0);

    samples.add(const TiltSample(x: 1, y: 0, z: 1));
    await tester.pump();
    expect(values.last, 0.0);
  });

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
    expect(find.text('SENSOR UNAVAILABLE'), findsOneWidget);

    samples.add(const TiltSample(x: 0, y: 0, z: 1));
    await tester.pump();
    expect(find.text('SENSOR UNAVAILABLE'), findsNothing);
    expect(find.text('RECENTER'), findsOneWidget);
  });
}
