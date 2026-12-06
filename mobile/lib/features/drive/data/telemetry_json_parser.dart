import 'dart:convert';
import 'dart:ui';

import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';

DashboardTelemetry? parseDashboardTelemetry(
  String source, {
  required List<Offset> trailPoints,
}) {
  try {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> || decoded['type'] != 'telemetry') {
      return null;
    }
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
        miniMap: MiniMapState.unavailable(),
      );
    }

    return DashboardTelemetry(
      rpm: _finiteNumber(decoded['rpm']),
      maxRpm: _finiteNumber(decoded['maxRpm']),
      gear: decoded['gear'] is String ? decoded['gear'] as String : null,
      speedKph: _finiteNumber(decoded['speedKph']),
      isLive: true,
      isDemo: false,
      miniMap: MiniMapState(
        kind: MiniMapKind.trail,
        points: List<Offset>.unmodifiable(trailPoints),
        visible: trailPoints.length >= 2,
        isDemo: false,
      ),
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
