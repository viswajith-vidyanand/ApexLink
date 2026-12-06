import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/control_session.dart';
import 'package:sim_racing_controller/features/drive/data/fh6_telemetry_client.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/dashboard_panel.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/pedal_pad.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/steering_panel.dart';

final class DriveScreen extends StatefulWidget {
  const DriveScreen({
    required this.telemetry,
    this.initialMode = SteeringMode.gyro,
    this.onSteeringChanged,
    this.onThrottleChanged,
    this.onBrakeChanged,
    this.tiltSamples,
    this.telemetryStream,
    this.defaultHost = '127.0.0.1',
    super.key,
  });

  final DashboardTelemetry telemetry;
  final SteeringMode initialMode;
  final ValueChanged<double>? onSteeringChanged;
  final ValueChanged<double>? onThrottleChanged;
  final ValueChanged<double>? onBrakeChanged;
  final Stream<TiltSample>? tiltSamples;
  final Stream<DashboardTelemetry>? telemetryStream;
  final String defaultHost;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen>
    with WidgetsBindingObserver {
  late SteeringMode _mode = widget.initialMode;
  StreamSubscription<TiltSample>? _tiltSubscription;
  StreamSubscription<DashboardTelemetry>? _telemetrySubscription;
  DashboardTelemetry? _liveTelemetry;
  ControlSession? _controlSession;
  Fh6TelemetryClient? _telemetryClient;
  String _connectionLabel = 'CONTROLLER OFFLINE';
  late String _lastHost = widget.defaultHost;
  int _lastSessionId = 42;
  LandscapeTiltCalculator? _tiltCalculator;
  TiltSample? _lastTiltSample;
  Object? _sensorError;
  double _steering = 0;
  double _throttle = 0;
  double _brake = 0;
  bool _controlsEnabled = true;
  bool _pauseDialogOpen = false;
  int _resetGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscribeTilt();
    _subscribeTelemetry();
  }

