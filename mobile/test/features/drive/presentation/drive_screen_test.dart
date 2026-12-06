import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

Future<void> pumpDriveScreen(
  WidgetTester tester, {
  required DashboardTelemetry telemetry,
  SteeringMode initialMode = SteeringMode.gyro,
  ValueChanged<double>? onSteeringChanged,
}) async {
  await tester.binding.setSurfaceSize(const Size(844, 390));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: DriveScreen(
        telemetry: telemetry,
        initialMode: initialMode,
        onSteeringChanged: onSteeringChanged,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('driving regions place steering opposite the pedals', (tester) async {
    await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());

    final steeringX = tester.getTopLeft(
      find.byKey(const ValueKey<String>('steering-panel')),
    ).dx;
    final pedalsX = tester.getTopLeft(
      find.byKey(const ValueKey<String>('pedals-panel')),
    ).dx;

    expect(steeringX, lessThan(pedalsX));
    expect(find.text('BRAKE'), findsOneWidget);
    expect(find.text('THROTTLE'), findsOneWidget);
    expect(find.text('DEMO DATA'), findsOneWidget);
    expect(find.text('DEMO TRAIL'), findsOneWidget);
  });

  testWidgets('button steering releases back to center', (tester) async {
    final values = <double>[];
    await pumpDriveScreen(
      tester,
      telemetry: DashboardTelemetry.demo(),
      initialMode: SteeringMode.buttons,
      onSteeringChanged: values.add,
    );

    final button = find.byKey(const ValueKey<String>('right-steer-button'));
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    expect(values, isNotEmpty);
    expect(values.last, 1.0);

    await gesture.up();
    await tester.pump();
    expect(values.last, 0.0);
  });

  testWidgets('all three steering modes are available', (tester) async {
    await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());

    expect(find.text('GYRO'), findsOneWidget);
    expect(find.text('WHEEL'), findsOneWidget);
    expect(find.text('BUTTONS'), findsOneWidget);

    await tester.tap(find.text('WHEEL'));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('touch-wheel')), findsOneWidget);

    await tester.tap(find.text('BUTTONS'));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('left-steer-button')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('right-steer-button')), findsOneWidget);
  });

  testWidgets('unavailable telemetry is unknown rather than zero or demo', (tester) async {
    await pumpDriveScreen(tester, telemetry: DashboardTelemetry.unavailable());

    expect(find.text('WAITING FOR DRIVE'), findsOneWidget);
    expect(find.text('DEMO DATA'), findsNothing);
    expect(find.text('—'), findsWidgets);
    expect(find.textContaining('0 RPM'), findsNothing);
  });
}
