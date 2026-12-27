import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/control_session.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/data/game_state_client.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/game_switch_overlay.dart';

final class _RecordingSink implements ControlFrameSink {
  int sendCount = 0;
  ControlFrame? last;
  bool closed = false;

  @override
  void send(ControlFrame frame) {
    sendCount++;
    last = frame;
  }

  @override
  void close() => closed = true;
}

final class _Harness {
  _Harness({DriveSettings? initialSettings})
    : store = MemoryDriveSettingsStore(initialSettings);

  final StreamController<GameStateMessage> gameStates =
      StreamController<GameStateMessage>.broadcast();
  final MemoryDriveSettingsStore store;
  final _RecordingSink sink = _RecordingSink();
  int sessionConnectCalls = 0;

  Future<ControlSession> connect({
    required String host,
    required int sessionId,
    required int initialSequence,
  }) async {
    sessionConnectCalls++;
    return ControlSession(
      sink: sink,
      sessionId: sessionId,
      initialSequence: initialSequence,
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    SteeringMode initialMode = SteeringMode.buttons,
  }) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DriveScreen(
          telemetry: DashboardTelemetry.unavailable(),
          initialMode: initialMode,
          gameStateStream: gameStates.stream,
          controlSessionConnector: connect,
          settingsStore: store,
          enableMapCapture: false,
          startWithPairing: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Enters host + session and finishes the real socket work, stopping right
  /// after the connected banner appears (before its 800 ms enter timer fires).
  Future<void> connectUntilBanner(WidgetTester tester) async {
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
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
  }

  /// Connects and lets the connected banner hand off to post-pairing entry.
  Future<void> connectAndEnter(WidgetTester tester) async {
    await connectUntilBanner(tester);
    await tester.pump(const Duration(milliseconds: 850));
    await tester.pump();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await gameStates.close();
  }
}

GameStateMessage _gameState(Game game, {int sessionId = 42}) {
  return GameStateMessage(
    gameId: GameRegistry.bridgeIdFor(game),
    game: game,
    sessionId: sessionId,
    displayName: game.displayName,
  );
}

Future<void> _flushRealSockets(WidgetTester tester) async {
  // Rebind closes the old telemetry socket and binds the new one. Real IO
  // futures only progress inside runAsync, with pump() flushing microtasks.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'auto-detects the running game on connect and opens its HUD without the picker',
    (tester) async {
      DriveMotion.motionEnabled = true;
      addTearDown(() => DriveMotion.motionEnabled = true);
      final harness = _Harness();

      await harness.pump(tester);
      await harness.connectUntilBanner(tester);

      // The bridge's game_state usually lands while the connected banner is
      // still playing. It must be remembered for the entry hand-off.
      harness.gameStates.add(_gameState(Game.sekiro));
      await tester.pump();
      expect(find.byType(GameDetectOverlay), findsNothing);
      expect(find.text('Choose your game'), findsNothing);

      await tester.pump(const Duration(milliseconds: 850));
      await _flushRealSockets(tester);

      // Sekiro was selected automatically with its sword-slash interstitial,
      // never showing the manual picker or the detection veil.
      expect(find.text('Choose your game'), findsNothing);
      expect(find.byType(GameDetectOverlay), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('game-transition-sekiro')),
        findsOneWidget,
      );
      expect(find.byType(GameTransitionOverlay), findsOneWidget);
      expect((await harness.store.load()).game, Game.sekiro);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      await tester.pumpAndSettle();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);

