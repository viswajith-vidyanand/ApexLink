import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class SteeringPanel extends StatefulWidget {
  const SteeringPanel({
    required this.mode,
    required this.steering,
    required this.onSteeringChanged,
    this.onRecenter,
    this.sensorError,
    this.enabled = true,
    this.resetGeneration = 0,
    super.key,
  });

  final SteeringMode mode;
  final double steering;
  final ValueChanged<double> onSteeringChanged;
  final VoidCallback? onRecenter;
  final Object? sensorError;
  final bool enabled;
  final int resetGeneration;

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
    duration: const Duration(milliseconds: 210),
  );

  late final CurvedAnimation _modeCurve = CurvedAnimation(
    parent: _modeController,
    curve: DriveMotion.easeOut,
  );

  late final AnimationController _recenterController =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _recenterActive = false);
        }
      });

  @override
  void didUpdateWidget(SteeringPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      final duration = DriveMotion.duration(context, 210);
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
    // 1:1; releasing settles back to center over a short ease-out. Other
    // modes keep the snappier 65ms smoothing.
    final isWheel = widget.mode == SteeringMode.wheel;
    final steerDuration = isWheel && _wheelDragging
        ? Duration.zero
        : DriveMotion.duration(context, isWheel ? 175 : 65);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.steering),
      duration: steerDuration,
      curve: DriveMotion.easeOut,
      builder: (context, animatedSteering, _) {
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
                                child: Text(
                                  switch (widget.mode) {
                                    SteeringMode.gyro => 'GYRO STEERING',
                                    SteeringMode.wheel => 'TOUCH STEERING',
                                    SteeringMode.buttons => 'BUTTON STEERING',
                                  },
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: DrivePalette.slateMuted,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.sensorError != null
                                ? '—'
                                : '${(animatedSteering * 90).round()}°',
                            maxLines: 1,
                            style: const TextStyle(
                              color: DrivePalette.pitWhite,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: FadeTransition(
                          opacity: Tween<double>(
                            begin: 0.45,
                            end: 1.0,
                          ).animate(_modeCurve),
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.96,
                              end: 1.0,
                            ).animate(_modeCurve),
                            child: switch (widget.mode) {
                              SteeringMode.buttons => _ButtonSteering(
                                leftPressed: _leftPressed,
                                rightPressed: _rightPressed,
                                onChanged: _setButton,
                                enabled: widget.enabled,
                                resetGeneration: widget.resetGeneration,
                              ),
                              SteeringMode.wheel => _TouchWheel(
                                displaySteering: animatedSteering,
                                controlSteering: widget.steering,
                                onChanged: widget.onSteeringChanged,
                                onDragChanged: _setWheelDragging,
                                enabled: widget.enabled,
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
    required this.resetGeneration,
  });

  final bool leftPressed;
  final bool rightPressed;
  final void Function({required bool left, required bool pressed}) onChanged;
  final bool enabled;
  final int resetGeneration;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SteerPadButton(
            key: const ValueKey<String>('left-steer-button'),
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
            key: const ValueKey<String>('right-steer-button'),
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
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _pointerDown(event.pointer),
        onPointerUp: (event) => _pointerUp(event.pointer),
        onPointerCancel: (event) => _pointerUp(event.pointer),
        child: AnimatedScale(
          scale: widget.pressed ? 0.97 : 1.0,
          duration: DriveMotion.duration(context, 75),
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
    required this.resetGeneration,
  });

  /// Animated value painted by the wheel graphic.
  final double displaySteering;

  /// Latest commanded value; slider semantics adjust from this so rapid
  /// assistive actions do not compound from a mid-animation display value.
  final double controlSteering;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onDragChanged;
  final bool enabled;
  final int resetGeneration;

  @override
  State<_TouchWheel> createState() => _TouchWheelState();
}

class _TouchWheelState extends State<_TouchWheel> {
  int? _activePointer;

  @override
  void didUpdateWidget(_TouchWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _activePointer = null;
    }
  }

  void _update(PointerEvent event, double width) {
    if (!mounted || !widget.enabled || _activePointer != event.pointer) return;
    final radius = width / 2;
    if (radius <= 0) return;
    widget.onChanged(
      ((event.localPosition.dx - radius) / radius).clamp(-1.0, 1.0),
    );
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
                    key: const ValueKey<String>('touch-wheel'),
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) {
                      if (!widget.enabled || _activePointer != null) return;
                      _activePointer = event.pointer;
                      widget.onDragChanged(true);
                      _update(event, constraints.maxWidth);
                    },
                    onPointerMove: (event) =>
                        _update(event, constraints.maxWidth),
                    onPointerUp: _release,
                    onPointerCancel: _release,
                    child: _WheelGraphic(steering: widget.displaySteering),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-left-step'),
                  label: '-15°',
                  semanticLabel: 'Steer left 15 degrees',
                  enabled: widget.enabled,
                  onTap: () => widget.onChanged(
                    (widget.controlSteering - 15 / 90).clamp(-1.0, 1.0),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-recenter'),
                  label: 'Recenter',
                  semanticLabel: 'Recenter steering',
                  enabled: widget.enabled,
                  onTap: () => widget.onChanged(0),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _WheelStepButton(
                  key: const ValueKey<String>('steer-right-step'),
                  label: '+15°',
                  semanticLabel: 'Steer right 15 degrees',
                  enabled: widget.enabled,
                  onTap: () => widget.onChanged(
                    (widget.controlSteering + 15 / 90).clamp(-1.0, 1.0),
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

final class _WheelStepButton extends StatelessWidget {
  const _WheelStepButton({
    required this.label,
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;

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
          height: 34,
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

final class _WheelGraphic extends StatelessWidget {
  const _WheelGraphic({required this.steering, this.sensorUnavailable = false});

  final double steering;
  final bool sensorUnavailable;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = math.min(
          224.0,
          math.min(constraints.maxWidth * 0.85, constraints.maxHeight * 0.80),
        );
        return Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                CustomPaint(
                  size: Size(diameter, diameter),
                  painter: _WheelPainter(steering),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    key: const ValueKey<String>('steer-label-pill'),
                    width: diameter * 0.44,
                    height: diameter * 0.44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: DrivePalette.surfaceContainer.withValues(
                        alpha: 0.96,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: DrivePalette.gunmetal),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            sensorUnavailable
                                ? '—'
                                : '${(steering * 100).round()}%',
                            style: const TextStyle(
                              color: DrivePalette.pitWhite,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sensorUnavailable ? 'USE WHEEL' : 'STEER',
                            style: TextStyle(
                              color: sensorUnavailable
                                  ? DrivePalette.cautionAmber
                                  : DrivePalette.pitWhite,
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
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

final class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.steering);

  final double steering;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 18;
    if (radius <= 0) return;

    final sweepAngle = steering.clamp(-1.0, 1.0) * math.pi / 2;

    // Static dashed outer ring from the Stitch wheel treatment.
    final dashRadius = radius + 10;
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

    final ringWidth = math.max(6.0, radius * 0.10);
    final innerRadius = radius - ringWidth * 0.55;
    final hubRadius = radius * 0.34;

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
      ..strokeWidth = math.max(3.0, radius * 0.055)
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
      Offset(0, -radius - ringWidth * 0.65),
      Offset(0, -radius + ringWidth * 0.85),
      Paint()
        ..color = DrivePalette.brakeRedBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(5.0, radius * 0.10)
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Fixed center hub behind the live steering readout.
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
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter oldDelegate) =>
      oldDelegate.steering != steering;
}
