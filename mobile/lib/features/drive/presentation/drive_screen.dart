import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/dashboard_panel.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/pedal_pad.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/steering_panel.dart';

final class DriveScreen extends StatefulWidget {
  const DriveScreen({
    required this.telemetry,
    this.initialMode = SteeringMode.gyro,
    this.onSteeringChanged,
    super.key,
  });

  final DashboardTelemetry telemetry;
  final SteeringMode initialMode;
  final ValueChanged<double>? onSteeringChanged;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> {
  late SteeringMode _mode = widget.initialMode;
  double _steering = 0;

  void _setSteering(double value) {
    setState(() => _steering = value);
    widget.onSteeringChanged?.call(value);
  }

  void _setMode(SteeringMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    _setSteering(0);
  }

  void _pause() {
    _setSteering(0);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('DRIVE PAUSED'),
        content: const Text('Controller input is neutral in this demo.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('RESUME'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.asphalt,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 620 || constraints.maxHeight < 300) {
              return const _CompactDeviceMessage();
            }
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  _TopBar(mode: _mode, onModeChanged: _setMode, onPause: _pause),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          flex: 31,
                          child: SteeringPanel(
                            key: const ValueKey<String>('steering-panel'),
                            mode: _mode,
                            steering: _steering,
                            onSteeringChanged: _setSteering,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 38,
                          child: DashboardPanel(telemetry: widget.telemetry),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          flex: 31,
                          child: PedalsPanel(
                            key: ValueKey<String>('pedals-panel'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

final class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.mode,
    required this.onModeChanged,
    required this.onPause,
  });

  final SteeringMode mode;
  final ValueChanged<SteeringMode> onModeChanged;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: Row(
        children: <Widget>[
          TextButton.icon(
            onPressed: onPause,
            icon: const Icon(Icons.pause, size: 17),
            label: const Text('PAUSE'),
            style: TextButton.styleFrom(foregroundColor: DrivePalette.ink),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  'DEMO LINK · 24 ms',
                  style: TextStyle(
                    color: DrivePalette.ink,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                Text(
                  'SIMULATED · CONTROLLER OFFLINE',
                  style: TextStyle(
                    color: DrivePalette.amber,
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          for (final value in SteeringMode.values) ...<Widget>[
            _ModeTab(
              mode: value,
              selected: value == mode,
              onSelected: () => onModeChanged(value),
            ),
            if (value != SteeringMode.values.last) const SizedBox(width: 5),
          ],
        ],
      ),
    );
  }
}

final class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.mode,
    required this.selected,
    required this.onSelected,
  });

  final SteeringMode mode;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${mode.label} steering mode',
      child: InkWell(
        onTap: onSelected,
        borderRadius: BorderRadius.circular(3),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? DrivePalette.ink : DrivePalette.asphaltRaised,
            border: Border.all(
              color: selected ? DrivePalette.ink : DrivePalette.mutedInk,
              width: selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            mode.label,
            style: TextStyle(
              color: selected ? DrivePalette.asphalt : DrivePalette.ink,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }
}

final class _CompactDeviceMessage extends StatelessWidget {
  const _CompactDeviceMessage();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.screen_rotation, color: DrivePalette.ink, size: 40),
            SizedBox(height: 16),
            Text(
              'ROTATE TO DRIVE',
              style: TextStyle(
                color: DrivePalette.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'The driving deck needs a landscape screen.',
              textAlign: TextAlign.center,
              style: TextStyle(color: DrivePalette.mutedInk),
            ),
          ],
        ),
      ),
    );
  }
}
