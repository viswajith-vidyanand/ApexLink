import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

final class DashboardPanel extends StatelessWidget {
  const DashboardPanel({
    required this.telemetry,
    this.game = Game.fh6,
    this.steering = 0,
    this.steeringDegrees = 0,
    this.shiftRedlineRpm = 0,
    this.showSteeringBar = false,
    this.steeringUnavailable = false,
    this.beamMode,
    this.onCycleBeam,
    this.onRecenter,
    this.onTrimSteering,
    this.onTelemetryHelp,
    super.key,
  });

  final DashboardTelemetry telemetry;
  final Game game;

  /// Live gyro steering (-1..1) shown only when [showSteeringBar] is true.
  final double steering;

  /// Steering angle in degrees for the gyro HUD readout.
  final double steeringDegrees;

  /// Absolute RPM that lights SHIFT; 0 = auto (80% of max RPM).
  final int shiftRedlineRpm;
  final bool showSteeringBar;
  final bool steeringUnavailable;

  /// Optional interactive 3-state headlight mode (High -> Low -> Off) synced
  /// with the footer action deck lights key.
  final BeamLightMode? beamMode;
  final VoidCallback? onCycleBeam;
  final VoidCallback? onRecenter;

  /// Nudges gyro trim by the given degrees (HUD -15°/+15° buttons).
  final ValueChanged<double>? onTrimSteering;

