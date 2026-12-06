import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/pedal_pad.dart';

void main() {
  testWidgets('pedal follows vertical touch and releases to zero', (tester) async {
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
}
