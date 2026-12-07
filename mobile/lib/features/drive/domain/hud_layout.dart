import 'dart:math' as math;

import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';

/// One positioned block on the landscape HUD canvas. Coordinates and
/// sizes are percentages of the canvas (the Controller Studio editor
/// works in the same units as the Stitch design).
final class HudLayoutItem {
  const HudLayoutItem({
    required this.id,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.scale = 100,
    this.opacity = 95,
  });

  final String id;
  final double x;
  final double y;
  final double w;
  final double h;
  final double scale;
  final double opacity;

  HudLayoutItem copyWith({
    double? x,
    double? y,
    double? w,
    double? h,
    double? scale,
    double? opacity,
  }) {
    return HudLayoutItem(
      id: id,
      x: _clamp(x ?? this.x, 0, 100),
      y: _clamp(y ?? this.y, 0, 100),
      w: _clamp(w ?? this.w, 4, 100),
      h: _clamp(h ?? this.h, 4, 100),
      scale: _clamp(scale ?? this.scale, 50, 200),
      opacity: _clamp(opacity ?? this.opacity, 10, 100),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'x': x,
    'y': y,
    'w': w,
    'h': h,
    'scale': scale,
    'opacity': opacity,
  };

  static HudLayoutItem? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'];
    if (id is! String || !HudCatalog.containsKey(id)) return null;
    double numOr(Object? v, double fallback, double min, double max) =>
        v is num && v.isFinite ? _clamp(v.toDouble(), min, max) : fallback;
    return HudLayoutItem(
      id: id,
      x: numOr(raw['x'], 0, 0, 100),
      y: numOr(raw['y'], 0, 0, 100),
      w: numOr(raw['w'], 12, 4, 100),
      h: numOr(raw['h'], 16, 4, 100),
      scale: numOr(raw['scale'], 100, 50, 200),
      opacity: numOr(raw['opacity'], 95, 10, 100),
    );
  }

  static double _clamp(double v, double min, double max) =>
      v.isFinite ? v.clamp(min, max) : min;
}

final class HudControlInfo {
  const HudControlInfo(this.label, this.sub, this.tone);

  final String label;
  final String sub;

  /// neutral | primary (brake red) | secondary (throttle green) |
  /// tertiary (amber) | surface | subtle
  final String tone;
}

/// Catalog from the Stitch Controller Studio design.
abstract final class HudCatalog {
  static const Map<String, HudControlInfo> info = <String, HudControlInfo>{
    'wheel-ctrl': HudControlInfo('Wheel', 'STEER', 'neutral'),
    'steer-left': HudControlInfo('Steer L', 'HOLD', 'neutral'),
    'steer-right': HudControlInfo('Steer R', 'HOLD', 'neutral'),
    'telemetry': HudControlInfo('Telemetry', '4 · 186', 'surface'),
    'brake': HudControlInfo('Brake', 'PEDAL', 'primary'),
    'gas': HudControlInfo('Gas', 'PEDAL', 'secondary'),
    'ebrake': HudControlInfo('E-Brake', 'A', 'neutral'),
    'shift-down': HudControlInfo('Shift -', 'X', 'neutral'),
    'shift-up': HudControlInfo('Shift +', 'B', 'neutral'),
    'rewind': HudControlInfo('Rewind', 'Y', 'tertiary'),
    'lights': HudControlInfo('Lights', 'UTIL', 'subtle'),
    'map': HudControlInfo('Map', 'UTIL', 'subtle'),
    'cam': HudControlInfo('Cam', 'UTIL', 'subtle'),
    'menu': HudControlInfo('Menu', 'UTIL', 'subtle'),
    'clutch': HudControlInfo('Clutch', 'LB', 'neutral'),
    'drs': HudControlInfo('DRS', 'RB', 'tertiary'),
    'pit': HudControlInfo('Pit Limit', 'AUX', 'subtle'),
    'horn': HudControlInfo('Horn', 'L3', 'subtle'),
    'deck': HudControlInfo('Deck', 'EDIT', 'neutral'),
  };

  static bool containsKey(String id) => info.containsKey(id);

  /// Xbox button backing a footer block id, when it is a quick-deck key.
  static const Map<String, XboxButton> footerButtons = <String, XboxButton>{
    'ebrake': XboxButton.a,
    'shift-down': XboxButton.x,
    'shift-up': XboxButton.b,
    'rewind': XboxButton.y,
    'lights': XboxButton.leftThumb,
    'map': XboxButton.back,
    'cam': XboxButton.rightShoulder,
    'menu': XboxButton.start,
    'clutch': XboxButton.leftShoulder,
    'drs': XboxButton.rightShoulder,
    'horn': XboxButton.leftThumb,
  };
}

