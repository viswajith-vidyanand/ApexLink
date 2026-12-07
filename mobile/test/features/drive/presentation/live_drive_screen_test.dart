import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

void main() {
  testWidgets('a real telemetry stream replaces demo values', (tester) async {
    final stream = StreamController<DashboardTelemetry>();
    addTearDown(stream.close);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          telemetryStream: stream.stream,
        ),
      ),
    );
    expect(find.text('DEMO DATA'), findsOneWidget);

    stream.add(
      DashboardTelemetry(
        rpm: 7200,
        maxRpm: 8500,
        gear: '6',
        speedKph: 210,
        isLive: true,
        isDemo: false,
        miniMap: MiniMapState.unavailable(),
      ),
    );
    await tester.pump();
    // The gear readout drum-rolls to the new gear; settle it first.
    await tester.pumpAndSettle();

    expect(find.text('TELEMETRY LIVE'), findsOneWidget);
    expect(find.text('DEMO DATA'), findsNothing);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('7,200 RPM'), findsOneWidget);
  });
}
