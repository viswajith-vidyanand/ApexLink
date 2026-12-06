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

class _SteeringPanelState extends State<SteeringPanel> {
  bool _leftPressed = false;
  bool _rightPressed = false;

  @override
  void didUpdateWidget(SteeringPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.mode != widget.mode ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _leftPressed = false;
      _rightPressed = false;
    }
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

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DrivePalette.asphaltRaised,
        border: Border.all(color: DrivePalette.mutedInk.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _RouteTracePainter(widget.steering)),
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
                        color: DrivePalette.mutedInk,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: switch (widget.mode) {
                    SteeringMode.buttons => _ButtonSteering(
                      leftPressed: _leftPressed,
                      rightPressed: _rightPressed,
                      onChanged: _setButton,
                      enabled: widget.enabled,
                      resetGeneration: widget.resetGeneration,
                    ),
                    SteeringMode.wheel => _TouchWheel(
                      steering: widget.steering,
                      onChanged: widget.onSteeringChanged,
                      enabled: widget.enabled,
                    ),
                    SteeringMode.gyro => _WheelGraphic(steering: widget.steering),
                  },
                ),
                if (widget.mode == SteeringMode.gyro)
                  SizedBox(
                    height: 44,
                    child: TextButton(
                      onPressed: widget.enabled ? widget.onRecenter : null,
                      style: TextButton.styleFrom(
                        foregroundColor: DrivePalette.mutedInk,
                        minimumSize: const Size(48, 44),
                      ),
                      child: Text(
                        widget.sensorError == null
                            ? 'RECENTER'
                            : 'SENSOR UNAVAILABLE',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
            icon: Icons.arrow_back,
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
    final foreground = widget.pressed ? DrivePalette.asphalt : DrivePalette.ink;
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          decoration: BoxDecoration(
            color: widget.pressed ? DrivePalette.amber : DrivePalette.asphalt,
            border: Border.all(
              color: widget.pressed ? DrivePalette.ink : DrivePalette.mutedInk,
              width: widget.pressed ? 3 : 1.5,
            ),
            borderRadius: BorderRadius.circular(4),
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
    );
  }
}

final class _TouchWheel extends StatelessWidget {
  const _TouchWheel({
    required this.steering,
    required this.onChanged,
    required this.enabled,
  });

  final double steering;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        void update(Offset position) {
          if (!enabled) return;
          final radius = constraints.maxWidth / 2;
          if (radius <= 0) return;
          onChanged(((position.dx - radius) / radius).clamp(-1.0, 1.0));
        }

        return GestureDetector(
          key: const ValueKey<String>('touch-wheel'),
          behavior: HitTestBehavior.opaque,
          onPanStart: (details) => update(details.localPosition),
          onPanUpdate: (details) => update(details.localPosition),
          onPanEnd: (_) => onChanged(0),
          onPanCancel: () => onChanged(0),
          child: _WheelGraphic(steering: steering),
        );
      },
    );
  }
}

final class _WheelGraphic extends StatelessWidget {
  const _WheelGraphic({required this.steering});

  final double steering;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = math.min(
          158.0,
          math.min(constraints.maxWidth * 0.86, constraints.maxHeight * 0.82),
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
                        '${(steering * 100).round()}%',
                        style: const TextStyle(
                          color: DrivePalette.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text(
                        'STEER',
                        style: TextStyle(
                          color: DrivePalette.mutedInk,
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
    final radius = size.shortestSide / 2 - 8;
    if (radius <= 0) return;
    final paint = Paint()
      ..color = DrivePalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, radius * 0.1);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(steering * math.pi * 0.75);
    canvas.drawCircle(Offset.zero, radius, paint);
    canvas.drawLine(Offset(-radius + 5, 0), Offset(radius - 5, 0), paint);
    canvas.drawLine(Offset.zero, Offset(0, radius - 5), paint);
    canvas.drawCircle(Offset.zero, radius * 0.34, Paint()..color = DrivePalette.route);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter oldDelegate) => oldDelegate.steering != steering;
}

final class _RouteTracePainter extends CustomPainter {
  const _RouteTracePainter(this.steering);

  final double steering;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DrivePalette.route.withValues(alpha: 0.55)
      ..strokeWidth = 18;
    final y = size.height * 0.56;
    canvas.save();
    canvas.translate(size.width / 2, y);
    canvas.rotate(steering * -0.16);
    canvas.drawLine(
      Offset(-size.width * 0.42, 0),
      Offset(size.width * 0.42, 0),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RouteTracePainter oldDelegate) =>
      oldDelegate.steering != steering;
}
