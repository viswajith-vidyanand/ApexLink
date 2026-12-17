import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sim_racing_controller/features/drive/data/telemetry_json_parser.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/position_trail_tracker.dart';

final class Fh6TelemetryClient implements TelemetryClient {
  Fh6TelemetryClient._(this._socket) {
    _subscription = _socket.listen(_handleEvent);
  }

  final RawDatagramSocket _socket;
  final PositionTrailTracker _trail = PositionTrailTracker();
  final StreamController<DashboardTelemetry> _controller =
      StreamController<DashboardTelemetry>.broadcast();
  final StreamController<({int large, int small})> _rumbleController =
      StreamController<({int large, int small})>.broadcast();
  StreamSubscription<RawSocketEvent>? _subscription;

  static Future<Fh6TelemetryClient> bind({int port = 20129}) async {
    if (port < 0 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Must be between 0 and 65535.');
    }
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    return Fh6TelemetryClient._(socket);
  }

  @override
  int get port => _socket.port;

  @override
  Stream<DashboardTelemetry> get telemetry => _controller.stream;

  /// Game-requested rumble motors (raw bytes 0–255) forwarded by the bridge.
  Stream<({int large, int small})> get rumble => _rumbleController.stream;

  void _handleEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    while (true) {
      final datagram = _socket.receive();
      if (datagram == null) break;
      try {
        final source = utf8.decode(datagram.data);
        final decoded = jsonDecode(source);
        if (decoded is Map<String, dynamic> && decoded['type'] == 'rumble') {
          final large = decoded['large'];
          final small = decoded['small'];
          if (large is num && small is num) {
            _rumbleController.add((
              large: large.toInt().clamp(0, 255),
              small: small.toInt().clamp(0, 255),
            ));
          }
          continue;
        }
        if (decoded is Map<String, dynamic> && decoded['status'] == 'live') {
          final x = decoded['positionX'];
          final z = decoded['positionZ'];
          if (x is num && z is num) _trail.add(x.toDouble(), z.toDouble());
        }
        final telemetry = parseDashboardTelemetry(
          source,
          trailPoints: _trail.points,
        );
        if (telemetry != null) _controller.add(telemetry);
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
    await _rumbleController.close();
  }
}