      // A future game id from a newer bridge is ignored without breaking the
      // live HUD or control session.
      harness.gameStates.add(
        const GameStateMessage(
          gameId: 'armored-core-6',
          game: null,
          sessionId: 42,
          displayName: 'Armored Core VI',
        ),
      );
      await tester.pump();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);
      expect(find.text('Choose your game'), findsNothing);
      expect(harness.sink.closed, isFalse);

      // Stale game_state from another session must not switch the HUD.
      harness.gameStates.add(_gameState(Game.fh6, sessionId: 99));
      await tester.pump();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);
      expect((await harness.store.load()).game, Game.sekiro);

      await harness.dispose(tester);
    },
  );

  testWidgets(
    'game detected during the grace window replaces the detecting veil with its HUD',
    (tester) async {
      DriveMotion.motionEnabled = true;
      addTearDown(() => DriveMotion.motionEnabled = true);
      final harness = _Harness();

      await harness.pump(tester);
      await harness.connectAndEnter(tester);

      expect(find.byType(GameDetectOverlay), findsOneWidget);
      expect(find.text('Choose your game'), findsNothing);

      harness.gameStates.add(_gameState(Game.fh6));
      await tester.pump();

      expect(find.byType(GameDetectOverlay), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('game-transition-fh6')),
        findsOneWidget,
      );
      expect(find.text('Choose your game'), findsNothing);

      await tester.pumpAndSettle();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · FH6'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('brake-pedal')), findsOneWidget);

      await harness.dispose(tester);
    },
  );

  testWidgets(
    'live game switches play each game transition while keeping one control session',
    (tester) async {
      DriveMotion.motionEnabled = true;
      addTearDown(() => DriveMotion.motionEnabled = true);
      final harness = _Harness();

      await harness.pump(tester);
      await harness.connectUntilBanner(tester);
      harness.gameStates.add(_gameState(Game.fh6));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 850));

      // Entering Forza plays the racing wipe interstitial.
      expect(find.text('Choose your game'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('game-transition-fh6')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.text('ApexLink · FH6'), findsOneWidget);

      final sessionCountBefore = harness.sessionConnectCalls;
      final sinkClosedBefore = harness.sink.closed;
      expect(sessionCountBefore, 1);
      expect(sinkClosedBefore, isFalse);

      // Same-game heartbeat is a no-op.
      harness.gameStates.add(_gameState(Game.fh6));
      await tester.pump();
      expect(find.byType(GameTransitionOverlay), findsNothing);

      final sendsBeforeSwitch = harness.sink.sendCount;

      // Forza → Sekiro: slash transition, telemetry rebind, control stays up.
      harness.gameStates.add(_gameState(Game.sekiro));
      await tester.pump();
      await _flushRealSockets(tester);

      expect(
        find.byKey(const ValueKey<String>('game-transition-sekiro')),
        findsOneWidget,
      );
      expect((await harness.store.load()).game, Game.sekiro);
      expect(harness.sessionConnectCalls, sessionCountBefore);
      expect(harness.sink.closed, isFalse);
      // The periodic control stream keeps transmitting across the rebind.
      await tester.pump(const Duration(milliseconds: 25));
      expect(harness.sink.sendCount, greaterThan(sendsBeforeSwitch));

      await tester.pumpAndSettle();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);

      // Controls still drive the original session after the switch.
      final rightSteer = find.byKey(
        const ValueKey<String>('right-steer-button'),
      );
      expect(rightSteer, findsOneWidget);
      final gesture = await tester.startGesture(tester.getCenter(rightSteer));
      await tester.pump(const Duration(milliseconds: 25));
      expect(harness.sink.last?.steering, 1.0);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);
      await gesture.up();
      await tester.pump();

      // Sekiro → Forza: equivalent racing wipe on the way back.
      harness.gameStates.add(_gameState(Game.fh6));
      await tester.pump();
      await _flushRealSockets(tester);

      expect(
        find.byKey(const ValueKey<String>('game-transition-fh6')),
        findsOneWidget,
      );
      expect((await harness.store.load()).game, Game.fh6);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      await tester.pumpAndSettle();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · FH6'), findsOneWidget);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      // A transient "no game" blip followed by the same game keeps the HUD
      // and does not replay the interstitial.
      harness.gameStates.add(
        const GameStateMessage(gameId: null, game: null, sessionId: 42),
      );
      await tester.pump();
      harness.gameStates.add(_gameState(Game.fh6));
      await tester.pump();
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · FH6'), findsOneWidget);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      await harness.dispose(tester);
    },
  );

  testWidgets(
    'explicit no-game state before the banner finishes opens the picker immediately',
    (tester) async {
      addTearDown(() => DriveMotion.motionEnabled = true);
      final harness = _Harness();

      await harness.pump(tester);
      await harness.connectUntilBanner(tester);
      harness.gameStates.add(
        const GameStateMessage(gameId: null, game: null, sessionId: 42),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 850));
      await tester.pumpAndSettle();

      expect(find.byType(GameDetectOverlay), findsNothing);
      expect(find.text('Choose your game'), findsOneWidget);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      await harness.dispose(tester);
    },
  );

  testWidgets(
    'falls back to the manual picker after grace and auto-picks a game started while it is open',
    (tester) async {
      addTearDown(() => DriveMotion.motionEnabled = true);
      final harness = _Harness();

      await harness.pump(tester);
      await harness.connectAndEnter(tester);

      expect(find.byType(GameDetectOverlay), findsOneWidget);
      expect(find.text('Choose your game'), findsNothing);

      // Stale session, "no game", and unknown game ids all keep waiting for
      // the bridge's first usable answer instead of popping the picker early.
      harness.gameStates.add(_gameState(Game.sekiro, sessionId: 77));
      harness.gameStates.add(
        const GameStateMessage(gameId: null, game: null, sessionId: 42),
      );
      harness.gameStates.add(
        const GameStateMessage(
          gameId: 'unknown-title',
          game: null,
          sessionId: 42,
        ),
      );
      await tester.pump();
      expect(find.byType(GameDetectOverlay), findsOneWidget);
      expect(find.text('Choose your game'), findsNothing);

      // Grace expires with no supported game reported → manual picker.
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(find.byType(GameDetectOverlay), findsNothing);
      expect(find.text('Choose your game'), findsOneWidget);

      // App-owned motion opt-out: the HUD switches instantly without an
      // interstitial once the game launches while the picker is open.
      DriveMotion.motionEnabled = false;

      // A game launching while the picker is open auto-selects and enters.
      harness.gameStates.add(_gameState(Game.sekiro));
      await tester.pump();
      await _flushRealSockets(tester);
      await tester.pumpAndSettle();

      expect(find.text('Choose your game'), findsNothing);
      expect(find.byType(GameTransitionOverlay), findsNothing);
      expect(find.text('ApexLink · SEKIRO'), findsOneWidget);
      expect((await harness.store.load()).game, Game.sekiro);
      expect(harness.sessionConnectCalls, 1);
      expect(harness.sink.closed, isFalse);

      await harness.dispose(tester);
    },
  );
}
