import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

void main() {
  for (final size in <Size>[
    const Size(740, 360),
    const Size(667, 375),
    const Size(640, 360),
    const Size(620, 300),
    const Size(568, 320),
  ]) {
    testWidgets('compact landscape $size keeps usable controls without overflow', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(home: DriveScreen(telemetry: DashboardTelemetry.demo())),
      );
      await tester.pump();

      expect(find.text('ROTATE TO DRIVE'), findsNothing);
      expect(find.text('BRAKE'), findsOneWidget);
      expect(find.text('THROTTLE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('non-finite telemetry becomes unknown without throwing', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry(
            rpm: double.nan,
            maxRpm: double.infinity,
            gear: null,
            speedKph: double.nan,
            isLive: true,
            isDemo: false,
            miniMap: MiniMapState.unavailable(),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('—'), findsWidgets);
  });
}
