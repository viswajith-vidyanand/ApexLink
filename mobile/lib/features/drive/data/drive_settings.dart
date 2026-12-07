import 'dart:convert';
import 'dart:io';

import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';

final class DriveSettings {
  DriveSettings({
    this.host = '127.0.0.1',
    this.sessionId = 42,
    this.steeringMode = SteeringMode.gyro,
    this.swapSides = false,
    this.tiltAxis = TiltAxis.rollXZ,
    this.invertSteering = false,
    this.fullLockDegrees = 45,
    this.deadZoneDegrees = 0.5,
    this.nextSequence = 0,
    List<DeckSlot>? deckSlots,
  }) : deckSlots = List<DeckSlot>.unmodifiable(
         deckSlots ?? DeckPreset.horizonRace.slots,
       );

  final String host;
  final int sessionId;
  final SteeringMode steeringMode;
  final bool swapSides;
  final TiltAxis tiltAxis;
  final bool invertSteering;
  final double fullLockDegrees;
  final double deadZoneDegrees;
  final int nextSequence;
  final List<DeckSlot> deckSlots;

  DriveSettings copyWith({
    String? host,
    int? sessionId,
    SteeringMode? steeringMode,
    bool? swapSides,
    TiltAxis? tiltAxis,
    bool? invertSteering,
    double? fullLockDegrees,
    double? deadZoneDegrees,
    int? nextSequence,
    List<DeckSlot>? deckSlots,
  }) {
    return DriveSettings(
      host: host ?? this.host,
      sessionId: sessionId ?? this.sessionId,
      steeringMode: steeringMode ?? this.steeringMode,
      swapSides: swapSides ?? this.swapSides,
      tiltAxis: tiltAxis ?? this.tiltAxis,
      invertSteering: invertSteering ?? this.invertSteering,
      fullLockDegrees: fullLockDegrees ?? this.fullLockDegrees,
      deadZoneDegrees: deadZoneDegrees ?? this.deadZoneDegrees,
      nextSequence: nextSequence ?? this.nextSequence,
      deckSlots: deckSlots ?? this.deckSlots,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'host': host,
    'sessionId': sessionId,
    'steeringMode': steeringMode.name,
    'swapSides': swapSides,
    'tiltAxis': tiltAxis.name,
    'invertSteering': invertSteering,
    'fullLockDegrees': fullLockDegrees,
    'deadZoneDegrees': deadZoneDegrees,
    'nextSequence': nextSequence,
    'deckSlots': deckSlots.map((slot) => slot.toJson()).toList(),
  };

  static DriveSettings fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return DriveSettings();

    final hostRaw = raw['host'];
    final host = hostRaw is String &&
            InternetAddress.tryParse(hostRaw.trim())?.type ==
                InternetAddressType.IPv4
        ? hostRaw.trim()
        : '127.0.0.1';

    final sessionRaw = raw['sessionId'];
    final sessionId = sessionRaw is int &&
            sessionRaw >= 1 &&
            sessionRaw <= 0xFFFFFFFF
        ? sessionRaw
        : 42;

    final modeName = raw['steeringMode'];
    final steeringMode = SteeringMode.values.firstWhere(
      (mode) => mode.name == modeName,
      orElse: () => SteeringMode.gyro,
    );

    final fullLockRaw = raw['fullLockDegrees'];
    final fullLockDegrees = fullLockRaw is num &&
            fullLockRaw.isFinite &&
            fullLockRaw >= 20 &&
            fullLockRaw <= 90
        ? fullLockRaw.toDouble()
        : 45.0;

    final deadZoneRaw = raw['deadZoneDegrees'];
    final deadZoneDegrees = deadZoneRaw is num &&
            deadZoneRaw.isFinite &&
            deadZoneRaw >= 0 &&
            deadZoneRaw <= 10
        ? deadZoneRaw.toDouble()
        : 0.5;

    final seqRaw = raw['nextSequence'];
    final nextSequence = seqRaw is int && seqRaw >= 0 && seqRaw <= 0xFFFFFFFF
        ? seqRaw
        : 0;

    final rawSlots = raw['deckSlots'];
    final parsedSlots = <DeckSlot>[];
    if (rawSlots is List) {
      for (final item in rawSlots) {
        final slot = DeckSlot.fromJson(item);
        if (slot != null) parsedSlots.add(slot);
      }
    }

    return DriveSettings(
      host: host,
      sessionId: sessionId,
      steeringMode: steeringMode,
      swapSides: raw['swapSides'] == true,
      tiltAxis: TiltAxis.fromName(raw['tiltAxis'] as String?),
      invertSteering: raw['invertSteering'] == true,
      fullLockDegrees: fullLockDegrees,
      deadZoneDegrees: deadZoneDegrees,
      nextSequence: nextSequence,
      deckSlots: parsedSlots.isEmpty ? null : parsedSlots,
    );
  }
}

abstract interface class DriveSettingsStore {
  Future<DriveSettings> load();
  Future<void> save(DriveSettings settings);
}

final class MemoryDriveSettingsStore implements DriveSettingsStore {
  MemoryDriveSettingsStore([DriveSettings? initial])
    : _settings = initial ?? DriveSettings();

  DriveSettings _settings;

  @override
  Future<DriveSettings> load() async => _settings;

  @override
  Future<void> save(DriveSettings settings) async {
    _settings = settings;
  }
}

final class FileDriveSettingsStore implements DriveSettingsStore {
  FileDriveSettingsStore({File? file}) : _file = file ?? _defaultFile();

  final File _file;

  static File _defaultFile() {
    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return File('$localAppData\\SimRacingController\\mobile-settings.json');
      }
    }
    return File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'sim_racing_controller_settings.json',
    );
  }

  @override
  Future<DriveSettings> load() async {
    try {
      if (!await _file.exists()) return DriveSettings();
      final text = await _file.readAsString();
      return DriveSettings.fromJson(jsonDecode(text));
    } on Object {
      return DriveSettings();
    }
  }

  @override
  Future<void> save(DriveSettings settings) async {
    try {
      await _file.parent.create(recursive: true);
      await _file.writeAsString(jsonEncode(settings.toJson()));
    } on Object {
      // Persistence failures degrade gracefully without blocking driving controls.
    }
  }
}
