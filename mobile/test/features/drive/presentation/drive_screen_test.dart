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

  testWidgets(
    'opens on the scan-to-pair screen and enters the controller after pairing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: DriveScreen(
            telemetry: DashboardTelemetry.unavailable(),
            startWithPairing: true,
          ),
        ),
      );
      await tester.pump();

      // Launch gate: pairing first, no controller controls yet, no offline
      // skip on the first-run screen.
      expect(find.text('Link your PC'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('scan-qr-button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsNothing);
      expect(find.text('CONTINUE OFFLINE'), findsNothing);

      await tester.tap(find.text('MANUAL IP'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey<String>('host-field')),
        '127.0.0.1',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('session-field')),
        '42',
      );
      await tester.tap(find.text('CONNECT TO HOST'));
      // Real 1s lets the socket connect and the 650ms connected banner
      // timer fire before we settle in fake time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1000)),
      );
      await tester.pump();
      // Fire the 650ms connected-banner timer, then settle.
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      // Paired: the controller deck takes over.
      expect(find.text('Link your PC'), findsNothing);
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('throttle-pedal')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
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
    await tester.pump();
    await tester.pump();
    expect(find.text('Link your PC'), findsOneWidget);

    await tester.tap(find.text('MANUAL IP'));
    await tester.pump();
    await tester.tap(find.text('CONNECT TO HOST'));
    await tester.pump();
    await tester.pump();
    // Still on the pairing page, busy or just-connected: the spinner
    // replaces the CONNECT label (so pumpAndSettle would never settle),
    // and further taps on the disabled actions must be no-ops. The hero
    // title has already flipped away from the awaiting state.
    expect(find.text('Link your PC'), findsNothing);
    expect(find.text('CONNECT TO HOST'), findsNothing);
    expect(find.text('LAUNCH RACING CONTROLLER'), findsNothing);
    await tester.pump();
    expect(find.text('Link your PC'), findsNothing);

    // Let the real socket connect settle, then dispose the screen so the
    // session and its periodic timer are torn down.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1000)),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
