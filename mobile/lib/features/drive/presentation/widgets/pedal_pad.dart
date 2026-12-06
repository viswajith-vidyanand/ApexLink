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
            color: DrivePalette.critical,
            foreground: DrivePalette.asphalt,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: onBrakeChanged,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PedalPad(
            label: 'THROTTLE',
            color: DrivePalette.route,
            foreground: DrivePalette.ink,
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
    this.onChanged,
    this.enabled = true,
    this.resetGeneration = 0,
    super.key,
  });

  final String label;
  final Color color;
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
    if (!widget.enabled || oldWidget.resetGeneration != widget.resetGeneration) {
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
          final compact = constraints.maxWidth < 110 || constraints.maxHeight < 230;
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
            child: Container(
              padding: EdgeInsets.all(compact ? 8 : 14),
              decoration: BoxDecoration(
                color: widget.color,
                border: Border.all(color: DrivePalette.ink, width: 2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Stack(
                children: <Widget>[
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: 1,
                      heightFactor: _value,
                      child: const ColoredBox(color: Color(0x24FFFFFF)),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          style: TextStyle(
                            color: widget.foreground,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      if (!compact)
                        Text(
                          'SLIDE · RELEASE = 0',
                          maxLines: 1,
                          style: TextStyle(
                            color: widget.foreground,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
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
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
