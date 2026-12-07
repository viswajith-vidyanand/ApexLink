import 'dart:typed_data';
import 'dart:ui';

enum MiniMapKind { trail, capture }

final class MiniMapState {
  const MiniMapState({
    required this.kind,
    required this.points,
    required this.visible,
    required this.isDemo,
    this.captureBytes,
  });

  factory MiniMapState.demoTrail() => const MiniMapState(
    kind: MiniMapKind.trail,
    points: <Offset>[
      Offset(0.08, 0.82),
      Offset(0.18, 0.66),
      Offset(0.31, 0.72),
      Offset(0.44, 0.48),
      Offset(0.57, 0.54),
      Offset(0.67, 0.31),
      Offset(0.84, 0.19),
    ],
    visible: true,
    isDemo: true,
  );

  factory MiniMapState.capture(Uint8List bytes) => MiniMapState(
    kind: MiniMapKind.capture,
    points: const <Offset>[],
    visible: bytes.isNotEmpty,
    isDemo: false,
    captureBytes: bytes,
  );

  factory MiniMapState.unavailable() => const MiniMapState(
    kind: MiniMapKind.trail,
    points: <Offset>[],
    visible: false,
    isDemo: false,
  );

  final MiniMapKind kind;
  final List<Offset> points;
  final bool visible;
  final bool isDemo;
  final Uint8List? captureBytes;
}

final class DashboardTelemetry {
  const DashboardTelemetry({
    required this.rpm,
    required this.maxRpm,
    required this.gear,
    required this.speedKph,
    required this.isLive,
    required this.isDemo,
    this.isStale = false,
    this.hasSignal = true,
    this.slip,
    this.handbrake,
    this.lights,
    this.fuel,
    required this.miniMap,
  });

  factory DashboardTelemetry.demo() => DashboardTelemetry(
    rpm: 6850,
    maxRpm: 8000,
    gear: '4',
    speedKph: 186,
    isLive: false,
    isDemo: true,
    slip: null,
    handbrake: null,
    lights: null,
    fuel: null,
    miniMap: MiniMapState.demoTrail(),
  );

  factory DashboardTelemetry.unavailable() => DashboardTelemetry(
    rpm: null,
    maxRpm: null,
    gear: null,
    speedKph: null,
    isLive: false,
    isDemo: false,
    hasSignal: false,
    slip: null,
    handbrake: null,
    lights: null,
    fuel: null,
    miniMap: MiniMapState.unavailable(),
  );

  final double? rpm;
  final double? maxRpm;
  final String? gear;
  final double? speedKph;
  final bool isLive;
  final bool isDemo;
  final bool isStale;

  /// False when the bridge has not received any FH6 Data Out packets yet
  /// (distinct from paused/not-racing, where packets flow but values idle).
  final bool hasSignal;
  final bool? slip;
  final bool? handbrake;
  final bool? lights;
  final double? fuel;
  final MiniMapState miniMap;

  DashboardTelemetry copyWith({
    bool? lights,
    bool clearLights = false,
    MiniMapState? miniMap,
  }) {
    return DashboardTelemetry(
      rpm: rpm,
      maxRpm: maxRpm,
      gear: gear,
      speedKph: speedKph,
      isLive: isLive,
      isDemo: isDemo,
      isStale: isStale,
      hasSignal: hasSignal,
      slip: slip,
      handbrake: handbrake,
      lights: clearLights ? null : (lights ?? this.lights),
      fuel: fuel,
      miniMap: miniMap ?? this.miniMap,
    );
  }
}
