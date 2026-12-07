import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class DriveSettingsResult {
  const DriveSettingsResult({
    required this.settings,
    this.openConnection = false,
    this.recenterNow = false,
  });

  final DriveSettings settings;
  final bool openConnection;
  final bool recenterNow;
}

Future<DriveSettingsResult?> showDriveSettingsSheet(
  BuildContext context, {
  required DriveSettings current,
}) {
  return Navigator.of(context).push<DriveSettingsResult>(
    MaterialPageRoute<DriveSettingsResult>(
      builder: (context) => _DriveSettingsPage(current: current),
    ),
  );
}

final class _DriveSettingsPage extends StatefulWidget {
  const _DriveSettingsPage({required this.current});

  final DriveSettings current;

  @override
  State<_DriveSettingsPage> createState() => _DriveSettingsPageState();
}

class _DriveSettingsPageState extends State<_DriveSettingsPage> {
  late bool _swapSides = widget.current.swapSides;
  late TiltAxis _tiltAxis = widget.current.tiltAxis;
  late bool _invertSteering = widget.current.invertSteering;
  late double _fullLockDegrees = widget.current.fullLockDegrees;
  late double _deadZoneDegrees = widget.current.deadZoneDegrees;

  DriveSettings _buildSettings() => widget.current.copyWith(
    swapSides: _swapSides,
    tiltAxis: _tiltAxis,
    invertSteering: _invertSteering,
    fullLockDegrees: _fullLockDegrees,
    deadZoneDegrees: _deadZoneDegrees,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Back to controller',
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'DRIVING ERGONOMICS & CALIBRATION',
                          style: TextStyle(
                            color: DrivePalette.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'Configure sides, gyro axis, and steering feel',
                          style: TextStyle(
                            color: DrivePalette.mutedInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SwitchListTile(
                        key: const ValueKey<String>('swap-sides-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Swap steering & pedal sides'),
                        subtitle: Text(
                          _swapSides
                              ? 'Pedals on LEFT · Steering on RIGHT'
                              : 'Steering on LEFT · Pedals on RIGHT',
                          style: const TextStyle(color: DrivePalette.mutedInk),
                        ),
                        value: _swapSides,
                        onChanged: (value) =>
                            setState(() => _swapSides = value),
                      ),
                      const Divider(),
                      const Text(
                        'GYRO AXIS',
                        style: TextStyle(
                          color: DrivePalette.mutedInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final axis in TiltAxis.values)
                            ChoiceChip(
                              label: Text(axis.label),
                              selected: _tiltAxis == axis,
                              onSelected: (_) =>
                                  setState(() => _tiltAxis = axis),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _tiltAxis.description,
                        style: const TextStyle(
                          color: DrivePalette.mutedInk,
                          fontSize: 12,
                        ),
                      ),
                      SwitchListTile(
                        key: const ValueKey<String>('invert-steering-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Invert gyro steering direction'),
                        value: _invertSteering,
                        onChanged: (value) =>
                            setState(() => _invertSteering = value),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Full-lock tilt angle: ${_fullLockDegrees.round()}°',
                        style: const TextStyle(
                          color: DrivePalette.ink,
                          fontSize: 13,
                        ),
                      ),
                      Slider(
                        min: 25,
                        max: 90,
                        divisions: 13,
                        value: _fullLockDegrees.clamp(25, 90),
                        label: '${_fullLockDegrees.round()}°',
                        onChanged: (value) =>
                            setState(() => _fullLockDegrees = value),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: <Widget>[
                          const Text(
                            'Center dead zone:',
                            style: TextStyle(color: DrivePalette.mutedInk),
                          ),
                          for (final dz in <double>[0, 0.5, 1.5, 3.0])
                            ChoiceChip(
                              label: Text('${dz == 0 ? '0' : dz}°'),
                              selected: (_deadZoneDegrees - dz).abs() < 0.05,
                              onSelected: (_) =>
                                  setState(() => _deadZoneDegrees = dz),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(
                      DriveSettingsResult(
                        settings: _buildSettings(),
                        openConnection: true,
                      ),
                    ),
                    child: Text(
                      'LINK (${widget.current.host}:${widget.current.sessionId})',
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(
                          DriveSettingsResult(
                            settings: _buildSettings(),
                            recenterNow: true,
                          ),
                        ),
                        child: const Text('APPLY & RECENTER'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(DriveSettingsResult(settings: _buildSettings())),
                        child: const Text('SAVE'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
