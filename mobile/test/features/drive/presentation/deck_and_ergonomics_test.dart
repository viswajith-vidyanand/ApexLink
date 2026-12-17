import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/data/map_capture_client.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

void main() {
  testWidgets('quick deck buttons combine Xbox bitmasks and release on pause', (
    tester,
  ) async {
    final buttons = <int>[];
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          initialMode: SteeringMode.wheel,
          onButtonsChanged: buttons.add,
        ),
      ),
    );
    await tester.pump();

    final handbrake = find.byKey(const ValueKey<String>('deck-slot-slot-1'));
    final shiftUp = find.byKey(const ValueKey<String>('deck-slot-slot-7'));

    final g1 = await tester.startGesture(tester.getCenter(handbrake));
    await tester.pump();
    expect(buttons.last, XboxButton.a.bitMask);

    final g2 = await tester.startGesture(tester.getCenter(shiftUp));
    await tester.pump();
    expect(buttons.last, XboxButton.a.bitMask | XboxButton.b.bitMask);

    await tester.tap(find.text('PAUSE'));
    await tester.pumpAndSettle();
    expect(buttons.last, 0);

    await tester.tap(find.text('RESUME'));
    await tester.pumpAndSettle();
    await g1.up();
    await g2.up();
  });

  testWidgets('swap sides mirrors gyro edge pedals and persists choice', (
    tester,
  ) async {
    final store = MemoryDriveSettingsStore();
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          settingsStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Gyro mode: brake owns the left edge, throttle the right edge.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey<String>('brake-pedal'))).dx,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey<String>('throttle-pedal')))
            .dx,
      ),
    );

    await tester.tap(find.byKey(const ValueKey<String>('settings-button')));
    await tester.pumpAndSettle();

    // Switch to Layout tab (index 1) where Swap Pedals button lives
    // The segmented control uses uppercase labels: GAME, LAYOUT, STEERING, CONNECTION
    await tester.tap(find.text('LAYOUT'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('swap-pedals-button')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('save-profile-button')));
    await tester.pumpAndSettle();

    // Swap Sides mirrors the edge pedals.
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey<String>('throttle-pedal')))
          .dx,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey<String>('brake-pedal'))).dx,
      ),
    );
    final saved = await store.load();
    expect(saved.swapSides, isTrue);
  });

  testWidgets('swapped wheel and buttons modes relocate pedals without overlap', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final wheelStore = MemoryDriveSettingsStore(
      DriveSettings(swapSides: true, steeringMode: SteeringMode.wheel),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          settingsStore: wheelStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final throttleRect = tester.getRect(
      find.byKey(const ValueKey<String>('throttle-pedal')),
    );
    final brakeRect = tester.getRect(
      find.byKey(const ValueKey<String>('brake-pedal')),
    );
    final wheelRect = tester.getRect(
      find.byKey(const ValueKey<String>('steering-panel')),
    );
    final dashRect = tester.getRect(
      find.byKey(const ValueKey<String>('dashboard-panel')),
    );
    expect(throttleRect.right, lessThan(brakeRect.left));
    expect(brakeRect.right, lessThan(dashRect.left));
    expect(dashRect.right, lessThan(wheelRect.left));
    expect(throttleRect.overlaps(wheelRect), isFalse);
    expect(brakeRect.overlaps(wheelRect), isFalse);

    await tester.tap(find.text('BUTTONS'));
    await tester.pumpAndSettle();
    final leftBtnRect = tester.getRect(
      find.byKey(const ValueKey<String>('left-steer-button')),
    );
    final rightBtnRect = tester.getRect(
      find.byKey(const ValueKey<String>('right-steer-button')),
    );
    final btnBrakeRect = tester.getRect(
      find.byKey(const ValueKey<String>('brake-pedal')),
    );
    expect(btnBrakeRect.right, lessThan(leftBtnRect.left));
    expect(leftBtnRect.right, lessThan(rightBtnRect.left));
    expect(btnBrakeRect.overlaps(leftBtnRect), isFalse);
  });

  testWidgets('race lock guards mode switch while keeping pause active', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          initialMode: SteeringMode.gyro,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('lock-button')));
    await tester.pump();
    await tester.tap(find.text('BUTTONS'));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('left-steer-button')),
      findsNothing,
    );
    expect(find.textContaining('Race lock is active'), findsOneWidget);

    await tester.tap(find.text('PAUSE'));
    await tester.pumpAndSettle();
    expect(find.text('DRIVE PAUSED'), findsOneWidget);
    await tester.tap(find.text('RESUME'));
    await tester.pumpAndSettle();
  });

  testWidgets('deck customizer applies presets and updates quick slots', (
    tester,
  ) async {
    final store = MemoryDriveSettingsStore();
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          settingsStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('open-deck-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CUSTOMIZE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DRIFT / CLUTCH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE DECK'));
    await tester.pumpAndSettle();

    expect(find.text('CLUTCH'), findsOneWidget);
    final saved = await store.load();
    expect(
      saved.deckSlots.any((s) => s.button == XboxButton.leftShoulder),
      isTrue,
    );
  });

  testWidgets(
    'unknown indicators show em-dash until live telemetry and capture arrive',
    (tester) async {
      final telemetryController = StreamController<DashboardTelemetry>();
      final captureController = StreamController<MapCaptureFrame>();
      addTearDown(() async {
        await telemetryController.close();
        await captureController.close();
      });

      await tester.binding.setSurfaceSize(const Size(1024, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: DriveScreen(
            telemetry: DashboardTelemetry.unavailable(),
            telemetryStream: telemetryController.stream,
            mapCaptureStream: captureController.stream,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('SHIFT —'), findsOneWidget);
      expect(find.text('SLIP —'), findsOneWidget);
      expect(find.text('LIGHTS —'), findsOneWidget);

      telemetryController.add(
        DashboardTelemetry(
          rpm: 7400,
          maxRpm: 8000,
          gear: '5',
          speedKph: 204,
          isLive: true,
          isDemo: false,
          slip: true,
          miniMap: const MiniMapState(
            kind: MiniMapKind.trail,
            points: <Offset>[Offset(0.2, 0.8), Offset(0.8, 0.2)],
            visible: true,
            isDemo: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('SHIFT'), findsOneWidget);
      expect(find.text('SLIP'), findsOneWidget);
      expect(find.text('LIGHTS —'), findsOneWidget);
      expect(find.text('POS TRAIL'), findsOneWidget);

      captureController.add(
        MapCaptureFrame(
          sessionId: 42,
          sequence: 1,
          lightsOn: true,
          imageBytes: Uint8List.fromList(<int>[
            0x89,
            0x50,
            0x4E,
            0x47,
            0x0D,
            0x0A,
            0x1A,
            0x0A,
            0x00,
            0x00,
            0x00,
            0x0D,
            0x49,
            0x48,
            0x44,
            0x52,
            0x00,
            0x00,
            0x00,
            0x01,
            0x00,
            0x00,
            0x00,
            0x01,
            0x08,
            0x06,
            0x00,
            0x00,
            0x00,
            0x1F,
            0x15,
            0xC4,
            0x89,
            0x00,
            0x00,
            0x00,
            0x0A,
            0x49,
            0x44,
            0x41,
            0x54,
            0x78,
            0x9C,
            0x63,
            0x00,
            0x01,
            0x00,
            0x00,
            0x05,
            0x00,
            0x01,
            0x0D,
            0x0A,
            0x2D,
            0xB4,
            0x00,
            0x00,
            0x00,
            0x00,
            0x49,
            0x45,
            0x4E,
            0x44,
            0xAE,
            0x42,
            0x60,
            0x82,
          ]),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('LIGHTS'), findsOneWidget);
      expect(find.text('CAPTURE MAP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