  @override
  void didUpdateWidget(DriveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiltSamples != widget.tiltSamples) _subscribeTilt();
    if (oldWidget.telemetryStream != widget.telemetryStream) _subscribeTelemetry();
  }

  void _subscribeTelemetry() {
    _telemetrySubscription?.cancel();
    _liveTelemetry = null;
    final stream = widget.telemetryStream;
    if (stream == null) return;
    _telemetrySubscription = stream.listen((telemetry) {
      if (mounted) setState(() => _liveTelemetry = telemetry);
    });
  }

  Future<void> _showConnection() async {
    if (_controlSession != null) {
      await _disconnect();
      return;
    }
    final settings = await showConnectionDialog(
      context,
      initialHost: _lastHost,
      initialSessionId: _lastSessionId,
    );
    if (settings == null || !mounted) return;
    await _connect(settings);
  }

  Future<void> _connect(ConnectionSettings settings) async {
    setState(() => _connectionLabel = 'CONNECTING…');
    ControlSession? session;
    Fh6TelemetryClient? client;
    try {
      session = await ControlSession.connect(
        host: settings.host,
        sessionId: settings.sessionId,
      );
      client = await Fh6TelemetryClient.bind();
      if (!mounted) {
        await session.close();
        await client.close();
        return;
      }
      _controlSession = session;
      _telemetryClient = client;
      _lastHost = settings.host;
      _lastSessionId = settings.sessionId;
      session.start();
      _telemetrySubscription?.cancel();
      _telemetrySubscription = client.telemetry.listen((telemetry) {
        if (mounted) setState(() => _liveTelemetry = telemetry);
      });
      setState(() {
        _liveTelemetry = DashboardTelemetry.unavailable();
        _connectionLabel = 'UDP OPEN · SESSION ${settings.sessionId}';
      });
    } on Object catch (error) {
      await session?.close();
      await client?.close();
      if (!mounted) return;
      setState(() => _connectionLabel = 'CONNECTION ERROR');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the connection: $error')),
      );
    }
  }

  Future<void> _disconnect() async {
    final session = _controlSession;
    final client = _telemetryClient;
    _controlSession = null;
    _telemetryClient = null;
    await _telemetrySubscription?.cancel();
    _telemetrySubscription = null;
    await session?.close();
    await client?.close();
    if (mounted) {
      setState(() {
        _liveTelemetry = null;
        _connectionLabel = 'CONTROLLER OFFLINE';
      });
    }
  }

  void _subscribeTilt() {
    _tiltSubscription?.cancel();
    _tiltCalculator = null;
    _lastTiltSample = null;
    _sensorError = null;
    final samples = widget.tiltSamples;
    if (samples == null) return;
    _tiltSubscription = samples.listen(
      (sample) {
        if (!mounted) return;
        _lastTiltSample = sample;
        _tiltCalculator ??= LandscapeTiltCalculator(neutral: sample);
        if (_mode == SteeringMode.gyro) {
          _setSteering(_tiltCalculator!.steeringFor(sample));
        }
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _sensorError = error);
        _setSteering(0);
      },
    );
  }

  void _recenter() {
    final sample = _lastTiltSample;
    if (sample != null) {
      _tiltCalculator = LandscapeTiltCalculator(neutral: sample);
    }
    _setSteering(0);
  }

  void _setSteering(double value) {
    if (!_controlsEnabled && value != 0) return;
    if (_steering == value) return;
    setState(() => _steering = value);
    widget.onSteeringChanged?.call(value);
    _controlSession?.updateSteering(value);
  }

  void _setThrottle(double value) {
    if (!_controlsEnabled && value != 0) return;
    if (_throttle == value) return;
    setState(() => _throttle = value);
    widget.onThrottleChanged?.call(value);
    _controlSession?.updateThrottle(value);
  }

  void _setBrake(double value) {
    if (!_controlsEnabled && value != 0) return;
    if (_brake == value) return;
    setState(() => _brake = value);
    widget.onBrakeChanged?.call(value);
    _controlSession?.updateBrake(value);
  }

  void _setMode(SteeringMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _resetGeneration++;
    });
    _setSteering(0);
  }

  void _neutralizeOutput() {
    _steering = 0;
    _throttle = 0;
    _brake = 0;
    widget.onSteeringChanged?.call(0);
    widget.onThrottleChanged?.call(0);
    widget.onBrakeChanged?.call(0);
    _controlSession?.neutralize();
  }

  void _suspendControls() {
    setState(() {
      _controlsEnabled = false;
      _resetGeneration++;
      _neutralizeOutput();
    });
  }

  void _resumeControls() {
    setState(() {
      _controlsEnabled = true;
      _resetGeneration++;
    });
  }

  Future<void> _pause() async {
    if (_pauseDialogOpen) return;
    _pauseDialogOpen = true;
    _suspendControls();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('DRIVE PAUSED'),
        content: const Text('All controller outputs are neutral.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('RESUME'),
          ),
        ],
      ),
    );
    _pauseDialogOpen = false;
    if (mounted) _resumeControls();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_pauseDialogOpen && !_controlsEnabled) _resumeControls();
    } else {
      _suspendControls();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tiltSubscription?.cancel();
    _telemetrySubscription?.cancel();
    _neutralizeOutput();
    _controlSession?.close();
    _telemetryClient?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.asphalt,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < constraints.maxHeight) {
              return const _PortraitMessage();
            }
            final compact = constraints.maxHeight < 350 || constraints.maxWidth < 700;
            final spacing = compact ? 8.0 : 12.0;
            return Padding(
              padding: EdgeInsets.all(spacing),
              child: Column(
                children: <Widget>[
                  _TopBar(
                    mode: _mode,
                    onModeChanged: _setMode,
                    onPause: _pause,
                    connectionLabel: _connectionLabel,
                    connected: _controlSession != null,
                    onConnection: _showConnection,
                  ),
                  SizedBox(height: spacing),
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
                            onRecenter: _recenter,
                            sensorError: _sensorError,
                            enabled: _controlsEnabled,
                            resetGeneration: _resetGeneration,
                          ),
                        ),
                        SizedBox(width: spacing),
                        Expanded(
                          flex: 38,
                          child: DashboardPanel(
                            telemetry: _liveTelemetry ?? widget.telemetry,
                          ),
                        ),
                        SizedBox(width: spacing),
                        Expanded(
                          flex: 31,
                          child: PedalsPanel(
                            key: const ValueKey<String>('pedals-panel'),
                            enabled: _controlsEnabled,
                            resetGeneration: _resetGeneration,
                            onThrottleChanged: _setThrottle,
                            onBrakeChanged: _setBrake,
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
    required this.connectionLabel,
    required this.connected,
    required this.onConnection,
  });

  final SteeringMode mode;
  final ValueChanged<SteeringMode> onModeChanged;
  final VoidCallback onPause;
  final String connectionLabel;
  final bool connected;
  final VoidCallback onConnection;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Row(
            children: <Widget>[
              IconButton(
                onPressed: onConnection,
                tooltip: connected ? 'Disconnect laptop' : 'Connect laptop',
                icon: Icon(connected ? Icons.link_off : Icons.link),
                style: IconButton.styleFrom(
                  foregroundColor: connected
                      ? DrivePalette.ink
                      : DrivePalette.amber,
                  minimumSize: const Size(48, 48),
                ),
              ),
              TextButton.icon(
                onPressed: onPause,
                icon: const Icon(Icons.pause, size: 17),
                label: const Text('PAUSE'),
                style: TextButton.styleFrom(
                  foregroundColor: DrivePalette.ink,
                  minimumSize: const Size(48, 48),
                ),
              ),
              if (constraints.maxWidth >= 700) ...<Widget>[
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        connectionLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: DrivePalette.ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const Text(
                        'PRIVATE TRUSTED LAN · MANUAL SESSION',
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
              ] else
                const Spacer(),
              for (final value in SteeringMode.values) ...<Widget>[
                _ModeTab(
                  mode: value,
                  selected: value == mode,
                  onSelected: () => onModeChanged(value),
                ),
                if (value != SteeringMode.values.last) const SizedBox(width: 5),
              ],
            ],
          );
        },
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
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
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

final class _PortraitMessage extends StatelessWidget {
  const _PortraitMessage();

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
