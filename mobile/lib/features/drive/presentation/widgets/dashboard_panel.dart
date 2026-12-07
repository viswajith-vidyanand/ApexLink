import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class DashboardPanel extends StatelessWidget {
  const DashboardPanel({
    required this.telemetry,
    this.steering = 0,
    this.steeringDegrees = 0,
    this.shiftRedlineRpm = 0,
    this.showSteeringBar = false,
    this.steeringUnavailable = false,
    this.onRecenter,
    this.onTrimSteering,
    super.key,
  });

  final DashboardTelemetry telemetry;

  /// Live gyro steering (-1..1) shown only when [showSteeringBar] is true.
  final double steering;

  /// Steering angle in degrees for the gyro HUD readout.
  final double steeringDegrees;

  /// Absolute RPM that lights SHIFT; 0 = auto (80% of max RPM).
  final int shiftRedlineRpm;
  final bool showSteeringBar;
  final bool steeringUnavailable;
  final VoidCallback? onRecenter;

  /// Nudges gyro trim by the given degrees (HUD -15°/+15° buttons).
  final ValueChanged<double>? onTrimSteering;

  @override
  Widget build(BuildContext context) {
    final rpm = telemetry.rpm;
    final maxRpm = telemetry.maxRpm;
    final hasRpm =
        rpm != null &&
        rpm.isFinite &&
        rpm >= 0 &&
        maxRpm != null &&
        maxRpm.isFinite &&
        maxRpm > 0;
    final rpmRatio = hasRpm ? (rpm / maxRpm).clamp(0.0, 1.0) : null;
    final speed = telemetry.speedKph;
    final hasSpeed = speed != null && speed.isFinite && speed >= 0;

    final bool? shiftState =
        telemetry.isLive && !telemetry.isDemo && rpmRatio != null
        ? (shiftRedlineRpm > 0
              ? (rpm ?? 0) >= shiftRedlineRpm
              : rpmRatio >= 0.8)
        : null;
    final bool? slipState = telemetry.isLive && !telemetry.isDemo
        ? telemetry.slip
        : null;
    final bool? lightsState = telemetry.isLive && !telemetry.isDemo
        ? telemetry.lights
        : null;
    final miniMap = telemetry.miniMap;
    final mapLabel = !miniMap.visible
        ? null
        : miniMap.isDemo
        ? 'DEMO TRAIL'
        : miniMap.kind == MiniMapKind.capture &&
              miniMap.captureBytes != null &&
              miniMap.captureBytes!.isNotEmpty
        ? 'CAPTURE MAP'
        : 'POS TRAIL';

    final statusLabel = telemetry.isDemo
        ? 'DEMO DATA'
        : telemetry.isLive
        ? 'TELEMETRY LIVE'
        : telemetry.isStale
        ? 'TELEMETRY STALE'
        : 'WAITING FOR DRIVE';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 220;
        final shortDash = constraints.maxHeight < 240;
        final indicatorWidgets = <Widget>[
          _Indicator(
            name: 'SHIFT',
            state: shiftState,
            activeColor: DrivePalette.brakeContainer,
            activeInk: DrivePalette.onBrakeContainer,
            activeBorderColor: DrivePalette.brakeRedBright,
          ),
          _Indicator(
            name: 'SLIP',
            state: slipState,
            activeColor: DrivePalette.cautionAmber,
            activeInk: DrivePalette.carbon,
          ),
          _Indicator(
            name: 'LIGHTS',
            state: lightsState,
            activeColor: DrivePalette.throttleContainer,
            activeInk: DrivePalette.onThrottleContainer,
            activeBorderColor: DrivePalette.throttleGreen,
          ),
        ];
        return Container(
          decoration: BoxDecoration(
            color: DrivePalette.pitSlate,
            border: Border.all(color: DrivePalette.gunmetal),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(
              children: <Widget>[
                _MiniMapLayer(state: telemetry.miniMap),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: AnimatedDefaultTextStyle(
                                  duration: DriveMotion.duration(context, 150),
                                  style: DefaultTextStyle.of(context).style
                                      .copyWith(
                                        color: telemetry.isLive
                                            ? DrivePalette.throttleGreen
                                            : DrivePalette.cautionAmber,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.7,
                                      ),
                                  child: Text(statusLabel, maxLines: 1),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              hasRpm ? '${_formatNumber(rpm)} RPM' : '—',
                              maxLines: 1,
                              style: const TextStyle(
                                color: DrivePalette.pitWhite,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: shortDash ? 5 : 8),
                      _RevLedBand(
                        key: const ValueKey<String>('rev-band'),
                        value: rpmRatio,
                      ),
                      SizedBox(height: shortDash ? 4 : 6),
                      SizedBox(
                        height: shortDash ? 10 : 14,
                        child: mapLabel == null
                            ? null
                            : Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  mapLabel,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: DrivePalette.slateMuted,
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                      ),
                      if (showSteeringBar) ...<Widget>[
                        SizedBox(height: shortDash ? 4 : 6),
                        if (constraints.maxHeight >= 200)
                          _GyroHud(
                            steering: steering,
                            steeringDegrees: steeringDegrees,
                            unavailable: steeringUnavailable,
                            onRecenter: onRecenter,
                            onTrimSteering: onTrimSteering,
                          )
                        else
                          _GyroSteeringBar(
                            steering: steering,
                            unavailable: steeringUnavailable,
                            onRecenter: onRecenter,
                          ),
                      ],
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: DrivePalette.trackWell.withValues(
                              alpha: 0.55,
                            ),
                            border: Border.all(color: DrivePalette.gunmetal),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    TweenAnimationBuilder<double>(
                                      key: ValueKey<String?>(
                                        'gear-${telemetry.gear}',
                                      ),
                                      tween: Tween<double>(
                                        begin: telemetry.gear == null
                                            ? 1.0
                                            : 1.09,
                                        end: 1.0,
                                      ),
                                      duration: DriveMotion.duration(
                                        context,
                                        180,
                                      ),
                                      curve: DriveMotion.easeOut,
                                      builder: (context, scale, child) {
                                        return Transform.scale(
                                          scale: scale,
                                          child: child,
                                        );
                                      },
                                      child: Text(
                                        telemetry.gear ?? 'N/A',
                                        style: TextStyle(
                                          color: telemetry.gear == null
                                              ? DrivePalette.slateMuted
                                              : DrivePalette.brakeRedBright,
                                          fontSize: telemetry.gear == null
                                              ? 28
                                              : 64,
                                          height: 0.9,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    AnimatedContainer(
                                      duration: DriveMotion.duration(
                                        context,
                                        130,
                                      ),
                                      width: 28,
                                      height: 2.5,
                                      decoration: BoxDecoration(
                                        color: telemetry.gear == null
                                            ? DrivePalette.gunmetal
                                            : shiftState == true
                                            ? DrivePalette.racingCrimson
                                            : DrivePalette.racingBlue,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'GEAR',
                                      style: TextStyle(
                                        color: DrivePalette.slateMuted,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 24),
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: <Widget>[
                                    Text(
                                      hasSpeed
                                          ? speed.round().toString()
                                          : 'N/A',
                                      style: TextStyle(
                                        color: hasSpeed
                                            ? DrivePalette.pitWhite
                                            : DrivePalette.slateMuted,
                                        fontSize: hasSpeed ? 30 : 20,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const Text(
                                      'km/h',
                                      style: TextStyle(
                                        color: DrivePalette.slateMuted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: shortDash ? 4 : 6),
                      if (compact)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.center,
                          children: indicatorWidgets,
                        )
                      else
                        Row(
                          children: <Widget>[
                            Expanded(child: indicatorWidgets[0]),
                            const SizedBox(width: 6),
                            Expanded(child: indicatorWidgets[1]),
                            const SizedBox(width: 6),
                            Expanded(child: indicatorWidgets[2]),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _formatNumber(double value) {
    return value.round().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }
}

/// Full gyro HUD from the Stitch design: angle readout, center-detent bar,
/// and -15° / Recenter Gyro / +15° trim buttons. Trim buttons nudge the
/// gyro neutral by 15°; Recenter recalibrates and clears trim.
final class _GyroHud extends StatelessWidget {
  const _GyroHud({
    required this.steering,
    required this.steeringDegrees,
    required this.unavailable,
    this.onRecenter,
    this.onTrimSteering,
  });

  final double steering;
  final double steeringDegrees;
  final bool unavailable;
  final VoidCallback? onRecenter;
  final ValueChanged<double>? onTrimSteering;

  @override
  Widget build(BuildContext context) {
    final clamped = steering.clamp(-1.0, 1.0);
    final degrees = steeringDegrees.round();
    final readout = unavailable
        ? '—'
        : '$degrees° · ${degrees == 0
              ? 'CENTER'
              : degrees < 0
              ? 'LEFT'
              : 'RIGHT'}';
    final trimEnabled = onTrimSteering != null && !unavailable;
    return Semantics(
      label: unavailable
          ? 'Gyro steering sensor unavailable'
          : 'Gyro steering $degrees degrees',
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: DrivePalette.trackWell,
          border: Border.all(color: DrivePalette.gunmetal),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                const Text(
                  'GYRO TILT',
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                Text(
                  readout,
                  maxLines: 1,
                  style: TextStyle(
                    color: unavailable
                        ? DrivePalette.cautionAmber
                        : DrivePalette.throttleBright,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 10,
              child: Stack(
                children: <Widget>[
                  Container(
                    decoration: BoxDecoration(
                      color: DrivePalette.surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: Container(width: 2, color: DrivePalette.outline),
                  ),
                  Align(
                    alignment: Alignment(clamped, 0),
                    child: Container(
                      width: 24,
                      height: 10,
                      decoration: BoxDecoration(
                        color: DrivePalette.pitWhite,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: _HudButton(
                    label: '-15°',
                    semanticLabel: 'Trim gyro left 15 degrees',
                    enabled: trimEnabled,
                    onTap: () => onTrimSteering!(-15),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: _HudButton(
                    label: 'Recenter Gyro',
                    semanticLabel: 'Recenter gyro',
                    enabled: onRecenter != null && !unavailable,
                    onTap: onRecenter,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _HudButton(
                    label: '+15°',
                    semanticLabel: 'Trim gyro right 15 degrees',
                    enabled: trimEnabled,
                    onTap: () => onTrimSteering!(15),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final class _HudButton extends StatelessWidget {
  const _HudButton({
    required this.label,
    required this.semanticLabel,
    required this.enabled,
    this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: DriveMotion.duration(context, 80),
          curve: DriveMotion.easeOut,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DrivePalette.pitElevated,
            border: Border.all(color: DrivePalette.gunmetal),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: enabled ? DrivePalette.pitWhite : DrivePalette.slateMuted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slim gyro steering readout used in place of the on-screen wheel on
/// short screens: a center-detent track with a marker, percentage, CENTER.
final class _GyroSteeringBar extends StatelessWidget {
  const _GyroSteeringBar({
    required this.steering,
    required this.unavailable,
    this.onRecenter,
  });

  final double steering;
  final bool unavailable;
  final VoidCallback? onRecenter;

  @override
  Widget build(BuildContext context) {
    final clamped = steering.clamp(-1.0, 1.0);
    final percent = (clamped * 100).round();
    final percentText = unavailable
        ? '—'
        : '${percent > 0 ? '+' : ''}$percent%';
    return Semantics(
      label: unavailable
          ? 'Steering sensor unavailable'
          : 'Steering $percent percent',
      child: Row(
        children: <Widget>[
          const Text(
            'STEER',
            style: TextStyle(
              color: DrivePalette.slateMuted,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 22,
              child: Stack(
                children: <Widget>[
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: DrivePalette.trackWell,
                        border: Border.all(color: DrivePalette.gunmetal),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      width: 1.5,
                      height: 12,
                      color: DrivePalette.slateMuted.withValues(alpha: 0.8),
                    ),
                  ),
                  Align(
                    alignment: Alignment(clamped, 0),
                    child: Container(
                      width: 10,
                      height: 18,
                      decoration: BoxDecoration(
                        color: unavailable
                            ? DrivePalette.gunmetal
                            : DrivePalette.throttleGreen,
                        border: Border.all(
                          color: DrivePalette.pitWhite.withValues(alpha: 0.65),
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            child: Text(
              percentText,
              textAlign: TextAlign.right,
              maxLines: 1,
              style: TextStyle(
                color: unavailable
                    ? DrivePalette.cautionAmber
                    : DrivePalette.pitWhite,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (onRecenter != null) ...<Widget>[
            const SizedBox(width: 4),
            TextButton(
              onPressed: onRecenter,
              style: TextButton.styleFrom(
                foregroundColor: DrivePalette.pitWhite,
                minimumSize: const Size(48, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text(
                'CENTER',
                style: TextStyle(
                  color: DrivePalette.pitWhite,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

final class _RevLedBand extends StatelessWidget {
  const _RevLedBand({required this.value, super.key});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final target = value ?? 0.0;
    return Semantics(
      label: value == null
          ? 'Engine RPM unavailable'
          : 'Engine RPM ${(value! * 100).round()} percent',
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: DriveMotion.duration(context, 65),
        curve: DriveMotion.easeOut,
        builder: (context, animatedRatio, _) {
          const segmentCount = 12;
          final clamped = animatedRatio.clamp(0.0, 1.0);
          final exactLit = clamped * segmentCount;
          return Container(
            height: 17,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            decoration: BoxDecoration(
              border: Border.all(color: DrivePalette.gunmetal),
              borderRadius: BorderRadius.circular(999),
              color: DrivePalette.trackWell,
            ),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < segmentCount; i++) ...<Widget>[
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: _segmentColor(i, exactLit, segmentCount),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  if (i != segmentCount - 1) const SizedBox(width: 2),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  static Color _segmentColor(int index, double exactLit, int count) {
    // Stitch shift bar: five throttle-green segments, three amber, then red.
    final baseColor = index >= 8
        ? DrivePalette.brakeRed
        : index >= 5
        ? DrivePalette.accentAmber
        : DrivePalette.throttleGreen;
    final coverage = (exactLit - index).clamp(0.0, 1.0);
    if (coverage <= 0.01) {
      return DrivePalette.surfaceHighest;
    }
    return Color.lerp(DrivePalette.surfaceHighest, baseColor, coverage)!;
  }
}

final class _Indicator extends StatelessWidget {
  const _Indicator({
    required this.name,
    required this.state,
    required this.activeColor,
    required this.activeInk,
    this.activeBorderColor,
  });

  final String name;
  final bool? state;
  final Color activeColor;
  final Color activeInk;
  final Color? activeBorderColor;

  @override
  Widget build(BuildContext context) {
    final known = state != null;
    final active = state == true;
    final text = known ? name : '$name —';
    final semantic = known
        ? '$name ${active ? 'on' : 'off'}'
        : '$name unavailable';

    return Semantics(
      label: semantic,
      child: AnimatedScale(
        scale: active ? 1.04 : 1.0,
        duration: DriveMotion.duration(context, 130),
        curve: DriveMotion.easeOut,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow =
                constraints.hasBoundedWidth && constraints.maxWidth < 88;
            final medium =
                constraints.hasBoundedWidth && constraints.maxWidth < 112;
            return AnimatedContainer(
              duration: DriveMotion.duration(context, 150),
              curve: DriveMotion.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: active ? activeColor : DrivePalette.surfaceHigh,
                border: Border.all(
                  color: active
                      ? (activeBorderColor ?? activeInk)
                      : known
                      ? DrivePalette.pitWhite.withValues(alpha: 0.45)
                      : DrivePalette.gunmetal,
                  width: active ? 1.5 : 1,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active
                            ? activeInk
                            : known
                            ? DrivePalette.slateMuted
                            : DrivePalette.gunmetal,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      text,
                      maxLines: 1,
                      style: TextStyle(
                        color: active
                            ? activeInk
                            : known
                            ? DrivePalette.pitWhite
                            : DrivePalette.slateMuted,
                        fontSize: narrow
                            ? 6.5
                            : medium
                            ? 7.5
                            : 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: narrow
                            ? 0
                            : medium
                            ? 0.2
                            : 0.7,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

final class _MiniMapLayer extends StatelessWidget {
  const _MiniMapLayer({required this.state});

  final MiniMapState state;

  @override
  Widget build(BuildContext context) {
    final captureBytes = state.captureBytes;
    final isCapture =
        state.kind == MiniMapKind.capture &&
        captureBytes != null &&
        captureBytes.isNotEmpty;

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: state.visible ? 1 : 0,
          duration: DriveMotion.duration(context, 250),
          child: Opacity(
            opacity: isCapture ? 0.24 : 0.22,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const RadialGradient(
                colors: <Color>[Colors.white, Colors.transparent],
                stops: <double>[0.35, 1],
              ).createShader(bounds),
              child: isCapture
                  ? _CaptureImage(bytes: captureBytes)
                  : CustomPaint(painter: _TrailPainter(state.points)),
            ),
          ),
        ),
      ),
    );
  }
}

final class _CaptureImage extends StatelessWidget {
  const _CaptureImage({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
    );
  }
}

final class _TrailPainter extends CustomPainter {
  const _TrailPainter(this.points);

  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 ||
        points.any((point) => !point.dx.isFinite || !point.dy.isFinite)) {
      return;
    }
    final path = Path();
    final first = points.first;
    path.moveTo(first.dx * size.width, first.dy * size.height);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx * size.width, point.dy * size.height);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = DrivePalette.throttleGreen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = points.last;
    canvas.drawCircle(
      Offset(last.dx * size.width, last.dy * size.height),
      4,
      Paint()..color = DrivePalette.pitWhite,
    );
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) => oldDelegate.points != points;
}
