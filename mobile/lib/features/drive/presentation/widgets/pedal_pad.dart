import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class PedalsPanel extends StatelessWidget {
  const PedalsPanel({
    this.enabled = true,
    this.resetGeneration = 0,
    this.onThrottleChanged,
    this.onBrakeChanged,
    super.key,
  });

  final bool enabled;
  final int resetGeneration;
  final ValueChanged<double>? onThrottleChanged;
  final ValueChanged<double>? onBrakeChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: PedalPad(
            label: 'BRAKE',
            sublabel: 'LT',
            color: DrivePalette.brakeRed,
            restColor: DrivePalette.brakeContainer,
            foreground: DrivePalette.pitWhite,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: onBrakeChanged,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PedalPad(
            label: 'THROTTLE',
            sublabel: 'RT',
            color: DrivePalette.throttleGreen,
            restColor: DrivePalette.throttleContainer,
            foreground: DrivePalette.pitWhite,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: onThrottleChanged,
          ),
        ),
      ],
    );
  }
}

final class PedalPad extends StatefulWidget {
  const PedalPad({
    required this.label,
    required this.color,
    required this.foreground,
    this.sublabel,
    this.restColor,
    this.onChanged,
    this.enabled = true,
    this.resetGeneration = 0,
    super.key,
  });

  final String label;
  final String? sublabel;
  final Color color;
  final Color? restColor;
  final Color foreground;
  final ValueChanged<double>? onChanged;
  final bool enabled;
  final int resetGeneration;

  @override
  State<PedalPad> createState() => _PedalPadState();
}

class _PedalPadState extends State<PedalPad> {
  int? _activePointer;
  double _value = 0;

  @override
  void didUpdateWidget(PedalPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _activePointer = null;
      _value = 0;
    }
  }

  void _update(PointerEvent event, double height) {
    if (!mounted || !widget.enabled || _activePointer != event.pointer) return;
    final next = pedalTravel(event.localPosition.dy, height: height);
    setState(() => _value = next);
    widget.onChanged?.call(next);
  }

  void _release(PointerEvent event) {
    if (!mounted || _activePointer != event.pointer) return;
    setState(() {
      _activePointer = null;
      _value = 0;
    });
    widget.onChanged?.call(0);
  }

  void _adjust(double delta) {
    if (!widget.enabled) return;
    final next = (_value + delta).clamp(0.0, 1.0);
    setState(() => _value = next);
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final percentage = (_value * 100).round();
    final engaged = _activePointer != null || _value > 0;
    final labelColor = widget.enabled
        ? widget.color
        : widget.color.withValues(alpha: 0.5);

    return Semantics(
      slider: true,
      label: widget.label,
      value: '$percentage percent',
      increasedValue: '${(_value * 100 + 5).clamp(0, 100).round()} percent',
      decreasedValue: '${(_value * 100 - 5).clamp(0, 100).round()} percent',
      onIncrease: () => _adjust(0.05),
      onDecrease: () => _adjust(-0.05),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 110 || constraints.maxHeight < 230;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              if (!widget.enabled || _activePointer != null) return;
              _activePointer = event.pointer;
              _update(event, constraints.maxHeight);
            },
            onPointerMove: (event) => _update(event, constraints.maxHeight),
            onPointerUp: _release,
            onPointerCancel: _release,
            child: AnimatedScale(
              scale: engaged ? 0.985 : 1.0,
              duration: DriveMotion.duration(context, 75),
              curve: DriveMotion.easeOut,
              child: AnimatedContainer(
                duration: DriveMotion.duration(context, 100),
                curve: DriveMotion.easeOut,
                decoration: BoxDecoration(
                  color: DrivePalette.trackWell,
                  border: Border.all(
                    color: engaged ? widget.foreground : widget.color,
                    width: engaged ? 2 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _PedalScalePainter(
                            tickColor: DrivePalette.slateMuted.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedFractionallySizedBox(
                          duration: DriveMotion.duration(context, 48),
                          curve: DriveMotion.easeOut,
                          widthFactor: 1,
                          heightFactor: _value,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: widget.color.withValues(alpha: 0.28),
                              border: _value > 0.01
                                  ? Border(
                                      top: BorderSide(
                                        color: widget.color,
                                        width: 2,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(compact ? 8 : 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: labelColor,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.9,
                                ),
                              ),
                            ),
                            if (!compact && widget.sublabel != null)
                              Text(
                                widget.sublabel!,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: DrivePalette.slateMuted,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            const Spacer(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$percentage%',
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: widget.foreground,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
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
              ),
            ),
          );
        },
      ),
    );
  }
}

final class _PedalScalePainter extends CustomPainter {
  const _PedalScalePainter({required this.tickColor});

  final Color tickColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = tickColor
      ..strokeWidth = 1.2;
    for (final fraction in const <double>[0.25, 0.5, 0.75]) {
      final y = size.height * fraction;
      canvas.drawLine(Offset(size.width - 14, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_PedalScalePainter oldDelegate) =>
      oldDelegate.tickColor != tickColor;
}
