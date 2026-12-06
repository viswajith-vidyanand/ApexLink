import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

Future<void> _pump(
  WidgetTester tester, {
  required List<double> steering,
  required List<double> throttle,
  required List<double> brake,
}) async {
  await tester.binding.setSurfaceSize(const Size(844, 390));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: DriveScreen(
        telemetry: DashboardTelemetry.demo(),
        initialMode: SteeringMode.buttons,
        onSteeringChanged: steering.add,
        onThrottleChanged: throttle.add,
        onBrakeChanged: brake.add,
      ),
    ),
  );
}

void main() {
  testWidgets('two pointers on one button keep it held until both release', (tester) async {
    final steering = <double>[];
    await _pump(tester, steering: steering, throttle: [], brake: []);
    final button = find.byKey(const ValueKey<String>('right-steer-button'));
    final center = tester.getCenter(button);

    final first = await tester.startGesture(center);
    final second = await tester.startGesture(center);
    await tester.pump();
    await first.up();
    await tester.pump();
    expect(steering.last, 1.0);

    await second.up();
    await tester.pump();
    expect(steering.last, 0.0);
  });

  testWidgets('mode changes clear held button state', (tester) async {
    final steering = <double>[];
    await _pump(tester, steering: steering, throttle: [], brake: []);
    final left = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('left-steer-button'))),
    );
    await tester.pump();
    expect(steering.last, -1.0);

    await tester.tap(find.text('WHEEL'));
    await tester.pump();
    await left.up();
    await tester.tap(find.text('BUTTONS'));
    await tester.pump();
    expect(steering.last, 0.0);

    final right = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('right-steer-button'))),
    );
    await tester.pump();
    expect(steering.last, 1.0);
    await right.up();
  });

  testWidgets('pause neutralizes and gates every control until resume', (tester) async {
    final steering = <double>[];
    final throttle = <double>[];
    final brake = <double>[];
    await _pump(tester, steering: steering, throttle: throttle, brake: brake);

    final steeringGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('right-steer-button'))),
    );
    final pedalGesture = await tester.startGesture(
      tester.getCenter(find.text('THROTTLE')),
    );
    await tester.pump();
    expect(steering.last, 1.0);
    expect(throttle.last, greaterThan(0));

    await tester.tap(find.text('PAUSE'));
    await tester.pumpAndSettle();
    expect(steering.last, 0.0);
    expect(throttle.last, 0.0);
    expect(brake.last, 0.0);
    expect(find.text('DRIVE PAUSED'), findsOneWidget);

    await steeringGesture.moveBy(const Offset(20, 0));
    await pedalGesture.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(steering.last, 0.0);
    expect(throttle.last, 0.0);

    await tester.tap(find.text('RESUME'));
    await tester.pumpAndSettle();
    await steeringGesture.up();
    await pedalGesture.up();
    expect(steering.last, 0.0);
    expect(throttle.last, 0.0);
  });

  testWidgets('disposing the driving surface emits neutral output', (tester) async {
    final steering = <double>[];
    final throttle = <double>[];
    final brake = <double>[];
    await _pump(tester, steering: steering, throttle: throttle, brake: brake);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('right-steer-button'))),
    );
    await tester.pump();
    expect(steering.last, 1.0);

    await tester.pumpWidget(const SizedBox());
    expect(steering.last, 0.0);
    expect(throttle.last, 0.0);
    expect(brake.last, 0.0);
    await gesture.up();
  });
}
