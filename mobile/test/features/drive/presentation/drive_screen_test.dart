import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/data/update_checker.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/pairing_page.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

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

      expect(find.text('NO FH6 SIGNAL'), findsOneWidget);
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

  testWidgets('hub support button opens support log modal and send morphs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // The pairing hub runs infinite laser/breathe/liveDot loops. Motion is
    // app-owned now, so stop them via the app flag rather than a device
    // "reduce motion" flag, and restore it for the rest of the suite.
    DriveMotion.motionEnabled = false;
    addTearDown(() => DriveMotion.motionEnabled = true);
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.unavailable(),
          startWithPairing: true,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('support-button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Support & Error Log'), findsOneWidget);

    await tester.tap(find.text('SEND LOG & ERROR'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('LOG & REPORT SENT'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Support & Error Log'), findsNothing);
  });

  testWidgets('opens on pairing, asks for a game, then enters that game HUD', (
    tester,
  ) async {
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

    // A successful connection asks which game HUD to launch.
    expect(find.text('Choose your game'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('game-option-fh6')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('game-option-sekiro')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('brake-pedal')), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('game-option-fh6')));
    await tester.pumpAndSettle();

    // Paired and selected: the FH6 controller deck takes over.
    expect(find.text('Link your PC'), findsNothing);
    expect(find.text('Choose your game'), findsNothing);
    expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('throttle-pedal')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'game picker and Settings rebind telemetry and persist selection',
    (tester) async {
      final store = MemoryDriveSettingsStore();
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: DriveScreen(
            telemetry: DashboardTelemetry.unavailable(),
            settingsStore: store,
            startWithPairing: true,
          ),
        ),
      );
      await tester.pump();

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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1000)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('game-option-sekiro')),
      );
      await tester.pump();
      // Changing games performs real UDP close/bind work before opening the HUD.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Choose your game'), findsNothing);
      expect((await store.load()).game, Game.sekiro);
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);

      // Switching back through Settings must rebind telemetry without dropping
      // the active control session.
      await tester.tap(find.byKey(const ValueKey<String>('settings-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(
        find.byKey(const ValueKey<String>('game-selector-switch')),
      );
      await tester.pump();
      expect(
        tester
            .widget<Switch>(
              find.byKey(const ValueKey<String>('game-selector-switch')),
            )
            .value,
        isFalse,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('save-profile-button')),
      );
      // Finish the 600ms save animation, which pops Settings and starts the
      // real UDP rebind, then allow that socket work to complete.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();

      expect((await store.load()).game, Game.fh6);
      expect(find.text('ApexLink · FH6'), findsOneWidget);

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
    // The hero title swaps through an AnimatedSwitcher, so let its
    // cross-fade finish before asserting. The spinner itself never settles,
    // so pumpAndSettle is still unusable here.
    await tester.pump(const Duration(milliseconds: 400));
    // Still on the pairing page, busy or just-connected: the spinner
    // replaces the CONNECT label, and further taps on the disabled actions
    // must be no-ops. The hero title has flipped away from awaiting.
    expect(find.text('Link your PC'), findsNothing);
    expect(find.text('CONNECT TO HOST'), findsNothing);
    expect(find.text('LAUNCH RACING CONTROLLER'), findsNothing);
    await tester.pump();
    expect(find.text('Link your PC'), findsNothing);

    // Use fake time: advance to let any pending timers fire
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'settings icon spins into Settings and mode rail glides across modes',
    (tester) async {
      await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());

      final settingsBtn = find.byKey(const ValueKey<String>('settings-button'));
      await tester.tap(settingsBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));

      final rotateTransform = tester.widget<Transform>(
        find.descendant(
          of: settingsBtn,
          matching: find.byWidgetPredicate(
            (w) => w is Transform && w.transform.storage[1].abs() > 0.01,
          ),
        ),
      );
      expect(rotateTransform.transform.storage[1].abs(), greaterThan(0.01));

      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to controller'));
      await tester.pumpAndSettle();

      // SlidingPillRail aligns thumb smoothly from GYRO (-1) -> WHEEL (0) -> BUTTONS (+1).
      Alignment thumbAlignment() {
        final align = tester.widget<AnimatedAlign>(
          find.descendant(
            of: find.byType(SlidingPillRail),
            matching: find.byType(AnimatedAlign),
          ),
        );
        return align.alignment as Alignment;
      }

      expect(thumbAlignment().x, closeTo(-1.0, 0.001));
      await tester.tap(find.text('WHEEL'));
      await tester.pump();
      expect(thumbAlignment().x, closeTo(0.0, 0.001));
      await tester.pump(const Duration(milliseconds: 120));
      // HUD canvas blocks are laid out for the new mode (FLIP transforms
      // animate them there without reflow).
      expect(find.byType(Positioned), findsWidgets);

      await tester.tap(find.text('BUTTONS'));
      await tester.pump();
      expect(thumbAlignment().x, closeTo(1.0, 0.001));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('gear shifts animate directionally on upshift and downshift', (
    tester,
  ) async {
    final stream = StreamController<DashboardTelemetry>();
    addTearDown(stream.close);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    DashboardTelemetry frame(String gear, {double speed = 90}) =>
        DashboardTelemetry(
          rpm: 6200,
          maxRpm: 8000,
          gear: gear,
          speedKph: speed,
          isLive: true,
          isDemo: false,
          miniMap: MiniMapState.unavailable(),
        );

    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: frame('2', speed: 84),
          telemetryStream: stream.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);

    // Upshift 2 -> 3 drum-rolls sequentially: the outgoing gear rolls out
    // first (110ms), then the incoming gear settles in from below (+dy).
    double gearDy(String gear) => tester
        .widgetList<Transform>(
          find.ancestor(of: find.text(gear), matching: find.byType(Transform)),
        )
        .map((t) => t.transform.storage[13])
        .firstWhere((v) => v != 0, orElse: () => 0);

    stream.add(frame('3', speed: 112));
    await tester.pump();
    // First tick lands on the next frame, so allow one extra pump step
    // before the 110ms outgoing phase completes.
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('3'), findsOneWidget);
    expect(gearDy('3'), greaterThan(0));
    await tester.pumpAndSettle();

    // Downshift 3 -> 2 rolls out, then settles in cleanly from above (-dy).
    stream.add(frame('2', speed: 78));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('2'), findsOneWidget);
    expect(gearDy('2'), lessThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'beam lights cycle synchronizes dashboard pill and footer deck icon',
    (tester) async {
      await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());
      expect(find.text('LIGHTS —'), findsOneWidget);

      final toggle = find.byKey(
        const ValueKey<String>('dashboard-lights-toggle'),
      );
      expect(toggle, findsOneWidget);

      // Cycle null/off -> LOW -> HIGH -> OFF -> LOW (in-game order).
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('LIGHTS LOW'), findsOneWidget);
      expect(find.byIcon(Icons.wb_twilight), findsAtLeastNWidgets(2));

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('LIGHTS HIGH'), findsOneWidget);
      expect(find.byIcon(Icons.light_mode), findsAtLeastNWidgets(2));

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('LIGHTS OFF'), findsOneWidget);
      expect(find.byIcon(Icons.flashlight_off), findsAtLeastNWidgets(2));

      // Pressing footer lights key also advances synchronized cycle to LOW.
      await tester.tap(find.byIcon(Icons.flashlight_off).last);
      await tester.pumpAndSettle();
      expect(find.text('LIGHTS LOW'), findsOneWidget);
    },
  );

  testWidgets('dashboard beam pill pulses LS click to the game', (
    tester,
  ) async {
    final buttons = <int>[];
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          onButtonsChanged: buttons.add,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('dashboard-lights-toggle')),
    );
    await tester.pump();
    expect(buttons, contains(XboxButton.leftThumb.bitMask));

    await tester.pump(const Duration(milliseconds: 200));
    expect(buttons.last, 0);
  });

  testWidgets('overshoot motion widgets clamp opacity safely without errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              AnimatedIconPop(
                icon: Icons.check_circle,
                color: DrivePalette.throttleGreen,
                size: 24,
              ),
              HudModeTransition(
                tag: 'mode',
                curve: DriveMotion.elasticOut,
                child: Text('Mode'),
              ),
              StaggeredEntrance(
                curve: DriveMotion.elasticOut,
                children: <Widget>[Text('Item 1'), Text('Item 2')],
              ),
              ElasticMorphIcon(
                icon: Icons.light_mode,
                color: DrivePalette.throttleGreen,
                size: 16,
                morphKey: 'high',
              ),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'ScreenTransition backward settles centered and WipeTransition replays',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WipeTransition(
            visible: true,
            transitionKey: true,
            direction: WipeDirection.leftToRight,
            child: ScreenTransition(
              isForward: false,
              transitionKey: true,
              child: SizedBox(width: 200, height: 100, child: Text('Pairing')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pairingDx = tester.getTopLeft(find.text('Pairing')).dx;
      expect(pairingDx, closeTo(0.0, 0.5));

      await tester.pumpWidget(
        const MaterialApp(
          home: WipeTransition(
            visible: true,
            transitionKey: false,
            direction: WipeDirection.rightToLeft,
            child: ScreenTransition(
              isForward: true,
              transitionKey: false,
              child: SizedBox(
                width: 200,
                height: 100,
                child: Text('Controller'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final wipeRect = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is Container && w.color == DrivePalette.amoledBlack,
        ),
      );
      expect(wipeRect.width, greaterThan(0));
      await tester.pumpAndSettle();
      expect(currentAppVersion, '1.2.0');
    },
  );

  testWidgets(
    'connection tabs slide directionally with overlapping enter/exit and morph hero icon',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 860));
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
      // Let ScreenTransition and StaggeredEnter settle before measuring rests.
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);

      final qrRestX = tester.getTopLeft(find.text('CAMERA VIEWFINDER')).dx;

      await tester.tap(find.text('MANUAL IP'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      // Both outgoing QR panel and incoming Manual panel overlap mid-glide:
      // forward navigation slides outgoing left (< qrRestX) and incoming in from right.
      expect(find.text('CAMERA VIEWFINDER'), findsOneWidget);
      expect(find.text('PC IP ADDRESS'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('CAMERA VIEWFINDER')).dx,
        lessThan(qrRestX),
      );

      final align = tester.widget<AnimatedAlign>(
        find.descendant(
          of: find.byType(SlidingPillRail),
          matching: find.byType(AnimatedAlign),
        ),
      );
      expect((align.alignment as Alignment).x, closeTo(1.0, 0.001));

      await tester.pump(const Duration(milliseconds: 420));
      expect(find.text('CAMERA VIEWFINDER'), findsNothing);
      expect(find.byIcon(Icons.lan_outlined), findsOneWidget);
      final manualRestX = tester.getTopLeft(find.text('PC IP ADDRESS')).dx;

      // Navigating backward (MANUAL IP -> SCAN QR) reverses slide direction.
      await tester.tap(find.text('SCAN QR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.text('PC IP ADDRESS'), findsOneWidget);
      expect(find.text('CAMERA VIEWFINDER'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('PC IP ADDRESS')).dx,
        greaterThan(manualRestX),
      );

      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'HUD mode changes smoothly glide pedals and animate entering/exiting steering controls',
    (tester) async {
      await pumpDriveScreen(tester, telemetry: DashboardTelemetry.demo());

      final gyroBrakeX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('brake-pedal')))
          .dx;

      // GYRO -> WHEEL: persistent BRAKE glides horizontally across screen
      // via AnimatedPositioned while touch-wheel springs in.
      await tester.tap(find.text('WHEEL'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));

      final midBrakeX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('brake-pedal')))
          .dx;
      expect(midBrakeX, greaterThan(gyroBrakeX));
      expect(find.byKey(const ValueKey<String>('touch-wheel')), findsOneWidget);

      await tester.pumpAndSettle();
      final settledWheelBrakeX = tester
          .getTopLeft(find.byKey(const ValueKey<String>('brake-pedal')))
          .dx;
      expect(settledWheelBrakeX, greaterThan(midBrakeX));

      // WHEEL -> BUTTONS: departing wheel animates out behind ExcludeSemantics
      // without colliding keys while HOLD LEFT/RIGHT spring in.
      await tester.tap(find.text('BUTTONS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(
        find.byKey(const ValueKey<String>('left-steer-button')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.arrow_back), findsWidgets);

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('touch-wheel')), findsNothing);
    },
  );

  testWidgets(
    'pairing screen warns cleanly when an active phone VPN intercepts LAN traffic',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DriveMotion.motionEnabled = false;
      addTearDown(() => DriveMotion.motionEnabled = true);

      var openedVpn = false;
      await tester.pumpWidget(
        MaterialApp(
          home: PairingPage(
            initialHost: '10.176.118.25',
            initialSessionId: 42,
            onConnect: (_) async => false,
            checkVpnActive: () async => true,
            onOpenVpnSettings: () => openedVpn = true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('vpn-warning-card')),
        findsOneWidget,
      );
      expect(find.text('VPN BLOCKING LOCAL WI-FI'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('vpn-settings-button')),
      );
      await tester.pump();
      expect(openedVpn, isTrue);
    },
  );

  testWidgets(
    'telemetry help badge appears when FH6 signal is missing, opens instructions, returns on OKAY, and hides once live',
    (tester) async {
      final stream = StreamController<DashboardTelemetry>();
      addTearDown(stream.close);
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: DriveScreen(
            telemetry: DashboardTelemetry.unavailable(),
            initialMode: SteeringMode.wheel,
            telemetryStream: stream.stream,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NO FH6 SIGNAL'), findsOneWidget);
      final helpBtn = find.byKey(
        const ValueKey<String>('telemetry-help-button'),
      );
      expect(helpBtn, findsOneWidget);

      await tester.tap(helpBtn);
      await tester.pumpAndSettle();
      expect(find.text('ENABLE FH6 TELEMETRY'), findsOneWidget);
      expect(find.textContaining('20127'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('telemetry-help-okay-button')),
      );
      await tester.pumpAndSettle();

      // Dismissing returns straight to the active WHEEL HUD.
      expect(find.text('ENABLE FH6 TELEMETRY'), findsNothing);
      expect(find.byKey(const ValueKey<String>('touch-wheel')), findsOneWidget);

      // Once live telemetry arrives, the help badge hides automatically.
      stream.add(
        DashboardTelemetry(
          rpm: 5400,
          maxRpm: 8000,
          gear: '4',
          speedKph: 148,
          isLive: true,
          isDemo: false,
          miniMap: MiniMapState.unavailable(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('TELEMETRY LIVE'), findsOneWidget);
      expect(helpBtn, findsNothing);
    },
  );
}
