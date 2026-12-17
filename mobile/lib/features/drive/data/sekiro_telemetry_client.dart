import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/position_trail_tracker.dart';

/// Sekiro telemetry client.
///
/// Sekiro does not have native UDP telemetry. This client listens for
/// telemetry from external tools/mods that output JSON via UDP.
/// Expected format: JSON with type "sekiro_telemetry" or "telemetry"
/// and Sekiro-specific fields (health, posture, stamina, enemy info, etc.)
final class SekiroTelemetryClient implements TelemetryClient {
  SekiroTelemetryClient._(this._socket) {
    _subscription = _socket.listen(_handleEvent);
  }

  final RawDatagramSocket _socket;
  final PositionTrailTracker _trail = PositionTrailTracker();
  final StreamController<DashboardTelemetry> _controller =
      StreamController<DashboardTelemetry>.broadcast();
  StreamSubscription<RawSocketEvent>? _subscription;

  static Future<SekiroTelemetryClient> bind({int port = 20128}) async {
    if (port < 0 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Must be between 0 and 65535.');
    }
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    return SekiroTelemetryClient._(socket);
  }

  @override
  int get port => _socket.port;

  @override
  Stream<DashboardTelemetry> get telemetry => _controller.stream;

  void _handleEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    while (true) {
      final datagram = _socket.receive();
      if (datagram == null) break;
      try {
        final source = utf8.decode(datagram.data);
        final decoded = jsonDecode(source);
        if (decoded is Map<String, dynamic>) {
          final type = decoded['type'];
          // Accept both "sekiro_telemetry" and generic "telemetry" with Sekiro fields
          final sourceLower = source.toLowerCase();
          if (type == 'sekiro_telemetry' ||
              (type == 'telemetry' &&
                  (sourceLower.contains('health') ||
                      sourceLower.contains('posture') ||
                      sourceLower.contains('enemyhealth')))) {
            final telemetry = parseSekiroTelemetry(
              source,
              trailPoints: _trail.points,
            );
            if (telemetry != null) _controller.add(telemetry);
            continue;
          }
          if (decoded['status'] == 'live') {
            final x = decoded['positionX'];
            final z = decoded['positionZ'];
            if (x is num && z is num) _trail.add(x.toDouble(), z.toDouble());
          }
        }
      } on FormatException {
        // Malformed datagrams are ignored without stopping the listener.
      }
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    _socket.close();
    await _controller.close();
  }
}