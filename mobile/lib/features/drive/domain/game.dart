// Abstract representation of a supported game with telemetry capabilities.

import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:sim_racing_controller/features/drive/data/fh6_telemetry_client.dart';
import 'package:sim_racing_controller/features/drive/data/sekiro_telemetry_client.dart';
import 'package:sim_racing_controller/features/drive/data/telemetry_json_parser.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';

/// Supported games with telemetry integration.
enum Game {
  /// Forza Horizon 6 (uses UDP telemetry on port 20127/20127)
  fh6,

  /// Sekiro: Shadows Die Twice (requires external telemetry source)
  sekiro,
}

extension GameTelemetryX on Game {
  /// Configuration bundle for this game's telemetry + HUD metadata.
  GameTelemetryConfig get config => switch (this) {
    Game.fh6 => const Fh6TelemetryConfig(),
    Game.sekiro => const SekiroTelemetryConfig(),
  };

  String get displayName => config.displayName;

  String get shortCode => config.shortCode;
}

/// Maps canonical bridge game ids to supported [Game] values.
///
/// Unknown ids are tolerated and returned as null so a newer bridge can run
/// against an older phone build without breaking auto-detection.
abstract final class GameRegistry {
  static const String fh6BridgeId = 'fh6';
  static const String sekiroBridgeId = 'sekiro';

  static Game? fromBridgeId(String? bridgeId) {
    final normalized = bridgeId?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    for (final game in Game.values) {
      if (game.name == normalized) return game;
    }
    return null;
  }

  static String bridgeIdFor(Game game) => game.name;

