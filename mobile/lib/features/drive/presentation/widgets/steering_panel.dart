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

  late final AnimationController _modeController = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 210),
  );

  late final AnimationController _recenterController = AnimationController(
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
    }
  }

  @override
  void dispose() {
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
      digitalSteering(
        leftPressed: _leftPressed,
        rightPressed: _rightPressed,
      ),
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
    final modeCurve = CurvedAnimation(
      parent: _modeController,
      curve: DriveMotion.easeOut,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.steering),
      duration: DriveMotion.duration(context, 65),
      curve: DriveMotion.easeOut,
      builder: (context, animatedSteering, _) {
        return Container(
          decoration: BoxDecoration(
            color: DrivePalette.pitSlate,
            border: Border.all(color: DrivePalette.gunmetal),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Stack(
              children: <Widget>[
                if (widget.mode != SteeringMode.buttons)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _TelemetryHorizonPainter(animatedSteering),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: <Widget>[
                      Align(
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
                      Expanded(
                        child: FadeTransition(
                          opacity: Tween<double>(
                            begin: 0.45,
                            end: 1.0,
                          ).animate(modeCurve),
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.96,
                              end: 1.0,
                            ).animate(modeCurve),
                            child: switch (widget.mode) {
                              SteeringMode.buttons => _ButtonSteering(
                                leftPressed: _leftPressed,
                                rightPressed: _rightPressed,
                                onChanged: _setButton,
                                enabled: widget.enabled,
                                resetGeneration: widget.resetGeneration,
                              ),
                              SteeringMode.wheel => _TouchWheel(
                                steering: animatedSteering,
                                onChanged: widget.onSteeringChanged,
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
                              onPressed:
                                  widget.enabled ? _handleRecenter : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: widget.sensorError == null
                                    ? _recenterActive
                                          ? DrivePalette.racingBlue
                                          : DrivePalette.pitWhite
                                    : DrivePalette.cautionAmber,
                                backgroundColor: DrivePalette.trackWell,
                                side: BorderSide(
                                  color: _recenterActive
                                      ? DrivePalette.racingBlue
                                      : DrivePalette.gunmetal,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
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
      children: <Widget>[
        Expanded(
          child: _SteerButton(
            key: const ValueKey<String>('left-steer-button'),
            label: 'HOLD LEFT',
            icon: Icons.arrow_back_rounded,
            pressed: leftPressed,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: (pressed) => onChanged(left: true, pressed: pressed),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SteerButton(
            key: const ValueKey<String>('right-steer-button'),
            label: 'HOLD RIGHT',
            icon: Icons.arrow_forward_rounded,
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

final class _SteerButton extends StatefulWidget {
  const _SteerButton({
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
  State<_SteerButton> createState() => _SteerButtonState();
}

class _SteerButtonState extends State<_SteerButton> {
  final Set<int> _pointers = <int>{};
  bool _semanticHeld = false;

  @override
  void didUpdateWidget(_SteerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || oldWidget.resetGeneration != widget.resetGeneration) {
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
    final foreground = DrivePalette.pitWhite;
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
          scale: widget.pressed ? 0.955 : 1.0,
          duration: DriveMotion.duration(context, 75),
          curve: DriveMotion.easeOut,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 100),
            curve: DriveMotion.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: widget.pressed
                  ? DrivePalette.racingBlue
                  : DrivePalette.pitElevated,
              border: Border.all(
                color: widget.pressed
                    ? DrivePalette.pitWhite
                    : DrivePalette.gunmetal,
                width: widget.pressed ? 2.5 : 1.5,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(widget.icon, color: foreground),
                const SizedBox(height: 6),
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
    required this.steering,
    required this.onChanged,
    required this.enabled,
    required this.resetGeneration,
  });

  final double steering;
  final ValueChanged<double> onChanged;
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
    if (!widget.enabled || oldWidget.resetGeneration != widget.resetGeneration) {
      _activePointer = null;
    }
  }

  void _update(PointerEvent event, double width) {
    if (!mounted || !widget.enabled || _activePointer != event.pointer) return;
    final radius = width / 2;
    if (radius <= 0) return;
    widget.onChanged(((event.localPosition.dx - radius) / radius).clamp(-1.0, 1.0));
  }

  void _release(PointerEvent event) {
    if (!mounted || _activePointer != event.pointer) return;
    _activePointer = null;
    widget.onChanged(0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          key: const ValueKey<String>('touch-wheel'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (!widget.enabled || _activePointer != null) return;
            _activePointer = event.pointer;
            _update(event, constraints.maxWidth);
          },
          onPointerMove: (event) => _update(event, constraints.maxWidth),
          onPointerUp: _release,
          onPointerCancel: _release,
          child: _WheelGraphic(steering: widget.steering),
        );
      },
    );
  }
}

final class _WheelGraphic extends StatelessWidget {
  const _WheelGraphic({
    required this.steering,
    this.sensorUnavailable = false,
  });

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
        return Center(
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
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        sensorUnavailable ? '—' : '${(steering * 100).round()}%',
                        style: const TextStyle(
                          color: DrivePalette.pitWhite,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      Text(
                        sensorUnavailable ? 'USE WHEEL' : 'STEER',
                        style: TextStyle(
                          color: sensorUnavailable
                              ? DrivePalette.cautionAmber
                              : DrivePalette.slateMuted,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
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

final class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.steering);

  final double steering;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 12;
    if (radius <= 0) return;

    final sweepAngle = steering.clamp(-1.0, 1.0) * math.pi * 0.75;

    // Outer calibrated degree rail & active swept Racing Blue arc.
    final trackRadius = radius + 8;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: trackRadius),
      -math.pi / 2 - math.pi * 0.75,
      math.pi * 1.5,
      false,
      Paint()
        ..color = DrivePalette.gunmetal.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    if (sweepAngle.abs() > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: trackRadius),
        -math.pi / 2,
        sweepAngle,
        false,
        Paint()
          ..color = DrivePalette.racingBlue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // Precision top degree reference ticks.
    final tickPaint = Paint()
      ..color = DrivePalette.slateMuted.withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final angleDeg in const <double>[-90, -45, 0, 45, 90]) {
      final rad = (angleDeg - 90) * math.pi / 180;
      canvas.drawLine(
        Offset(
          center.dx + (trackRadius - 2) * math.cos(rad),
          center.dy + (trackRadius - 2) * math.sin(rad),
        ),
        Offset(
          center.dx + (trackRadius + 3) * math.cos(rad),
          center.dy + (trackRadius + 3) * math.sin(rad),
        ),
        tickPaint,
      );
    }

    // Rotating GT steering wheel.
    final gripPaint = Paint()
      ..color = const Color(0xFF232936)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(8.0, radius * 0.16);
    final rimPaint = Paint()
      ..color = DrivePalette.pitWhite
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(3.5, radius * 0.09);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(sweepAngle);
    canvas.drawCircle(Offset.zero, radius, gripPaint);
    canvas.drawCircle(Offset.zero, radius, rimPaint);
    canvas.drawLine(Offset(-radius + 5, 0), Offset(radius - 5, 0), rimPaint);
    canvas.drawLine(Offset.zero, Offset(0, radius - 5), rimPaint);

    // 12-o'clock FIA Crimson top-dead-center racing stripe.
    canvas.drawLine(
      Offset(0, -radius - 3),
      Offset(0, -radius + 5),
      Paint()
        ..color = DrivePalette.racingCrimson
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // Sculpted center motorsport telemetry hub.
    final hubR = radius * 0.36;
    canvas.drawCircle(Offset.zero, hubR, Paint()..color = DrivePalette.carbon);
    canvas.drawCircle(
      Offset.zero,
      hubR,
      Paint()
        ..color = DrivePalette.racingBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter oldDelegate) => oldDelegate.steering != steering;
}

final class _TelemetryHorizonPainter extends CustomPainter {
  const _TelemetryHorizonPainter(this.steering);

  final double steering;

  @override
  void paint(Canvas canvas, Size size) {
    final ribbonPaint = Paint()
      ..color = DrivePalette.racingBlue.withValues(alpha: 0.14)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final centerlinePaint = Paint()
      ..color = DrivePalette.pitWhite.withValues(alpha: 0.15)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final y = size.height * 0.54;
    final halfSpan = size.width * 0.38;

    canvas.save();
    canvas.translate(size.width / 2, y);
    canvas.rotate(steering * -0.18);
    canvas.drawLine(Offset(-halfSpan, 0), Offset(halfSpan, 0), ribbonPaint);

    const dashCount = 5;
    final step = (halfSpan * 2) / dashCount;
    for (var i = 0; i < dashCount; i++) {
      final startX = -halfSpan + i * step + 4;
      final endX = startX + step * 0.45;
      canvas.drawLine(Offset(startX, 0), Offset(endX, 0), centerlinePaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TelemetryHorizonPainter oldDelegate) =>
      oldDelegate.steering != steering;
}
