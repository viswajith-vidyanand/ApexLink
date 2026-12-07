import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/pedal_pad.dart';

void main() {
  testWidgets('pedal follows vertical touch and releases to zero', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 240,
            child: PedalPad(
              label: 'THROTTLE',
              color: DrivePalette.route,
              foreground: DrivePalette.ink,
              onChanged: values.add,
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(PedalPad));
    final gesture = await tester.startGesture(center);
    await tester.pump();
    expect(values.last, closeTo(0.5, 0.03));

    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(values.last, closeTo(0.25, 0.03));

    await gesture.up();
    await tester.pump();
    expect(values.last, 0.0);
  });

  testWidgets('lock toggle holds pedal value after release until unlocked', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 240,
            child: PedalPad(
              label: 'THROTTLE',
              color: DrivePalette.route,
              foreground: DrivePalette.ink,
              onChanged: values.add,
            ),
          ),
        ),
      ),
    );

    final lock = find.byKey(const ValueKey<String>('pedal-lock-THROTTLE'));
    expect(lock, findsOneWidget);

    // Press to ~50%, tap lock with a second finger, then release: the
    // value must stay locked instead of springing back to zero.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PedalPad)),
    );
    await tester.pump();
    expect(values.last, closeTo(0.5, 0.03));

    await tester.tap(lock);
    await tester.pump();
    expect(values.last, closeTo(0.5, 0.03));

    await gesture.up();
    await tester.pump();
    expect(values.last, closeTo(0.5, 0.03));
    expect(find.text('50%'), findsOneWidget);

    // Unlocking releases the pedal to zero with smooth spring-back duration.
    await tester.tap(lock);
    await tester.pump();
    expect(values.last, 0.0);
    final fillBox = tester.widget<AnimatedFractionallySizedBox>(
      find.byType(AnimatedFractionallySizedBox),
    );
    expect(fillBox.duration, const Duration(milliseconds: 240));
  });

  testWidgets('pedal fill tracks finger with zero lag and springs back', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 240,
            child: PedalPad(
              label: 'THROTTLE',
              color: DrivePalette.route,
              foreground: DrivePalette.ink,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PedalPad)),
    );
    await tester.pump();
    final draggingFill = tester.widget<AnimatedFractionallySizedBox>(
      find.byType(AnimatedFractionallySizedBox),
    );
    expect(draggingFill.duration, Duration.zero);

    await gesture.up();
    await tester.pump();
    final releasedFill = tester.widget<AnimatedFractionallySizedBox>(
      find.byType(AnimatedFractionallySizedBox),
    );
    expect(releasedFill.duration, const Duration(milliseconds: 240));
  });
}