  static String? displayNameForBridgeId(String? bridgeId) {
    final game = fromBridgeId(bridgeId);
    if (game != null) return game.displayName;
    final trimmed = bridgeId?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

/// Configuration for a specific game's telemetry integration.
abstract class GameTelemetryConfig {
  const GameTelemetryConfig();

  /// Unique identifier for the game.
  Game get gameId;

  /// Human-readable display name.
  String get displayName;

  /// Short code for UI display (e.g., "FH6", "SEK").
  String get shortCode;

  /// Default UDP port for telemetry reception.
  int get defaultPort;

  /// Whether the game supports native UDP telemetry output.
  bool get hasNativeUdpTelemetry;

  /// Default UDP port for telemetry output from the game.
  int get defaultTelemetryPort;

  /// Whether the game supports mini-map/capture data.
  bool get supportsMapCapture;

  /// Instructions for enabling telemetry in the game.
  String get setupInstructions;

  /// Default telemetry port for the bridge to listen on.
  int get bridgeListenPort;

  /// Whether the game supports force feedback/rumble.
  bool get supportsRumble;

  /// Game-specific telemetry parser.
  /// Returns null if the data format is not recognized.
  DashboardTelemetry? Function(String source) get telemetryParser;

  /// Game-specific rumble/rumble mapping.
  /// Returns (largeMotor, smallMotor) values 0-255.
  ({int large, int small})? Function(DashboardTelemetry) get rumbleMapper;
}

/// Forza Horizon 6 telemetry configuration.
class Fh6TelemetryConfig implements GameTelemetryConfig {
  const Fh6TelemetryConfig();

  @override
  Game get gameId => Game.fh6;

  @override
  String get displayName => 'Forza Horizon 6';

  @override
  String get shortCode => 'FH6';

  @override
  int get defaultPort => 20127;

  @override
  bool get hasNativeUdpTelemetry => true;

  @override
  int get defaultTelemetryPort => 20127;

  @override
  bool get supportsMapCapture => true;

  @override
  String get setupInstructions =>
      '1. Open Forza Horizon 6 → Settings → HUD and Gameplay.\n'
      '2. Set "Data Out" to "On".\n'
      '3. Set IP to your PC\'s LAN IP (e.g., 192.168.1.x).\n'
      '4. Set Port to 20127.\n'
      '5. Set Format to "Forza Horizon 6".\n'
      '5. Restart the game if needed.';

  @override
  int get bridgeListenPort => 20127;

  @override
  bool get supportsRumble => true;

  @override
  DashboardTelemetry? Function(String source) get telemetryParser =>
      (source) => parseDashboardTelemetry(source, trailPoints: const []);

  @override
  ({int large, int small})? Function(DashboardTelemetry) get rumbleMapper =>
      (telemetry) {
        if (!telemetry.isLive) return (large: 0, small: 0);
        // Map RPM to large motor, slip to small motor
        final rpmRatio = (telemetry.rpm ?? 0) / (telemetry.maxRpm ?? 1);
        final slip = telemetry.slip == true ? 1.0 : 0.0;
        return (
          large: (rpmRatio * 255).round().clamp(0, 255),
          small: (slip * 255).round().clamp(0, 255),
        );
      };
}

/// Sekiro: Shadows Die Twice telemetry configuration.
/// Note: Sekiro doesn't have native UDP telemetry. This requires an external
/// memory reader/mod that outputs telemetry via UDP or local socket.
class SekiroTelemetryConfig implements GameTelemetryConfig {
  const SekiroTelemetryConfig();

  @override
  Game get gameId => Game.sekiro;

  @override
  String get displayName => 'Sekiro: Shadows Die Twice';

  @override
  String get shortCode => 'SEK';

  @override
  int get defaultPort => 20128;

  @override
  bool get hasNativeUdpTelemetry => false;

  @override
  int get defaultTelemetryPort => 20128;

  @override
  bool get supportsMapCapture => false;

  @override
  String get setupInstructions =>
      'Sekiro does not have native telemetry output. You need an external tool:\n\n'
      'Option A: Use the "Sekiro Telemetry Mod" (recommended)\n'
      '1. Download the Sekiro Telemetry Mod from NexusMods/GitHub\n'
      '2. Install the mod following the mod author\'s instructions\n'
      '3. Configure the mod to send UDP telemetry to this device\'s IP on port 20128\n'
      '4. Set the telemetry format to "ApexLink JSON"\n\n'
      'Option B: Use a memory reader tool\n'
      '1. Use a tool like "Sekiro Memory Reader" or similar\n'
      '2. Configure it to output JSON telemetry via UDP to this device\'s IP:20128\n'
      '3. Ensure the JSON format matches ApexLink\'s expected format (see docs)\n\n'
      'Note: Sekiro does not support native rumble or mini-map capture.';

  @override
  int get bridgeListenPort => 20128;

  @override
  DashboardTelemetry? Function(String source) get telemetryParser =>
      (source) => parseSekiroTelemetry(source);

  @override
  bool get supportsRumble => false;

  @override
  ({int large, int small})? Function(DashboardTelemetry) get rumbleMapper =>
      (telemetry) => (large: 0, small: 0);
}

/// Parses Sekiro-specific telemetry JSON format.
/// Expected JSON format (from external tools/mods):
/// {
///   "type": "telemetry",
///   "status": "live",
///   "rpm": 0,           // Not applicable for Sekiro, but kept for compatibility
///   "maxRpm": 1,
///   "gear": "1",        // Could represent stance/form
///   "speedKph": 0,      // Not applicable
///   "health": 1000,
///   "maxHealth": 1000,
///   "posture": 100,
///   "maxPosture": 100,
///   "stamina": 100,
///   "maxStamina": 100,
///   "isBlocking": false,
///   "isDeflecting": false,
///   "isAttacking": false,
///   "enemyHealth": 500,
///   "enemyMaxHealth": 500,
///   "enemyPosture": 50,
///   "enemyMaxPosture": 50,
///   "enemyName": "Genichiro Ashina",
///   "area": "Ashina Castle",
///   "positionX": 100.5,
///   "positionZ": 200.3,
///   "timestamp": 1234567890
/// }
DashboardTelemetry? parseSekiroTelemetry(
  String source, {
  List<Offset>? trailPoints,
}) {
  try {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) return null;

    // Check for Sekiro-specific format
    final type = decoded['type'];
    if (type != 'sekiro_telemetry' && type != 'telemetry') return null;

    final status = decoded['status'];
    if (status != 'live') {
      return DashboardTelemetry(
        rpm: null,
        maxRpm: null,
        gear: null,
        speedKph: null,
        isLive: false,
        isDemo: false,
        isStale: status == 'stale',
        hasSignal: status != 'unavailable',
        miniMap: MiniMapState.unavailable(),
      );
    }

    // Parse Sekiro-specific fields
    final health = _finiteNumber(decoded['health']);
    final maxHealth = _finiteNumber(decoded['maxHealth']);
    final stamina = _finiteNumber(decoded['stamina']);

    // For display purposes, map Sekiro stats to DashboardTelemetry fields
    // RPM -> Current Health % * 100 (for visual indicator)
    // Max RPM -> Max Health (for scaling)
    // Gear -> Enemy Name (for display)
    // Speed -> Stamina (for display)
    final healthPct = (health != null && maxHealth != null && maxHealth > 0)
        ? (health / maxHealth * 10000).roundToDouble()
        : null;
    final maxHealthVal = maxHealth?.toDouble();

    return DashboardTelemetry(
      rpm: healthPct, // Health percentage * 100
      maxRpm: maxHealthVal,
      gear: decoded['enemyName'] as String?, // Enemy name as "gear" display
      speedKph: stamina, // Stamina as "speed"
      isLive: true,
      isDemo: false,
      isStale: false,
      hasSignal: true,
      slip: null,
      handbrake: null,
      lights: _optionalBool(decoded['isBlocking']),
      fuel: _unitNumber(decoded['stamina']), // Stamina as fuel
      miniMap: MiniMapState.unavailable(),
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

double? _finiteNumber(Object? value) {
  if (value is! num) return null;
  final result = value.toDouble();
  return result.isFinite ? result : null;
}

double? _unitNumber(Object? value) {
  final result = _finiteNumber(value);
  if (result == null || result < 0 || result > 1) return null;
  return result;
}

bool? _optionalBool(Object? value) => value is bool ? value : null;

/// Factory for creating game-specific telemetry clients.
abstract class TelemetryClientFactory {
  static Future<TelemetryClient> createClient({
    required Game game,
    int? port,
    required StreamController<DashboardTelemetry> telemetryController,
    required StreamController<({int large, int small})> rumbleController,
  }) {
    switch (game) {
      case Game.fh6:
        // The Windows bridge forwards dashboard JSON to the phone on 20129.
        // UDP 20127 is exclusively the game's Data Out input on the PC.
        return Fh6TelemetryClient.bind(port: port ?? 20129);
      case Game.sekiro:
        // Sekiro's external telemetry mod sends directly to the phone.
        return SekiroTelemetryClient.bind(port: port ?? 20128);
    }
  }
}

/// Base interface for telemetry clients.
abstract class TelemetryClient {
  int get port;
  Stream<DashboardTelemetry> get telemetry;
  Future<void> close();
}
