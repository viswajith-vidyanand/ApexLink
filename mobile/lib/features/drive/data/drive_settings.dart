import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/hud_layout.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';

final class DriveSettings {
  DriveSettings({
    this.host = '127.0.0.1',
    this.sessionId = 42,
    this.steeringMode = SteeringMode.gyro,
    this.swapSides = false,
    this.tiltAxis = TiltAxis.wheelXY,
    this.invertSteering = false,
    this.fullLockDegrees = 45,
    this.deadZoneDegrees = 1.5,
    this.nextSequence = 0,
    this.motionEnabled = true,
    this.hapticsEnabled = true,
    this.hapticGearShift = true,
    this.exponentialThrottle = false,
    this.shiftRedlineRpm = 0,
    this.autoReconnect = true,
    this.keepScreenAwake = true,
    this.hasPairedHost = false,
    List<DeckSlot>? deckSlots,
    Map<String, List<HudLayoutItem>>? hudLayouts,
  }) : deckSlots = List<DeckSlot>.unmodifiable(
         deckSlots ?? DeckPreset.horizonRace.slots,
       ),
       hudLayouts = _initialLayouts(hudLayouts, swapSides);

  static Map<String, List<HudLayoutItem>> _initialLayouts(
    Map<String, List<HudLayoutItem>>? provided,
    bool swapSides,
  ) {
    final base = provided == null
        ? HudLayoutDefaults.copy()
        : <String, List<HudLayoutItem>>{
            for (final entry in provided.entries)
              entry.key: <HudLayoutItem>[
                for (final item in entry.value)
                  HudLayoutItem(
                    id: item.id,
                    x: item.x,
                    y: item.y,
                    w: item.w,
                    h: item.h,
                    scale: item.scale,
                    opacity: item.opacity,
                  ),
              ],
          };
    final effective = provided == null && swapSides
        ? HudLayoutDefaults.mirrored(base)
        : base;
    return Map<String, List<HudLayoutItem>>.unmodifiable(
      <String, List<HudLayoutItem>>{
        for (final entry in effective.entries)
          entry.key: List<HudLayoutItem>.unmodifiable(entry.value),
      },
    );
  }

  final String host;
  final int sessionId;
  final SteeringMode steeringMode;
  final bool swapSides;
  final TiltAxis tiltAxis;
  final bool invertSteering;
  final double fullLockDegrees;
  final double deadZoneDegrees;
  final int nextSequence;

  /// Master switch for UI motion (slider springs, tab morphs, HUD gear
  /// pops). On by default; opt-out is explicit, never a device setting.
  final bool motionEnabled;

  /// Master switch for all controller haptics (gear shift, button
  /// presses, pedal lock/full-lock clicks, connect/mode feedback).
  final bool hapticsEnabled;
  final bool hapticGearShift;
  final bool exponentialThrottle;

  /// Absolute RPM for the SHIFT indicator; 0 = auto (80% of max RPM).
  final int shiftRedlineRpm;
  final bool autoReconnect;
  final bool keepScreenAwake;