  /// Called when the user taps the `?` badge beside missing/stale telemetry.
  final VoidCallback? onTelemetryHelp;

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
        : !telemetry.hasSignal
        ? (game == Game.sekiro ? 'NO SEKIRO SIGNAL' : 'NO FH6 SIGNAL')
        : telemetry.isStale
        ? 'TELEMETRY STALE'
        : 'WAITING FOR DRIVE';
    final showTelemetryHelp =
        onTelemetryHelp != null &&
        !telemetry.isDemo &&
        !telemetry.isLive &&
        (!telemetry.hasSignal || telemetry.isStale);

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
            beamMode: beamMode,
            onTap: onCycleBeam,
            activeColor: DrivePalette.throttleContainer,
            activeInk: DrivePalette.onThrottleContainer,
            activeBorderColor: DrivePalette.throttleGreen,
          ),
        ];
        final zoneTag = hasRpm && rpmRatio != null
            ? switch ((rpmRatio * 100).round()) {
                final pct when pct >= 85 => '$pct% · SHIFT',
                final pct when pct >= 65 => '$pct% · POWER',
                final pct => '$pct% · CRUISE',
              }
            : null;
        final zoneColor = hasRpm && rpmRatio != null
            ? (rpmRatio >= 0.85
                  ? DrivePalette.brakeRedBright
                  : rpmRatio >= 0.65
                  ? DrivePalette.accentAmber
                  : DrivePalette.throttleBright)
            : DrivePalette.slateMuted;
        return Container(
          decoration: BoxDecoration(
            color: DrivePalette.pitSlate.withValues(alpha: 0.55),
            border: Border.all(
              color: DrivePalette.gunmetal.withValues(alpha: 0.55),
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(
              children: <Widget>[
                _MiniMapLayer(state: telemetry.miniMap),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    shortDash ? 7 : 10,
                    10,
                    shortDash ? 7 : 10,
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            flex: 4,
                            fit: FlexFit.tight,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: showTelemetryHelp
                                      ? onTelemetryHelp
                                      : null,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      AnimatedDefaultTextStyle(
                                        duration: DriveMotion.duration(
                                          context,
                                          150,
                                        ),
                                        style: DefaultTextStyle.of(context)
                                            .style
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
                                      AnimatedSwitcher(
                                        duration: DriveMotion.duration(
                                          context,
                                          200,
                                        ),
                                        switchInCurve: DriveMotion.springOut,
                                        switchOutCurve: DriveMotion.easeIn,
                                        child: showTelemetryHelp
                                            ? Padding(
                                                key: const ValueKey<String>(
                                                  'telemetry-help-visible',
                                                ),
                                                padding: const EdgeInsets.only(
                                                  left: 5,
                                                ),
                                                child: Semantics(
                                                  button: true,
                                                  label: 'How to enable Forza Horizon telemetry',
                                                  child: Container(
                                                    key: const ValueKey<String>(
                                                      'telemetry-help-button',
                                                    ),
                                                    width: 16,
                                                    height: 16,
                                                    alignment: Alignment.center,
                                                    decoration: BoxDecoration(
                                                      color: DrivePalette
                                                          .amberContainer,
                                                      border: Border.all(
                                                        color: DrivePalette
                                                            .accentAmber,
                                                      ),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Text(
                                                      '?',
                                                      style: TextStyle(
                                                        color: DrivePalette
                                                            .onAmberContainer,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        fontFamily:
                                                            'Space Mono',
                                                        height: 1.0,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : const SizedBox.shrink(
                                                key: ValueKey<String>(
                                                  'telemetry-help-hidden',
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 7,
                            fit: FlexFit.tight,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    if (mapLabel != null &&
                                        constraints.maxWidth >=
                                            280) ...<Widget>[
                                      Text(
                                        mapLabel,
                                        maxLines: 1,
                                        style: const TextStyle(
                                          color: DrivePalette.slateMuted,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    AnimatedNumber(
                                      value: hasRpm ? rpm : 0.0,
                                      duration: const Duration(
                                        milliseconds: 110,
                                      ),
                                      formatter: (v) => v == 0
                                          ? '—'
                                          : '${_formatNumber(v)} RPM',
                                      style: const TextStyle(
                                        color: DrivePalette.pitWhite,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (zoneTag != null) ...<Widget>[
                                      const SizedBox(width: 6),
                                      Text(
                                        zoneTag,
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: zoneColor,
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.5,
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: shortDash ? 4 : 7),
                      _RevLedBand(
                        key: const ValueKey<String>('rev-band'),
                        value: rpmRatio,
                        compact: shortDash,
                      ),
                      if (mapLabel != null &&
                          constraints.maxWidth < 280) ...<Widget>[
                        SizedBox(height: shortDash ? 3 : 5),
                        Align(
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
                      ],
                      SizedBox(height: shortDash ? 5 : 8),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    AnimatedGearIndicator(
                                      gear: telemetry.gear,
                                      shiftActive: shiftState == true,
                                      fontSize: 64,
                                    ),
                                    const SizedBox(height: 3),
                                    AnimatedContainer(
                                      duration: DriveMotion.duration(
                                        context,
                                        180,
                                      ),
                                      curve: DriveMotion.springOut,
                                      width: telemetry.gear == null
                                          ? 28
                                          : shiftState == true
                                          ? 36
                                          : 30,
                                      height: 2.5,
                                      decoration: BoxDecoration(
                                        color: telemetry.gear == null
                                            ? DrivePalette.gunmetal
                                            : shiftState == true
                                            ? DrivePalette.racingCrimson
                                            : DrivePalette.racingBlue,
                                        borderRadius: BorderRadius.circular(2),
                                        boxShadow: telemetry.gear != null
                                            ? <BoxShadow>[
                                                BoxShadow(
                                                  color:
                                                      (shiftState == true
                                                              ? DrivePalette
                                                                    .racingCrimson
                                                              : DrivePalette
                                                                    .racingBlue)
                                                          .withValues(
                                                            alpha: 0.45,
                                                          ),
                                                  blurRadius: 8,
                                                ),
                                              ]
                                            : null,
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
                                    AnimatedNumber(
                                      value: hasSpeed ? speed : 0.0,
                                      duration: const Duration(
                                        milliseconds: 110,
                                      ),
                                      formatter: (v) =>
                                          v == 0 ? 'N/A' : v.round().toString(),
                                      style: TextStyle(
                                        color: hasSpeed
                                            ? DrivePalette.pitWhite
                                            : DrivePalette.slateMuted,
                                        fontSize: hasSpeed ? 30 : 20,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: <FontFeature>[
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
                      AnimatedSize(
                        duration: DriveMotion.duration(context, 420),
                        curve: Curves.fastOutSlowIn,
                        alignment: Alignment.topCenter,
                        child: AnimatedSwitcher(
                          duration: DriveMotion.duration(context, 340),
                          reverseDuration: DriveMotion.duration(context, 240),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            if (DriveMotion.reducedMotion(context)) {
                              return child;
                            }
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, -0.22),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: 0.90,
                                    end: 1.0,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: showSteeringBar
                              ? Padding(
                                  key: const ValueKey<String>('gyro-hud-on'),
                                  padding: EdgeInsets.only(
                                    top: shortDash ? 4 : 6,
                                  ),
                                  child: constraints.maxHeight >= 200
                                      ? _GyroHud(
                                          steering: steering,
                                          steeringDegrees: steeringDegrees,
                                          unavailable: steeringUnavailable,
                                          compact: shortDash,
                                          onRecenter: onRecenter,
                                          onTrimSteering: onTrimSteering,
                                        )
                                      : _GyroSteeringBar(
                                          steering: steering,
                                          unavailable: steeringUnavailable,
                                          onRecenter: onRecenter,
                                        ),
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey<String>('gyro-hud-off'),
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

  static String _formatNumber(num value) {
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
    this.compact = false,
    this.onRecenter,
    this.onTrimSteering,
  });

  final double steering;
  final double steeringDegrees;
  final bool unavailable;
  final bool compact;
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
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 6,
          vertical: compact ? 2 : 4,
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
            SizedBox(height: compact ? 4 : 6),
            SizedBox(
              height: compact ? 8 : 10,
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
                  AnimatedAlign(
                    alignment: Alignment(clamped, 0),
                    duration: DriveMotion.duration(context, 60),
                    curve: DriveMotion.easeOut,
                    child: Container(
                      width: 24,
                      height: compact ? 8 : 10,
                      decoration: BoxDecoration(
                        color: DrivePalette.pitWhite,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: DrivePalette.pitWhite.withValues(alpha: 0.3),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 5 : 7),
            Row(
              children: <Widget>[
                Expanded(
                  child: _HudButton(
                    label: '-15°',
                    semanticLabel: 'Trim gyro left 15 degrees',
                    enabled: trimEnabled,
                    compact: compact,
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
                    compact: compact,
                    onTap: onRecenter,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _HudButton(
                    label: '+15°',
                    semanticLabel: 'Trim gyro right 15 degrees',
                    enabled: trimEnabled,
                    compact: compact,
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
    this.compact = false,
    this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool enabled;
  final bool compact;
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
        child: PressScale(
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 80),
            curve: DriveMotion.easeOut,
            height: compact ? 24 : 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DrivePalette.pitElevated,
              border: Border.all(color: DrivePalette.gunmetal),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: enabled
                    ? DrivePalette.pitWhite
                    : DrivePalette.slateMuted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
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
                  AnimatedAlign(
                    alignment: Alignment(clamped, 0),
                    duration: DriveMotion.duration(context, 60),
                    curve: DriveMotion.easeOut,
                    child: AnimatedContainer(
                      duration: DriveMotion.duration(context, 150),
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
  const _RevLedBand({required this.value, this.compact = false, super.key});

  final double? value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final target = value ?? 0.0;
    return Semantics(
      label: value == null
          ? 'Engine RPM unavailable'
          : 'Engine RPM ${(value! * 100).round()} percent',
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: DriveMotion.duration(context, 115),
        curve: DriveMotion.easeOut,
        builder: (context, animatedRatio, _) {
          const segmentCount = 24;
          final clamped = animatedRatio.clamp(0.0, 1.0);
          final exactLit = clamped * segmentCount;
          final baseHeight = compact ? 13.0 : 16.0;
          return SizedBox(
            height: baseHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                for (var i = 0; i < segmentCount; i++) ...<Widget>[
                  Expanded(
                    child: _RevSegment(
                      index: i,
                      exactLit: exactLit,
                      baseHeight: baseHeight,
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
}

final class _RevSegment extends StatelessWidget {
  const _RevSegment({
    required this.index,
    required this.exactLit,
    required this.baseHeight,
  });

  final int index;
  final double exactLit;
  final double baseHeight;

  @override
  Widget build(BuildContext context) {
    // Stitch v2 24-segment precision shift gauge:
    // 10 emerald -> 6 amber -> 8 apex crimson.
    final baseColor = index >= 16
        ? DrivePalette.brakeRed
        : index >= 10
        ? DrivePalette.accentAmber
        : DrivePalette.throttleGreen;
    final coverage = (exactLit - index).clamp(0.0, 1.0);
    final lit = coverage > 0.01;
    final color = lit
        ? Color.lerp(DrivePalette.surfaceHighest, baseColor, coverage)!
        : DrivePalette.surfaceHighest;
    final height =
        baseHeight *
        (index >= 16
            ? 1.0
            : index >= 10
            ? 0.84
            : 0.70);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2.5),
        boxShadow: lit
            ? <BoxShadow>[
                BoxShadow(
                  color: baseColor.withValues(alpha: 0.42 * coverage),
                  blurRadius: 7 * coverage,
                ),
              ]
            : null,
      ),
    );
  }
}

final class _Indicator extends StatelessWidget {
  const _Indicator({
    required this.name,
    required this.state,
    required this.activeColor,
    required this.activeInk,
    this.activeBorderColor,
    this.beamMode,
    this.onTap,
  });

  final String name;
  final bool? state;
  final Color activeColor;
  final Color activeInk;
  final Color? activeBorderColor;
  final BeamLightMode? beamMode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final beam = beamMode;
    final bool known;
    final bool active;
    final String text;
    final String semantic;
    final Color pillBg;
    final Color pillBorder;
    final Color pillInk;
    final Color? pillGlow;
    final IconData? beamIcon;

    if (beam != null) {
      known = true;
      active = beam != BeamLightMode.off;
      text = '$name ${beam.label}';
      semantic = '$name ${beam.label.toLowerCase()}';
      (pillBg, pillBorder, pillInk, pillGlow, beamIcon) = switch (beam) {
        BeamLightMode.high => (
          DrivePalette.throttleContainer,
          DrivePalette.throttleGreen,
          DrivePalette.onThrottleContainer,
          DrivePalette.throttleGreen,
          Icons.light_mode,
        ),
        BeamLightMode.low => (
          DrivePalette.amberContainer,
          DrivePalette.accentAmber,
          DrivePalette.onAmberContainer,
          DrivePalette.accentAmber,
          Icons.wb_twilight,
        ),
        BeamLightMode.off => (
          DrivePalette.surfaceHigh,
          DrivePalette.gunmetal,
          DrivePalette.slateMuted,
          null,
          Icons.flashlight_off,
        ),
      };
    } else {
      known = state != null;
      active = state == true;
      text = known ? name : '$name —';
      semantic = known ? '$name ${active ? 'on' : 'off'}' : '$name unavailable';
      pillGlow = activeBorderColor ?? activeInk;
      pillBg = active ? activeColor : DrivePalette.surfaceHigh;
      pillBorder = active
          ? pillGlow
          : known
          ? DrivePalette.pitWhite.withValues(alpha: 0.45)
          : DrivePalette.gunmetal;
      pillInk = active
          ? activeInk
          : known
          ? DrivePalette.pitWhite
          : DrivePalette.slateMuted;
      beamIcon = null;
    }

    Widget pill = Semantics(
      button: onTap != null,
      label: semantic,
      child: AnimatedScale(
        scale: active ? 1.06 : 1.0,
        duration: DriveMotion.duration(context, 200),
        curve: DriveMotion.springOut,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow =
                constraints.hasBoundedWidth && constraints.maxWidth < 88;
            final medium =
                constraints.hasBoundedWidth && constraints.maxWidth < 112;
            return AnimatedContainer(
              duration: DriveMotion.duration(context, 220),
              curve: DriveMotion.springOut,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: pillBg,
                border: Border.all(color: pillBorder, width: active ? 1.5 : 1),
                borderRadius: BorderRadius.circular(999),
                boxShadow: active && pillGlow != null
                    ? <BoxShadow>[
                        BoxShadow(
                          color: pillGlow.withValues(alpha: 0.35),
                          blurRadius: 10,
                          spreadRadius: 0.5,
                        ),
                      ]
                    : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    AnimatedSwitcher(
                      duration: DriveMotion.duration(context, 240),
                      reverseDuration: DriveMotion.duration(context, 120),
                      switchInCurve: DriveMotion.springOut,
                      switchOutCurve: DriveMotion.easeIn,
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.4,
                          end: 1.0,
                        ).animate(animation),
                        child: RotationTransition(
                          turns: Tween<double>(
                            begin: -0.125,
                            end: 0.0,
                          ).animate(animation),
                          child: FadeTransition(
                            opacity: animation.drive(
                              Tween<double>(begin: 0.0, end: 1.0),
                            ),
                            child: child,
                          ),
                        ),
                      ),
                      child: beamIcon != null
                          ? Icon(
                              beamIcon,
                              key: ValueKey<Object>(beam ?? beamIcon),
                              color: pillInk,
                              size: 12,
                            )
                          : AnimatedContainer(
                              key: ValueKey<String>(
                                beamMode != null || name == 'LIGHTS'
                                    ? 'dot-$name-$known-$active'
                                    : 'dot-$name',
                              ),
                              duration: DriveMotion.duration(context, 220),
                              curve: DriveMotion.springOut,
                              width: active ? 6 : 5,
                              height: active ? 6 : 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: active
                                    ? activeInk
                                    : known
                                    ? DrivePalette.slateMuted
                                    : DrivePalette.gunmetal,
                                boxShadow: active && pillGlow != null
                                    ? <BoxShadow>[
                                        BoxShadow(
                                          color: pillGlow.withValues(
                                            alpha: 0.75,
                                          ),
                                          blurRadius: 6,
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                    ),
                    const SizedBox(width: 5),
                    AnimatedDefaultTextStyle(
                      duration: DriveMotion.duration(context, 200),
                      curve: DriveMotion.easeOut,
                      style: DefaultTextStyle.of(context).style.copyWith(
                        color: pillInk,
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
                      child: Text(text, maxLines: 1),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (onTap != null) {
      pill = GestureDetector(
        key: const ValueKey<String>('dashboard-lights-toggle'),
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: pill,
      );
    }
    return pill;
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
