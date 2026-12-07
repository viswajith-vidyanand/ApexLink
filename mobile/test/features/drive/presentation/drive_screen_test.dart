import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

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
  testWidgets(
    'gyro layout splits brake and throttle to opposite edges without a wheel',
    (tester) async {
      await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());

      expect(
        find.byKey(const ValueKey<String>('steering-panel')),
        findsNothing,
      );
      final brakeX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('brake-pedal')))
          .dx;
      final dashboardX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('dashboard-panel')))
          .dx;
      final throttleX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('throttle-pedal')))
          .dx;

      expect(brakeX, lessThan(dashboardX));
      expect(dashboardX, lessThan(throttleX));
      expect(find.text('BRAKE'), findsOneWidget);
      expect(find.text('THROTTLE'), findsOneWidget);
      expect(find.text('DEMO DATA'), findsOneWidget);
      expect(find.text('DEMO TRAIL'), findsOneWidget);
    },
  );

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
    expect(
      find.byKey(const ValueKey<String>('left-steer-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('right-steer-button')),
      findsOneWidget,
    );
  });

  testWidgets(
    'unavailable telemetry renders muted N/A numerals instead of giant em dashes',
    (tester) async {
      await pumpDriveScreen(
        tester,
        telemetry: DashboardTelemetry.unavailable(),
      );

      expect(find.text('WAITING FOR DRIVE'), findsOneWidget);
      expect(find.text('DEMO DATA'), findsNothing);
      expect(find.textContaining('0 RPM'), findsNothing);

      // Labels stay intact while unknown gear/speed use smaller muted N/A.
      expect(find.text('GEAR'), findsOneWidget);
      expect(find.text('km/h'), findsOneWidget);
      expect(find.text('N/A'), findsNWidgets(2));
      final naStyles = tester
          .widgetList<Text>(find.text('N/A'))
          .map((text) => text.style)
          .toList();
      expect(
        naStyles.map((style) => style?.fontSize),
        containsAll(<double?>[28, 20]),
      );
      expect(
        naStyles.every((style) => style?.color == DrivePalette.slateMuted),
        isTrue,
      );

      // The only bare em dash left is the small RPM line.
      expect(find.text('—'), findsOneWidget);
    },
  );

  testWidgets('rapid connection taps cannot open overlapping sessions', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(telemetry: DashboardTelemetry.unavailable()),
      ),
    );
    await tester.pump();
    final connectButton = find.byKey(
      const ValueKey<String>('connection-button'),
    );

    await tester.tap(connectButton);
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO LAPTOP'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'CONNECT'));
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO LAPTOP'), findsNothing);
    expect(find.text('CONNECTING…'), findsOneWidget);

    await tester.tap(connectButton);
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO LAPTOP'), findsNothing);
    expect(find.text('CONNECTING…'), findsOneWidget);

    // Let the real socket connect settle, then dispose the screen so the
    // session and its periodic timer are torn down.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