/// Default per-mode HUD layouts (positions/sizes from the Stitch
/// Controller Studio defaults).
abstract final class HudLayoutDefaults {
  static Map<String, List<HudLayoutItem>> copy() =>
      <String, List<HudLayoutItem>>{
        for (final entry in _defaults.entries)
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

  static List<HudLayoutItem> forMode(SteeringMode mode) =>
      copy()[mode.name] ?? const <HudLayoutItem>[];

  /// Mirrors main-zone controls horizontally when swapping pedals & steering.
  ///
  /// Brake, gas, wheel, telemetry, and any custom upper blocks flip across the
  /// horizontal center (`100 - x - w`), while `steer-left` and `steer-right`
  /// relocate as a cohesive pair so left always remains left of right.
  static Map<String, List<HudLayoutItem>> mirrored(
    Map<String, List<HudLayoutItem>> layouts,
  ) {
    return <String, List<HudLayoutItem>>{
      for (final entry in layouts.entries)
        entry.key: _mirrorModeLayout(entry.value),
    };
  }

  static List<HudLayoutItem> _mirrorModeLayout(List<HudLayoutItem> items) {
    HudLayoutItem? steerLeft;
    HudLayoutItem? steerRight;
    for (final item in items) {
      if (item.id == 'steer-left') steerLeft = item;
      if (item.id == 'steer-right') steerRight = item;
    }

    double? mirroredLeftX;
    double? mirroredRightX;
    if (steerLeft != null && steerRight != null) {
      final pairEnd = math.max(
        steerLeft.x + steerLeft.w,
        steerRight.x + steerRight.w,
      );
      final gap = (steerRight.x - (steerLeft.x + steerLeft.w)).clamp(0.0, 20.0);
      mirroredLeftX = 100 - pairEnd;
      mirroredRightX = mirroredLeftX + steerLeft.w + gap;
    }

    return <HudLayoutItem>[
      for (final item in items)
        if (item.id == 'steer-left' && mirroredLeftX != null)
          item.copyWith(x: mirroredLeftX)
        else if (item.id == 'steer-right' && mirroredRightX != null)
          item.copyWith(x: mirroredRightX)
        else if (item.y < 70)
          item.copyWith(x: 100 - item.x - item.w)
        else
          item,
    ];
  }

  static const List<HudLayoutItem> _defaultFooter = <HudLayoutItem>[
    HudLayoutItem(id: 'ebrake', x: 3, y: 78, w: 12, h: 17),
    HudLayoutItem(id: 'shift-down', x: 16.5, y: 78, w: 11.5, h: 17),
    HudLayoutItem(id: 'lights', x: 29.5, y: 78, w: 8, h: 17, opacity: 90),
    HudLayoutItem(id: 'map', x: 38.5, y: 78, w: 8, h: 17, opacity: 90),
    HudLayoutItem(id: 'cam', x: 47.5, y: 78, w: 8, h: 17, opacity: 90),
    HudLayoutItem(id: 'menu', x: 56.5, y: 78, w: 8, h: 17, opacity: 90),
    HudLayoutItem(id: 'shift-up', x: 66, y: 78, w: 10.5, h: 17),
    HudLayoutItem(id: 'rewind', x: 78, y: 78, w: 10.5, h: 17),
    HudLayoutItem(id: 'deck', x: 90, y: 78, w: 7, h: 17),
  ];

  static const Map<String, List<HudLayoutItem>> _defaults =
      <String, List<HudLayoutItem>>{
        'wheel': <HudLayoutItem>[
          HudLayoutItem(id: 'wheel-ctrl', x: 1, y: 1, w: 37, h: 75),
          HudLayoutItem(id: 'telemetry', x: 39.5, y: 1, w: 30, h: 75),
          HudLayoutItem(id: 'brake', x: 71, y: 1, w: 13.5, h: 75),
          HudLayoutItem(id: 'gas', x: 85.5, y: 1, w: 13.5, h: 75),
          ..._defaultFooter,
        ],
        'gyro': <HudLayoutItem>[
          HudLayoutItem(id: 'brake', x: 3, y: 3, w: 12, h: 72),
          HudLayoutItem(id: 'telemetry', x: 18, y: 3, w: 64, h: 72),
          HudLayoutItem(id: 'gas', x: 85, y: 3, w: 12, h: 72),
          ..._defaultFooter,
        ],
        'buttons': <HudLayoutItem>[
          HudLayoutItem(id: 'steer-left', x: 3, y: 3, w: 14, h: 72),
          HudLayoutItem(id: 'steer-right', x: 19, y: 3, w: 14, h: 72),
          HudLayoutItem(id: 'telemetry', x: 35, y: 3, w: 30, h: 72),
          HudLayoutItem(id: 'brake', x: 67, y: 3, w: 14, h: 72),
          HudLayoutItem(id: 'gas', x: 83, y: 3, w: 14, h: 72),
          ..._defaultFooter,
        ],
      };
}