  /// True after at least one successful connection; gates auto-reconnect.
  final bool hasPairedHost;
  final List<DeckSlot> deckSlots;
  final Map<String, List<HudLayoutItem>> hudLayouts;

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
    bool? motionEnabled,
    bool? hapticsEnabled,
    bool? hapticGearShift,
    bool? exponentialThrottle,
    int? shiftRedlineRpm,
    bool? autoReconnect,
    bool? keepScreenAwake,
    bool? hasPairedHost,
    List<DeckSlot>? deckSlots,
    Map<String, List<HudLayoutItem>>? hudLayouts,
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
      motionEnabled: motionEnabled ?? this.motionEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      hapticGearShift: hapticGearShift ?? this.hapticGearShift,
      exponentialThrottle: exponentialThrottle ?? this.exponentialThrottle,
      shiftRedlineRpm: shiftRedlineRpm ?? this.shiftRedlineRpm,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      hasPairedHost: hasPairedHost ?? this.hasPairedHost,
      deckSlots: deckSlots ?? this.deckSlots,
      hudLayouts: hudLayouts ?? this.hudLayouts,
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
    'motionEnabled': motionEnabled,
    'hapticsEnabled': hapticsEnabled,
    'hapticGearShift': hapticGearShift,
    'exponentialThrottle': exponentialThrottle,
    'shiftRedlineRpm': shiftRedlineRpm,
    'autoReconnect': autoReconnect,
    'keepScreenAwake': keepScreenAwake,
    'hasPairedHost': hasPairedHost,
    'deckSlots': deckSlots.map((slot) => slot.toJson()).toList(),
    'hudLayouts': <String, Object?>{
      for (final entry in hudLayouts.entries)
        entry.key: entry.value.map((item) => item.toJson()).toList(),
    },
  };

  static DriveSettings fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return DriveSettings();

    final hostRaw = raw['host'];
    final host =
        hostRaw is String &&
            InternetAddress.tryParse(hostRaw.trim())?.type ==
                InternetAddressType.IPv4
        ? hostRaw.trim()
        : '127.0.0.1';

    final sessionRaw = raw['sessionId'];
    final sessionId =
        sessionRaw is int && sessionRaw >= 1 && sessionRaw <= 0xFFFFFFFF
        ? sessionRaw
        : 42;

    final modeName = raw['steeringMode'];
    final steeringMode = SteeringMode.values.firstWhere(
      (mode) => mode.name == modeName,
      orElse: () => SteeringMode.gyro,
    );

    final fullLockRaw = raw['fullLockDegrees'];
    final fullLockDegrees =
        fullLockRaw is num &&
            fullLockRaw.isFinite &&
            fullLockRaw >= 20 &&
            fullLockRaw <= 90
        ? fullLockRaw.toDouble()
        : 45.0;

    final deadZoneRaw = raw['deadZoneDegrees'];
    // Values below 1° came from the old jitter-prone default; migrate them
    // to the stable 1.5° dead zone. Explicit user choices >= 1° are kept.
    final deadZoneDegrees =
        deadZoneRaw is num &&
            deadZoneRaw.isFinite &&
            deadZoneRaw >= 0 &&
            deadZoneRaw <= 10
        ? (deadZoneRaw.toDouble() < 1.0 ? 1.5 : deadZoneRaw.toDouble())
        : 1.5;

    final seqRaw = raw['nextSequence'];
    final nextSequence = seqRaw is int && seqRaw >= 0 && seqRaw <= 0xFFFFFFFF
        ? seqRaw
        : 0;

    final rawSlots = raw['deckSlots'];
    final parsedSlots = <DeckSlot>[];
    if (rawSlots is List) {
      for (final item in rawSlots) {
        if (parsedSlots.length >= 8) break;
        final slot = DeckSlot.fromJson(item);
        if (slot != null) parsedSlots.add(slot);
      }
    }

    final tiltAxisRaw = raw['tiltAxis'];

    final redlineRaw = raw['shiftRedlineRpm'];
    final shiftRedlineRpm = redlineRaw is num && redlineRaw.isFinite
        ? redlineRaw.toInt().clamp(0, 20000)
        : 0;

    final rawLayouts = raw['hudLayouts'];
    final parsedLayouts = <String, List<HudLayoutItem>>{};
    if (rawLayouts is Map<String, dynamic>) {
      for (final mode in SteeringMode.values) {
        final rawItems = rawLayouts[mode.name];
        if (rawItems is List) {
          final items = <HudLayoutItem>[
            for (final entry in rawItems) ?HudLayoutItem.fromJson(entry),
          ];
          if (items.isNotEmpty) parsedLayouts[mode.name] = items;
        }
      }
    }

    return DriveSettings(
      host: host,
      sessionId: sessionId,
      steeringMode: steeringMode,
      swapSides: raw['swapSides'] == true,
      // Migrate the legacy rollXZ default: stored rollXZ values came from
      // the old pitch-based default, which feels erratic with a landscape
      // wheel grip. Users can re-select FLAT TILT in settings if wanted.
      tiltAxis: (tiltAxisRaw is String && tiltAxisRaw != 'rollXZ')
          ? TiltAxis.fromName(tiltAxisRaw)
          : TiltAxis.wheelXY,
      invertSteering: raw['invertSteering'] == true,
      fullLockDegrees: fullLockDegrees,
      deadZoneDegrees: deadZoneDegrees,
      nextSequence: nextSequence,
      motionEnabled: raw['motionEnabled'] != false,
      hapticsEnabled: raw['hapticsEnabled'] != false,
      hapticGearShift: raw['hapticGearShift'] != false,
      exponentialThrottle: raw['exponentialThrottle'] == true,
      shiftRedlineRpm: shiftRedlineRpm,
      autoReconnect: raw['autoReconnect'] != false,
      keepScreenAwake: raw['keepScreenAwake'] != false,
      hasPairedHost: raw['hasPairedHost'] == true,
      deckSlots: parsedSlots.isEmpty ? null : parsedSlots,
      hudLayouts: parsedLayouts.isEmpty ? null : parsedLayouts,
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
  FileDriveSettingsStore({
    File? file,
    Future<Directory> Function()? supportDirectoryProvider,
  }) : _explicitFile = file,
       _supportDirectoryProvider =
           supportDirectoryProvider ?? getApplicationSupportDirectory;

  final File? _explicitFile;
  final Future<Directory> Function() _supportDirectoryProvider;

  Future<File>? _resolvedFile;
  Future<void> _pendingSave = Future<void>.value();
  int _tempCounter = 0;

  Future<File> _targetFile() {
    final explicit = _explicitFile;
    if (explicit != null) return Future<File>.value(explicit);
    return _resolvedFile ??= _resolveDefaultFile();
  }

  Future<File> _resolveDefaultFile() async {
    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return File('$localAppData\\SimRacingController\\mobile-settings.json');
      }
    }
    final support = await _supportDirectoryProvider();
    return File(
      '${support.path}${Platform.pathSeparator}SimRacingController'
      '${Platform.pathSeparator}mobile-settings.json',
    );
  }

  @override
  Future<DriveSettings> load() async {
    try {
      final file = await _targetFile();
      if (!await file.exists()) return DriveSettings();
      final text = await file.readAsString();
      return DriveSettings.fromJson(jsonDecode(text));
    } on Object {
      return DriveSettings();
    }
  }

  @override
  Future<void> save(DriveSettings settings) {
    final job = _pendingSave.then((_) => _writeAtomically(settings));
    _pendingSave = job.then((_) {}, onError: (Object _) {});
    return job;
  }

  Future<void> _writeAtomically(DriveSettings settings) async {
    File? temp;
    try {
      final file = await _targetFile();
      await file.parent.create(recursive: true);
      temp = File('${file.path}.${_tempCounter++}.tmp');
      await temp.writeAsString(jsonEncode(settings.toJson()), flush: true);
      try {
        await temp.rename(file.path);
      } on FileSystemException {
        if (await file.exists()) await file.delete();
        await temp.rename(file.path);
      }
    } on Object {
      // Persistence failures degrade gracefully without blocking driving controls.
    } finally {
      try {
        if (temp != null && await temp.exists()) {
          await temp.delete();
        }
      } on Object {
        // Best-effort cleanup of the serialized temp file.
      }
    }
  }
}
