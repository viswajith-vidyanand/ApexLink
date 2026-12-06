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
    super.key,
  });

  final SteeringMode mode;
  final double steering;
  final ValueChanged<double> onSteeringChanged;

  @override
  State<SteeringPanel> createState() => _SteeringPanelState();
}

class _SteeringPanelState extends State<SteeringPanel> {
  bool _leftPressed = false;
  bool _rightPressed = false;

  void _emitButtonSteering() {
    widget.onSteeringChanged(
      digitalSteering(
        leftPressed: _leftPressed,
        rightPressed: _rightPressed,
      ),
    );
  }

  void _setButton({required bool left, required bool pressed}) {
    setState(() {
      if (left) {
        _leftPressed = pressed;
      } else {
        _rightPressed = pressed;
      }
    });
    _emitButtonSteering();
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
            padding: const EdgeInsets.all(12),
            child: Column(
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    switch (widget.mode) {
                      SteeringMode.gyro => 'GYRO STEERING',
                      SteeringMode.wheel => 'TOUCH STEERING',
                      SteeringMode.buttons => 'BUTTON STEERING',
                    },
                    style: const TextStyle(
                      color: DrivePalette.mutedInk,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Expanded(
                  child: switch (widget.mode) {
                    SteeringMode.buttons => _ButtonSteering(
                      leftPressed: _leftPressed,
                      rightPressed: _rightPressed,
                      onChanged: _setButton,
                    ),
                    SteeringMode.wheel => _TouchWheel(
                      steering: widget.steering,
                      onChanged: widget.onSteeringChanged,
                    ),
                    SteeringMode.gyro => _GyroWheel(steering: widget.steering),
                  },
                ),
                if (widget.mode == SteeringMode.gyro)
                  Text(
                    'TILT · CENTER AT 0°',
                    style: TextStyle(
                      color: DrivePalette.mutedInk.withValues(alpha: 0.85),
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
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
  });

  final bool leftPressed;
  final bool rightPressed;
  final void Function({required bool left, required bool pressed}) onChanged;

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
            onChanged: (pressed) => onChanged(left: true, pressed: pressed),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SteerButton(
            key: const ValueKey<String>('right-steer-button'),
            label: 'HOLD RIGHT',
            icon: Icons.arrow_forward,
            pressed: rightPressed,
            onChanged: (pressed) => onChanged(left: false, pressed: pressed),
          ),
        ),
      ],
    );
  }
}

final class _SteerButton extends StatelessWidget {
  const _SteerButton({
    required this.label,
    required this.icon,
    required this.pressed,
    required this.onChanged,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool pressed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        decoration: BoxDecoration(
          color: pressed ? DrivePalette.amber : DrivePalette.asphalt,
          border: Border.all(
            color: pressed ? DrivePalette.ink : DrivePalette.mutedInk,
            width: pressed ? 3 : 1.5,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, color: pressed ? DrivePalette.asphalt : DrivePalette.ink),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: pressed ? DrivePalette.asphalt : DrivePalette.ink,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _TouchWheel extends StatelessWidget {
  const _TouchWheel({required this.steering, required this.onChanged});

  final double steering;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        void update(Offset position) {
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

final class _GyroWheel extends StatelessWidget {
  const _GyroWheel({required this.steering});

  final double steering;

  @override
  Widget build(BuildContext context) {
    return _WheelGraphic(steering: steering);
  }
}

final class _WheelGraphic extends StatelessWidget {
  const _WheelGraphic({required this.steering});

  final double steering;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 158,
        height: 158,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            CustomPaint(
              size: const Size(158, 158),
              painter: _WheelPainter(steering),
            ),
            Column(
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
          ],
        ),
      ),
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
    final paint = Paint()
      ..color = DrivePalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(steering * math.pi * 0.75);
    canvas.drawCircle(Offset.zero, radius, paint);
    canvas.drawLine(Offset(-radius + 5, 0), Offset(radius - 5, 0), paint);
    canvas.drawLine(Offset.zero, Offset(0, radius - 5), paint);
    canvas.drawCircle(
      Offset.zero,
      30,
      Paint()..color = DrivePalette.route,
    );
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
