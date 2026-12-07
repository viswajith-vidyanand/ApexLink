import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/control_session.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';

final class _RecordingSink implements ControlFrameSink {
  final frames = <ControlFrame>[];
  @override
  void send(ControlFrame frame) => frames.add(frame);
  @override
  void close() {}
}

void main() {
  test(
    'DriveSettings persists and recovers cleanly from corrupt files',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'src-mobile-settings-',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/settings.json');
      final store = FileDriveSettingsStore(file: file);

      final initial = await store.load();
      expect(initial.host, '127.0.0.1');
      expect(initial.sessionId, 42);
      expect(initial.hapticsEnabled, isTrue);

      final custom = DriveSettings(
        host: '192.168.1.55',
        sessionId: 1337,
        steeringMode: SteeringMode.wheel,
        swapSides: true,
        tiltAxis: TiltAxis.wheelXY,
        invertSteering: true,
        fullLockDegrees: 60,
        deadZoneDegrees: 1.5,
        nextSequence: 900,
        hapticsEnabled: false,
        deckSlots: DeckPreset.driftManual.slots,
      );
      await store.save(custom);

      final loaded = await store.load();
      expect(loaded.host, '192.168.1.55');
      expect(loaded.sessionId, 1337);
      expect(loaded.steeringMode, SteeringMode.wheel);
      expect(loaded.swapSides, isTrue);
      expect(loaded.tiltAxis, TiltAxis.wheelXY);
      expect(loaded.invertSteering, isTrue);
      expect(loaded.fullLockDegrees, 60);
      expect(loaded.deadZoneDegrees, 1.5);
      expect(loaded.nextSequence, 900);
      expect(loaded.hapticsEnabled, isFalse);
      expect(
        loaded.deckSlots.map((s) => s.label),
        DeckPreset.driftManual.slots.map((s) => s.label),
      );

      await file.writeAsString('{broken json');
      final recovered = await store.load();
      expect(recovered.host, '127.0.0.1');
    },
  );

  test(
    'DriveSettings.fromJson is type-safe for tiltAxis and deck slot fields',
    () {
      expect(
        DriveSettings.fromJson(<String, dynamic>{'tiltAxis': 123}).tiltAxis,
        TiltAxis.wheelXY,
      );
      expect(
        DriveSettings.fromJson(<String, dynamic>{'tiltAxis': true}).tiltAxis,
        TiltAxis.wheelXY,
      );
      expect(
        DriveSettings.fromJson(<String, dynamic>{'tiltAxis': 'wheelXY'})
            .tiltAxis,
        TiltAxis.wheelXY,
      );
      // Legacy stored rollXZ (the old pitch-based default) migrates to the
      // landscape wheel-roll axis.
      expect(
        DriveSettings.fromJson(<String, dynamic>{'tiltAxis': 'rollXZ'})
            .tiltAxis,
        TiltAxis.wheelXY,
      );
      expect(
        DriveSettings.fromJson(<String, dynamic>{'deadZoneDegrees': 0.5})
            .deadZoneDegrees,
        1.5,
      );
      expect(
        DriveSettings.fromJson(<String, dynamic>{
          'deckSlots': <Object?>[
            <String, dynamic>{'id': 's1', 'label': 'A', 'button': 42},
          ],
        }).deckSlots,
        DeckPreset.horizonRace.slots,
      );
    },
  );

  test('DriveSettings.fromJson bounds parsed deckSlots to at most eight', () {
    final loaded = DriveSettings.fromJson(<String, dynamic>{
      'deckSlots': <Object?>[
        for (var i = 1; i <= 10; i++)
          <String, dynamic>{'id': 's$i', 'label': 'SLOT $i', 'button': 'a'},
      ],
    });
    expect(loaded.deckSlots, hasLength(8));
    expect(loaded.deckSlots.map((slot) => slot.label), <String>[
      'SLOT 1',
      'SLOT 2',
      'SLOT 3',
      'SLOT 4',
      'SLOT 5',
      'SLOT 6',
      'SLOT 7',
      'SLOT 8',
    ]);
  });

  test('FileDriveSettingsStore serializes concurrent saves and leaves no temp file', () async {
    final tempDir = await Directory.systemTemp.createTemp('src-mobile-atomic-');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/settings.json');
    final store = FileDriveSettingsStore(file: file);

    await store.save(DriveSettings(host: '192.168.1.10'));
    await Future.wait(<Future<void>>[
      store.save(DriveSettings(host: '192.168.1.11')),
      store.save(DriveSettings(host: '192.168.1.12')),
      store.save(DriveSettings(host: '192.168.1.13')),
    ]);

    final loaded = await store.load();
    expect(loaded.host, '192.168.1.13');

    final entries = await tempDir
        .list()
        .map((entity) => entity.uri.pathSegments.last)
        .toList();
    expect(entries, <String>['settings.json']);
    final decoded =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(decoded['host'], '192.168.1.13');
  });

  test('ControlSession continues sequence and sends buttons immediately once started', () {
    final sink = _RecordingSink();
    final session = ControlSession(
      sink: sink,
      sessionId: 42,
      initialSequence: 500,
      updateInterval: const Duration(seconds: 10),
    );
    addTearDown(session.close);

    session.start();
    expect(sink.frames.first.sequence, 500);

    session.updateButtons(XboxButton.a.bitMask | XboxButton.b.bitMask);
    expect(sink.frames.last.sequence, 501);
    expect(sink.frames.last.buttons, 0x3000);
    expect(session.nextSequence, 502);
  });
}
