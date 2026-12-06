import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class PedalsPanel extends StatelessWidget {
  const PedalsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: <Widget>[
        Expanded(
          child: PedalPad(
            label: 'BRAKE',
            color: DrivePalette.critical,
            foreground: DrivePalette.asphalt,
          ),
        ),
        SizedBox(width: 10),
        Expanded(
          child: PedalPad(
            label: 'THROTTLE',
            color: DrivePalette.route,
            foreground: DrivePalette.ink,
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
    super.key,
  });

  final String label;
  final Color color;
  final Color foreground;
  final ValueChanged<double>? onChanged;

  @override
  State<PedalPad> createState() => _PedalPadState();
}

class _PedalPadState extends State<PedalPad> {
  int? _activePointer;
  double _value = 0;

  void _update(PointerEvent event, double height) {
    if (_activePointer != event.pointer) return;
    final next = pedalTravel(event.localPosition.dy, height: height);
    setState(() => _value = next);
    widget.onChanged?.call(next);
  }

  void _release(PointerEvent event) {
    if (_activePointer != event.pointer) return;
    setState(() {
      _activePointer = null;
      _value = 0;
    });
    widget.onChanged?.call(0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (_activePointer != null) return;
            _activePointer = event.pointer;
            _update(event, constraints.maxHeight);
          },
          onPointerMove: (event) => _update(event, constraints.maxHeight),
          onPointerUp: _release,
          onPointerCancel: _release,
          child: Container(
            padding: const EdgeInsets.all(14),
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
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: widget.foreground,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'SLIDE · RELEASE = 0',
                      style: TextStyle(
                        color: widget.foreground,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${(_value * 100).round()}%',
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
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
