import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

final class SteeringPanel extends StatefulWidget {
  const SteeringPanel({
    required this.mode,
    required this.steering,
    required this.onSteeringChanged,
    this.onRecenter,
    this.sensorError,
    this.enabled = true,
    this.includeKeys = true,
    this.resetGeneration = 0,
    this.wheelLockDegrees = 90.0,
    super.key,
  });

  final SteeringMode mode;
  final double steering;
  final ValueChanged<double> onSteeringChanged;
  final VoidCallback? onRecenter;
  final Object? sensorError;
  final bool enabled;
  final bool includeKeys;
  final int resetGeneration;
  final double wheelLockDegrees;

  @override
  State<SteeringPanel> createState() => _SteeringPanelState();
}

class _SteeringPanelState extends State<SteeringPanel>
    with TickerProviderStateMixin {
  bool _leftPressed = false;
  bool _rightPressed = false;
  bool _recenterActive = false;
  bool _wheelDragging = false;

  late final AnimationController _modeController = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 280),
    animationBehavior: AnimationBehavior.preserve,
  );

  late final CurvedAnimation _modeCurve = CurvedAnimation(
    parent: _modeController,
    curve: DriveMotion.springOut,
  );

  late final AnimationController _recenterController =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _recenterActive = false);
        }
      });

  @override
  void didUpdateWidget(SteeringPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      final duration = DriveMotion.duration(context, 280);
      _modeController.duration = duration;
      if (duration == Duration.zero) {
        _modeController.value = 1;
      } else {
        _modeController.forward(from: 0);
      }
    }
    if (!widget.enabled ||
        oldWidget.mode != widget.mode ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _leftPressed = false;
      _rightPressed = false;
      _wheelDragging = false;
    }
  }

  void _setWheelDragging(bool dragging) {
    if (_wheelDragging == dragging) return;
    setState(() => _wheelDragging = dragging);
  }

  @override
  void dispose() {
    _modeCurve.dispose();
    _modeController.dispose();
    _recenterController.dispose();
    super.dispose();
  }

  void _setButton({required bool left, required bool pressed}) {
    if (!widget.enabled && pressed) return;
    setState(() {
      if (left) {
        _leftPressed = pressed;
      } else {
        _rightPressed = pressed;
      }
    });
    widget.onSteeringChanged(
      digitalSteering(leftPressed: _leftPressed, rightPressed: _rightPressed),
    );
  }

  void _handleRecenter() {
    if (!widget.enabled) return;
    widget.onRecenter?.call();
    final duration = DriveMotion.duration(context, 200);
    _recenterController.duration = duration;
    if (duration > Duration.zero) {
      setState(() => _recenterActive = true);
      _recenterController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    // While the touch wheel is being dragged the display tracks the finger
    // 1:1; releasing settles back to center with a short spring. Other
    // modes keep the snappier 65ms smoothing.
    final isWheel = widget.mode == SteeringMode.wheel;
    final steerDuration = isWheel && _wheelDragging
        ? Duration.zero
        : DriveMotion.duration(context, isWheel ? 200 : 65);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.steering),
      duration: steerDuration,
      curve: isWheel ? DriveMotion.springOut : DriveMotion.easeOut,
      builder: (context, animatedSteering, _) {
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: FadeTransition(
                          opacity: Tween<double>(
                            begin: 0.0,
                            end: 1.0,
                          ).animate(_modeCurve),
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.94,
                              end: 1.0,
                            ).animate(_modeCurve),
                            child: switch (widget.mode) {
                              SteeringMode.buttons => _ButtonSteering(
                                leftPressed: _leftPressed,
                                rightPressed: _rightPressed,
                                onChanged: _setButton,
                                enabled: widget.enabled,
                                includeKeys: widget.includeKeys,
                                resetGeneration: widget.resetGeneration,
                              ),
                              SteeringMode.wheel => _TouchWheel(
                                displaySteering: animatedSteering,
                                controlSteering: widget.steering,
                                wheelLockDegrees: widget.wheelLockDegrees,
                                onChanged: widget.onSteeringChanged,
                                onDragChanged: _setWheelDragging,
                                enabled: widget.enabled,
                                includeKeys: widget.includeKeys,
                                resetGeneration: widget.resetGeneration,
                              ),
                              SteeringMode.gyro => _WheelGraphic(
                                steering: animatedSteering,
                                sensorUnavailable: widget.sensorError != null,
                              ),
                            },
                          ),
                        ),
                      ),
                      if (widget.mode == SteeringMode.gyro)
                        AnimatedBuilder(
                          animation: _recenterController,
                          builder: (context, child) {
                            final scale = _recenterActive
                                ? 1.0 -
                                      0.06 *
                                          math.sin(
                                            _recenterController.value * math.pi,
                                          )
                                : 1.0;
                            return Transform.scale(scale: scale, child: child);
                          },
                          child: SizedBox(
                            height: 44,
                            child: OutlinedButton(
                              onPressed: widget.enabled
                                  ? _handleRecenter
                                  : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: widget.sensorError == null
                                    ? _recenterActive
                                          ? DrivePalette.throttleGreen
                                          : DrivePalette.pitWhite
                                    : DrivePalette.cautionAmber,
                                backgroundColor: DrivePalette.trackWell,
                                side: BorderSide(
                                  color: _recenterActive
                                      ? DrivePalette.throttleGreen
                                      : DrivePalette.gunmetal,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                minimumSize: const Size(110, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.sensorError == null
                                      ? 'RECENTER'
                                      : 'SENSOR UNAVAILABLE',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 8,
                  child: IgnorePointer(
                    child: Text(
                      widget.sensorError != null
                          ? '—'
                          : '${(animatedSteering * widget.wheelLockDegrees).round()}°',
                      maxLines: 1,
                      style: const TextStyle(
                        color: DrivePalette.slateMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _ButtonSteering extends StatelessWidget {
  const _ButtonSteering({
    required this.leftPressed,
    required this.rightPressed,
    required this.onChanged,
    required this.enabled,
    this.includeKeys = true,
    required this.resetGeneration,
  });

  final bool leftPressed;
  final bool rightPressed;
  final void Function({required bool left, required bool pressed}) onChanged;
  final bool enabled;
  final bool includeKeys;
  final int resetGeneration;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SteerPadButton(
            key: includeKeys
                ? const ValueKey<String>('left-steer-button')
                : null,
            label: 'HOLD LEFT',
            icon: Icons.arrow_back,
            pressed: leftPressed,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: (pressed) => onChanged(left: true, pressed: pressed),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SteerPadButton(
            key: includeKeys
                ? const ValueKey<String>('right-steer-button')
                : null,
            label: 'HOLD RIGHT',
            icon: Icons.arrow_forward,
            pressed: rightPressed,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: (pressed) => onChanged(left: false, pressed: pressed),
          ),
        ),
      ],
    );
  }
}

final class SteerPadButton extends StatefulWidget {
  const SteerPadButton({
    required this.label,
    required this.icon,
    required this.pressed,
    required this.onChanged,
    required this.enabled,
    required this.resetGeneration,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool pressed;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final int resetGeneration;

  @override
  State<SteerPadButton> createState() => SteerPadButtonState();
}

class SteerPadButtonState extends State<SteerPadButton> {
  final Set<int> _pointers = <int>{};
  bool _semanticHeld = false;

  @override
  void didUpdateWidget(SteerPadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _pointers.clear();
      _semanticHeld = false;
    }
  }

  void _pointerDown(int pointer) {
    if (!mounted || !widget.enabled) return;
    _semanticHeld = false;
    final wasEmpty = _pointers.isEmpty;
    setState(() => _pointers.add(pointer));
    if (wasEmpty) widget.onChanged(true);
  }

  void _pointerUp(int pointer) {
    if (!mounted || !_pointers.remove(pointer)) return;
    setState(() {});
    if (_pointers.isEmpty && !_semanticHeld) widget.onChanged(false);
  }

  void _toggleSemanticHold() {
    if (!widget.enabled) return;
    setState(() {
      _semanticHeld = !_semanticHeld;
      _pointers.clear();
    });
    widget.onChanged(_semanticHeld);
  }

  @override
  Widget build(BuildContext context) {
    final foreground = widget.enabled
        ? DrivePalette.pitWhite
        : DrivePalette.slateMuted;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: widget.pressed,
      label: widget.label,
      onTap: widget.enabled ? _toggleSemanticHold : null,
      child: PressRipple(
        maxRadius: 18,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => _pointerDown(event.pointer),
          onPointerUp: (event) => _pointerUp(event.pointer),
          onPointerCancel: (event) => _pointerUp(event.pointer),
          child: AnimatedScale(
            scale: widget.pressed ? 0.97 : 1.0,
            duration: DriveMotion.duration(context, 120),
            curve: DriveMotion.easeOut,
            child: AnimatedContainer(
              duration: DriveMotion.duration(context, 100),
              curve: DriveMotion.easeOut,
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
              decoration: BoxDecoration(
                color: widget.pressed
                    ? DrivePalette.pitElevated
                    : DrivePalette.trackWell,
                border: Border.all(
                  color: widget.pressed
                      ? DrivePalette.pitWhite
                      : DrivePalette.gunmetal,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: Icon(widget.icon, color: foreground, size: 38),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _TouchWheel extends StatefulWidget {
  const _TouchWheel({
    required this.displaySteering,
    required this.controlSteering,
    required this.onChanged,
    required this.onDragChanged,
    required this.enabled,
    this.includeKeys = true,
    required this.resetGeneration,
    this.wheelLockDegrees = 90.0,
  });

  /// Animated value painted by the wheel graphic.
  final double displaySteering;

  /// Latest commanded value; slider semantics adjust from this so rapid
  /// assistive actions do not compound from a mid-animation display value.
  final double controlSteering;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onDragChanged;
  final bool enabled;
  final bool includeKeys;
  final int resetGeneration;
  final double wheelLockDegrees;

  @override
  State<_TouchWheel> createState() => _TouchWheelState();
}

class _TouchWheelState extends State<_TouchWheel> {
  int? _activePointer;
  double _startSteerDeg = 0;
  double _startPointerDeg = 0;

  @override
  void didUpdateWidget(_TouchWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _activePointer = null;
    }
  }

  /// Pointer angle around the wheel centre, degrees clockwise from top
  /// (top = 0, right = 90, bottom = ±180, left = -90).
  static double _angleDeg(Offset local, double width, double height) {
    final dx = local.dx - width / 2;
    final dy = local.dy - height / 2;
    return math.atan2(dx, -dy) * 180 / math.pi;
  }

  static double _normalizeDeg(double deg) {
    var normalized = deg;
    while (normalized > 180) {
      normalized -= 360;
    }
    while (normalized <= -180) {
      normalized += 360;
    }
    return normalized;
  }

  void _begin(PointerEvent event, double width, double height) {
    if (!widget.enabled || _activePointer != null) return;
    _activePointer = event.pointer;
    _startSteerDeg = widget.controlSteering * widget.wheelLockDegrees;
    _startPointerDeg = _angleDeg(event.localPosition, width, height);
    widget.onDragChanged(true);
  }

  void _update(PointerEvent event, double width, double height) {
    if (!mounted || !widget.enabled || _activePointer != event.pointer) return;
    final radius = math.min(width, height) / 2;
    if (radius <= 0) return;
    final center = Offset(width / 2, height / 2);
    // Near the hub the angle is noise; hold the last value there.
    if ((event.localPosition - center).distance < radius * 0.22) return;
    // Angular drag relative to the grab point: rotating the finger around
    // the rim turns the wheel like a real rim, from any grab angle.
    final delta = _normalizeDeg(
      _angleDeg(event.localPosition, width, height) - _startPointerDeg,
    );
    final limit = widget.wheelLockDegrees;
    final targetDeg = (_startSteerDeg + delta).clamp(-limit, limit);
    widget.onChanged(targetDeg / limit);
  }

  void _release(PointerEvent event) {
    if (!mounted || _activePointer != event.pointer) return;
    _activePointer = null;
    widget.onDragChanged(false);
    widget.onChanged(0);
  }

  @override
  Widget build(BuildContext context) {
    final percent = (widget.controlSteering * 100).round();
    return Semantics(
      slider: true,
      label: 'Steering',
      value: '$percent%',
      increasedValue: '${(percent + 10).clamp(-100, 100)}%',
      decreasedValue: '${(percent - 10).clamp(-100, 100)}%',
      enabled: widget.enabled,
      onIncrease: widget.enabled
          ? () => widget.onChanged(
              (widget.controlSteering + 0.1).clamp(-1.0, 1.0),
            )
          : null,
      onDecrease: widget.enabled
          ? () => widget.onChanged(
              (widget.controlSteering - 0.1).clamp(-1.0, 1.0),
            )
          : null,
      child: Column(
        children: <Widget>[
          Expanded(
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Listener(
                    key: widget.includeKeys
                        ? const ValueKey<String>('touch-wheel')
                        : null,
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) => _begin(
                      event,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ),
                    onPointerMove: (event) => _update(
                      event,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ),
                    onPointerUp: _release,
                    onPointerCancel: _release,
                    child: _WheelGraphic(steering: widget.displaySteering),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              SizedBox(
                width: 38,
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-left-step'),
                  icon: Icons.chevron_left,
                  semanticLabel: 'Steer left 15 degrees',
                  enabled: widget.enabled,
                  chevronNudgeDirection: -1,
                  onTap: () => widget.onChanged(
                    (widget.controlSteering - 15 / widget.wheelLockDegrees)
                        .clamp(-1.0, 1.0),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-recenter'),
                  label: 'Recenter',
                  semanticLabel: 'Recenter steering',
                  enabled: widget.enabled,
                  onTap: () => widget.onChanged(0),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 38,
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-right-step'),
                  icon: Icons.chevron_right,
                  semanticLabel: 'Steer right 15 degrees',
                  enabled: widget.enabled,
                  chevronNudgeDirection: 1,
                  onTap: () => widget.onChanged(
                    (widget.controlSteering + 15 / widget.wheelLockDegrees)
                        .clamp(-1.0, 1.0),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _WheelStepButton extends StatefulWidget {
  const _WheelStepButton({
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
    this.label,
    this.icon,
    this.chevronNudgeDirection,
    super.key,
  });

  final String? label;
  final IconData? icon;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;
  /// -1 for up/left nudge, +1 for down/right nudge, null for no nudge
  final int? chevronNudgeDirection;

  @override
  State<_WheelStepButton> createState() => _WheelStepButtonState();
}

class _WheelStepButtonState extends State<_WheelStepButton> {
  Object? _nudgeTrigger;

  void _handleTap() {
    if (!widget.enabled) return;
    setState(() => _nudgeTrigger = Object());
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.enabled ? DrivePalette.pitWhite : DrivePalette.slateMuted;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _handleTap : null,
        child: PressRipple(
          maxRadius: 12,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 80),
            curve: DriveMotion.easeOut,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DrivePalette.pitElevated,
              border: Border.all(color: DrivePalette.gunmetal),
              borderRadius: BorderRadius.circular(999),
            ),
            child: widget.icon != null
                ? (widget.chevronNudgeDirection != null
                    ? ChevronNudge(
                        trigger: _nudgeTrigger,
                        direction: widget.chevronNudgeDirection!,
                        child: Icon(widget.icon, size: 18, color: fg),
                      )
                    : Icon(widget.icon, size: 18, color: fg))
                : Text(
                    widget.label ?? '',
                    maxLines: 1,
                    style: TextStyle(
                      color: fg,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

final class _WheelGraphic extends StatelessWidget {
  const _WheelGraphic({required this.steering, this.sensorUnavailable = false});

  final double steering;
  final bool sensorUnavailable;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = math.min(
          320.0,
          math.min(constraints.maxWidth * 0.96, constraints.maxHeight * 0.96),
        );
        return Center(
          child: SizedBox(
            key: const ValueKey<String>('wheel-graphic'),
            width: diameter,
            height: diameter,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                CustomPaint(
                  size: Size(diameter, diameter),
                  painter: _WheelPainter(steering),
                ),
                if (sensorUnavailable)
                  Container(
                    key: const ValueKey<String>('steer-label-pill'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: DrivePalette.surfaceContainer.withValues(
                        alpha: 0.96,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: DrivePalette.cautionAmber),
                    ),
                    child: const Text(
                      'USE WHEEL',
                      style: TextStyle(
                        color: DrivePalette.cautionAmber,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.steering);

  final double steering;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 11;
    if (radius <= 0) return;

    final sweepAngle = steering.clamp(-1.0, 1.0) * math.pi / 2;

    // Static dashed outer ring from the Stitch wheel treatment.
    final dashRadius = radius + 6;
    final dashPaint = Paint()
      ..color = DrivePalette.outlineVariant
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const dashCount = 56;
    for (var i = 0; i < dashCount; i++) {
      final startAngle = (i / dashCount) * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: dashRadius),
        startAngle,
        math.pi * 2 / dashCount * 0.45,
        false,
        dashPaint,
      );
    }

    final ringWidth = math.max(9.0, radius * 0.13);
    final innerRadius = radius - ringWidth * 0.52;
    final hubRadius = radius * 0.24;

    // Rotating flat ring, spokes, and top-dead-center marker.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(sweepAngle);

    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()..color = DrivePalette.trackWell,
    );
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..color = DrivePalette.onSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth,
    );

    final spokePaint = Paint()
      ..color = DrivePalette.onSurface
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(4.5, radius * 0.08)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-innerRadius, 0),
      Offset(innerRadius, 0),
      spokePaint,
    );
    canvas.drawLine(
      Offset(0, hubRadius * 0.45),
      Offset(0, innerRadius),
      spokePaint,
    );

    canvas.drawLine(
      Offset(0, -radius - ringWidth * 0.60),
      Offset(0, -radius + ringWidth * 0.78),
      Paint()
        ..color = DrivePalette.brakeRedBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(6.0, radius * 0.12)
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Clean center hub cap (no % overlay obstructing the wheel center).
    canvas.drawCircle(
      center,
      hubRadius,
      Paint()..color = DrivePalette.surfaceContainer,
    );
    canvas.drawCircle(
      center,
      hubRadius,
      Paint()
        ..color = DrivePalette.gunmetal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawCircle(
      center,
      math.max(3.0, hubRadius * 0.22),
      Paint()..color = DrivePalette.brakeRedBright,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter oldDelegate) =>
      oldDelegate.steering != steering;
}
