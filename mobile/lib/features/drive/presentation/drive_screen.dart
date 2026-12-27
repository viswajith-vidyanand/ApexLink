import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/control_session.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/data/fh6_telemetry_client.dart';
import 'package:sim_racing_controller/features/drive/data/game_state_client.dart';
import 'package:sim_racing_controller/features/drive/data/lan_discovery.dart';
import 'package:sim_racing_controller/features/drive/data/map_capture_client.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/hud_layout.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_angle_filter.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';
import 'package:sim_racing_controller/features/drive/presentation/deck_sheet.dart';
import 'package:sim_racing_controller/features/drive/presentation/pairing_page.dart';
import 'package:sim_racing_controller/features/drive/data/update_checker.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/game_selection_page.dart';
import 'package:sim_racing_controller/features/drive/presentation/settings_sheet.dart';
import 'package:sim_racing_controller/features/drive/presentation/gamepad_menu_navigation.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/action_deck_bar.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/dashboard_panel.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/game_switch_overlay.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/pedal_pad.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/steering_panel.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Opens the phone → PC control socket. Overridable in tests so the control
/// session's lifetime can be verified without real UDP traffic.
typedef ControlSessionConnector = Future<ControlSession> Function({
  required String host,
  required int sessionId,
  required int initialSequence,
});

final class DriveScreen extends StatefulWidget {
  const DriveScreen({
    required this.telemetry,
    this.initialMode,
    this.onSteeringChanged,
    this.onThrottleChanged,
    this.onBrakeChanged,
    this.onButtonsChanged,
    this.tiltSamples,
    this.telemetryStream,
    this.mapCaptureStream,
    this.gameStateStream,
    this.controlSessionConnector,
    this.settingsStore,
    this.enableMapCapture = true,
    this.defaultHost = '127.0.0.1',
    this.startWithPairing = false,
    this.batteryPercent,
    super.key,
  });

  final DashboardTelemetry telemetry;
  final SteeringMode? initialMode;
  final ValueChanged<double>? onSteeringChanged;
  final ValueChanged<double>? onThrottleChanged;
  final ValueChanged<double>? onBrakeChanged;
  final ValueChanged<int>? onButtonsChanged;
  final Stream<TiltSample>? tiltSamples;
  final Stream<DashboardTelemetry>? telemetryStream;
  final Stream<MapCaptureFrame>? mapCaptureStream;

  /// Optional game-state feed replacing the bridge's UDP 20132 listener
  /// (used by tests and previews to drive auto-detection deterministically).
  final Stream<GameStateMessage>? gameStateStream;
  final ControlSessionConnector? controlSessionConnector;
  final DriveSettingsStore? settingsStore;
  final bool enableMapCapture;
  final String defaultHost;

  /// When true the app opens on the scan-to-pair screen and only shows
  /// the controller after a successful connection (or an explicit
  /// offline skip when re-opened from the controller).
  final bool startWithPairing;

  /// Optional test/preview override for the phone battery % gauge in the top bar.
  final int? batteryPercent;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with WidgetsBindingObserver {
  late SteeringMode _mode = widget.initialMode ?? SteeringMode.gyro;
  bool _modeTouchedByUser = false;
  late DriveSettings _settings = DriveSettings(
    host: widget.defaultHost,
    steeringMode: widget.initialMode ?? SteeringMode.gyro,
  );
  StreamSubscription<TiltSample>? _tiltSubscription;
  StreamSubscription<DashboardTelemetry>? _telemetrySubscription;
  StreamSubscription<({int large, int small})>? _rumbleSubscription;
  Timer? _rumbleWatchdog;
  Timer? _beamPulseTimer;
  int _lastRumbleAmplitude = 0;
  StreamSubscription<MapCaptureFrame>? _mapCaptureSubscription;
  Timer? _mapCaptureExpiryTimer;
  DashboardTelemetry? _liveTelemetry;
  MapCaptureFrame? _latestMapCapture;
  ControlSession? _controlSession;
  TelemetryClient? _telemetryClient;
  MapCaptureClient? _mapCaptureClient;
  String _connectionLabel = 'CONTROLLER OFFLINE';
  LandscapeTiltCalculator? _tiltCalculator;
  TiltSample? _lastTiltSample;
  Object? _sensorError;
  double _steering = 0;
  double _smoothedSteering = 0;
  double _calibrationSumX = 0;
  double _calibrationSumY = 0;
  double _calibrationSumZ = 0;
  int _calibrationCount = 0;
  double _calibrationGyroSumY = 0;
  double _calibrationGyroSumZ = 0;
  static const int _gyroCalibrationSamples = 12;
  final SteeringAngleFilter _steeringFilter = SteeringAngleFilter(
    correctionGain: 0.02,
  );
  double _neutralAngleRad = 0;
  double _gyroBiasRate = 0;
  int _lastMotionTimestampMs = 0;

  /// Fine steering trim (degrees) adjusted by the gyro HUD -15°/+15°
  /// buttons; reset whenever neutral is recalibrated.
  double _gyroTrimDegrees = 0;
  double _throttle = 0;
  double _brake = 0;
  bool _leftSteerPressed = false;
  bool _rightSteerPressed = false;
  final Map<String, bool> _pressedDeckSlots = <String, bool>{};
  String? _lastHapticGear;
  int _deckButtonMask = 0;
  int _sheetButtonMask = 0;
  int _lastSentButtons = 0;
  int _nextSequence = 0;
  bool _controlsEnabled = true;
  bool _locked = false;
  bool _connecting = false;
  static const services.MethodChannel _deviceChannel = services.MethodChannel(
    'com.simracing.apexlink/device',
  );
  int? _liveBatteryPercent;
  late bool _pairingVisible = widget.startWithPairing;
  bool _pairingCanSkip = false;
  bool _gameSelectionOpen = false;
  bool _gameSwitching = false;
  bool _shellExiting = false;
  bool _openingSettings = false;

  // Live game detection / HUD auto-switch state.
  static const Duration _gameDetectTimeout = Duration(milliseconds: 1000);
  GameStateClient? _gameStateClient;
  StreamSubscription<GameStateMessage>? _gameStateSubscription;
  bool _hasReceivedGameState = false;
  Game? _reportedGame;
  Game? _followedGame;
  bool _detectingEntry = false;
  bool _enteringHud = false;
  int _entryGeneration = 0;
  Game? _pendingAutoSelectedGame;
  Game? _pendingAutoSwitch;
  bool _autoSwitchRunning = false;
  Completer<void>? _gameSwitchDone;
  int _gameTransitionGeneration = 0;
  _ActiveGameTransition? _activeGameTransition;

  /// Gamepad menu navigation service.
  late final GamepadMenuNavigation _gamepadMenuNav =
      GamepadMenuNavigation.instance;

  bool _menuOpen = false;
  bool _updateChecked = false;
  int _hudTransitionGen = 0;
  int _hudTransitionDir = 0;
  Set<String> _enteringHudIds = const <String>{};
  List<_ExitingHudBlock> _exitingHudBlocks = const <_ExitingHudBlock>[];
  Timer? _exitingHudTimer;
  bool _pauseDialogOpen = false;
  int _resetGeneration = 0;
  BeamLightMode? _beamMode;
  void _handleMenuAction(MenuAction action) {
    if (!_menuOpen || !_gamepadMenuNav.isActive) return;

    switch (action) {
      case MenuAction.navigateUp:
        _navigateFocus(FocusNavigationDirection.up);
        break;
      case MenuAction.navigateDown:
        _navigateFocus(FocusNavigationDirection.down);
        break;
      case MenuAction.navigateLeft:
        _navigateFocus(FocusNavigationDirection.left);
        break;
      case MenuAction.navigateRight:
        _navigateFocus(FocusNavigationDirection.right);
        break;
      case MenuAction.select:
        _triggerSelect();
        break;
      case MenuAction.back:
        _handleBack();
        break;
      case MenuAction.toggleMenu:
        _toggleMenu();
        break;
    }
  }

  void _navigateFocus(FocusNavigationDirection direction) {
    final focusNode = FocusManager.instance.primaryFocus;
    if (focusNode == null) return;

    switch (direction) {
      case FocusNavigationDirection.up:
        focusNode.requestFocus();
        break;
      case FocusNavigationDirection.down:
        focusNode.requestFocus();
        break;
      case FocusNavigationDirection.left:
        focusNode.requestFocus();
        break;
      case FocusNavigationDirection.right:
        focusNode.requestFocus();
        break;
    }
  }

  void _triggerSelect() {
    final focusNode = FocusManager.instance.primaryFocus;
    if (focusNode != null) {
      // Tap the focused widget if it's a button or similar
      final gestureBinding = WidgetsBinding.instance;
      gestureBinding.handlePointerEvent(
        PointerDownEvent(position: Offset.zero, kind: PointerDeviceKind.mouse),
      );
      gestureBinding.handlePointerEvent(
        PointerUpEvent(position: Offset.zero, kind: PointerDeviceKind.mouse),
      );
    }
  }

  void _handleBack() {
    if (_pairingVisible) {
      _setPairingVisible(false);
    } else if (_openingSettings) {
      Navigator.of(context).pop();
    } else if (_locked) {
      setState(() => _locked = false);
    }
  }

  void _toggleMenu() {
    if (_pairingVisible) {
      _setPairingVisible(false);
    } else if (_openingSettings) {
      Navigator.of(context).pop();
    } else if (!_locked) {
      _openSettingsSheet();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _applyOrientation();
    _loadPersistedSettings();
    _refreshBatteryLevel();
    _subscribeTilt();
    _subscribeTelemetry();
    _subscribeMapCapture();

    // Initialize gamepad menu navigation
    _gamepadMenuNav.initialize(_settings);
    _gamepadMenuNav.onMenuAction.listen(_handleMenuAction);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkForUpdates());
    });
  }

  Future<void> _refreshBatteryLevel() async {
    if (widget.batteryPercent != null) return;
    try {
      final level = await _deviceChannel.invokeMethod<int>('getBatteryLevel');
      if (mounted && level != null && level >= 0 && level <= 100) {
        setState(() => _liveBatteryPercent = level);
      }
    } on Object {
      // Device battery query is unsupported in desktop widget tests.
    }
  }

  @override
  void didUpdateWidget(DriveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiltSamples != widget.tiltSamples) {
      _subscribeTilt();
    }
    if (oldWidget.telemetryStream != widget.telemetryStream) {
      _subscribeTelemetry();
    }
    if (oldWidget.mapCaptureStream != widget.mapCaptureStream) {
      _subscribeMapCapture();
    }
  }

  Future<void> _applySystemUiMode() async {
    try {
      await services.SystemChrome.setEnabledSystemUIMode(
        services.SystemUiMode.immersiveSticky,
      );
    } on Object {
      // System UI mode control is best-effort (desktop previews, tests).
    }
  }

  Future<void> _applyOrientation() async {
    await _applySystemUiMode();
    try {
      await services.SystemChrome.setPreferredOrientations(
        _pairingVisible
            ? const <services.DeviceOrientation>[
                services.DeviceOrientation.portraitUp,
              ]
            : const <services.DeviceOrientation>[
                services.DeviceOrientation.landscapeLeft,
                services.DeviceOrientation.landscapeRight,
              ],
      );
    } on Object {
      // Orientation locking is best-effort (desktop previews, tests).
    }
  }

  void _setPairingVisible(bool visible, {bool canSkip = false}) {
    if (!mounted) return;
    setState(() {
      _pairingVisible = visible;
      _pairingCanSkip = canSkip;
      _menuOpen = visible;
      if (!visible) {
        _detectingEntry = false;
        if (_controlSession != null) {
          _followedGame ??= _settings.game;
        }
      }
    });
    _applyOrientation();
    _gamepadMenuNav.onMenuOpened();
  }

  Future<void> _loadPersistedSettings() async {
    final store = widget.settingsStore;
    if (store == null) return;
    final loaded = await store.load();
    if (!mounted) return;
    // Motion is app-owned: a saved opt-out applies globally, but an OS
    // "remove animations" setting must never decide this for the user.
    DriveMotion.motionEnabled = loaded.motionEnabled;
    setState(() {
      _settings = loaded;
      _nextSequence = loaded.nextSequence > 0 ? loaded.nextSequence + 60 : 0;
      if (widget.initialMode == null && !_modeTouchedByUser) {
        _mode = loaded.steeringMode;
      }
      _rebuildTiltCalculator();
    });
    if (widget.startWithPairing &&
        loaded.autoReconnect &&
        loaded.hasPairedHost) {
      final addr = InternetAddress.tryParse(loaded.host);
      if (addr != null) {
        final found = await LanDiscovery.discover(
          timeout: const Duration(milliseconds: 900),
          broadcastAddress: addr,
        );
        if (!mounted || found.isEmpty) return;
      }
      final ok = await _attemptConnect(
        ConnectionSettings(host: loaded.host, sessionId: loaded.sessionId),
      );
      if (ok && mounted) {
        await _enterAfterPairing();
      }
    }
  }

  void _hapticLight() {
    if (!_settings.hapticsEnabled) return;
    try {
      services.HapticFeedback.lightImpact();
    } on Object {
      // Haptics are best-effort on unsupported devices.
    }
  }

  void _hapticMedium() {
    if (!_settings.hapticsEnabled) return;
    try {
      services.HapticFeedback.mediumImpact();
    } on Object {
      // Haptics are best-effort on unsupported devices.
    }
  }

  void _hapticSelection() {
    if (!_settings.hapticsEnabled) return;
    try {
      services.HapticFeedback.selectionClick();
    } on Object {
      // Haptics are best-effort on unsupported devices.
    }
  }

  void _handleTelemetry(DashboardTelemetry telemetry) {
    if (!mounted) return;
    final gear = telemetry.gear;
    if (gear != null && gear != _lastHapticGear) {
      if (_lastHapticGear != null &&
          _settings.hapticsEnabled &&
          _settings.hapticGearShift) {
        _hapticMedium();
      }
      _lastHapticGear = gear;
    }
    setState(() => _liveTelemetry = telemetry);
  }

  void _setSteerPad({required bool left, required bool pressed}) {
    if (!_controlsEnabled && pressed) return;
    if (pressed) _hapticLight();
    setState(() {
      if (left) {
        _leftSteerPressed = pressed;
      } else {
        _rightSteerPressed = pressed;
      }
    });
    _setSteering(
      digitalSteering(
        leftPressed: _leftSteerPressed,
        rightPressed: _rightSteerPressed,
      ),
    );
  }

  void _cycleBeamMode({bool emitToGame = true}) {
    _hapticSelection();
    setState(() {
      final current =
          _beamMode ??
          (_effectiveTelemetry().lights == true
              ? BeamLightMode.low
              : BeamLightMode.off);
      _beamMode = current.next();
    });
    if (emitToGame) {
      _pulseBeamButton();
    }
  }

  int _currentDeckMask() => XboxButton.combineMasks(<XboxButton>[
    for (final s in _settings.deckSlots)
      if (_pressedDeckSlots.containsKey(s.id)) s.button,
  ]);

  /// Emits a short LS-click pulse so the game cycles its headlight state
  /// when the dashboard beam pill is tapped (the footer Lights key already
  /// holds LS while pressed, so it passes emitToGame: false).
  void _pulseBeamButton() {
    if (!_controlsEnabled) return;
    _setDeckButtons(_currentDeckMask() | XboxButton.leftThumb.bitMask);
    _beamPulseTimer?.cancel();
    _beamPulseTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      _setDeckButtons(_currentDeckMask());
    });
  }

  void _setDeckSlotPressed(DeckSlot slot, bool pressed) {
    if (!_controlsEnabled && pressed) return;
    if (pressed) {
      _hapticLight();
      if (slot.button == XboxButton.leftThumb &&
          slot.label.toUpperCase().contains('LIGHT')) {
        _cycleBeamMode(emitToGame: false);
      }
    }
    setState(() {
      if (pressed) {
        _pressedDeckSlots[slot.id] = true;
      } else {
        _pressedDeckSlots.remove(slot.id);
      }
    });
    _setDeckButtons(_currentDeckMask());
  }

  void _saveSettings(DriveSettings updated) {
    _settings = updated;
    widget.settingsStore?.save(updated);
    _gamepadMenuNav.updateSettings(updated);
  }

  void _applyRumbleAmplitude(int amplitude) {
    final clamped = amplitude.clamp(0, 255);
    if (clamped == _lastRumbleAmplitude) return;
    _lastRumbleAmplitude = clamped;
    unawaited(
      _deviceChannel
          .invokeMethod<void>('setVibrationAmplitude', clamped)
          .catchError((Object _) {}),
    );
  }

  void _handleRumble(({int large, int small}) rumble) {
    _rumbleWatchdog?.cancel();
    // Safety: if the bridge/link goes away mid-rumble, stop within 600ms
    // (the bridge heartbeats active rumble every 250ms).
    _rumbleWatchdog = Timer(const Duration(milliseconds: 600), () {
      _applyRumbleAmplitude(0);
    });
    if (!_settings.hapticsEnabled || _pauseDialogOpen || !_controlsEnabled) {
      _applyRumbleAmplitude(0);
      return;
    }
    _applyRumbleAmplitude(
      rumble.large > rumble.small ? rumble.large : rumble.small,
    );
  }

  Future<void> _checkForUpdates({bool manual = false}) async {
    if (_updateChecked && !manual) return;
    _updateChecked = true;
    final info = await fetchLatestUpdate();
    if (!mounted) return;
    if (info == null) {
      if (manual) {
        _showUpdateSnack('No update information available right now.');
      }
      return;
    }
    if (!isUpdateAvailable(
      info,
      currentBuild: appBuildLabel,
      currentVersion: currentAppVersion,
    )) {
      if (manual) {
        _showUpdateSnack('ApexLink is up to date (v$currentAppVersion).');
      }
      return;
    }
    await showMotorsportDialog<void>(
      context: context,
      builder: (_) => _UpdateDialog(
        info: info,
        onDownload: () => _openExternalUrl(
          info.androidApkUrl.isNotEmpty ? info.androidApkUrl : info.releaseUrl,
        ),
      ),
    );
  }

  void _showUpdateSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openExternalUrl(String url) {
    if (url.isEmpty) return;
    unawaited(
      _deviceChannel
          .invokeMethod<void>('openUrl', url)
          .catchError((Object _) {}),
    );
  }

  void _subscribeTelemetry() {
    _telemetrySubscription?.cancel();
    _liveTelemetry = null;
    final stream = widget.telemetryStream;
    if (stream == null) return;
    _telemetrySubscription = stream.listen(_handleTelemetry);
  }

  void _subscribeMapCapture() {
    _mapCaptureSubscription?.cancel();
    _latestMapCapture = null;
    _mapCaptureExpiryTimer?.cancel();
    final stream = widget.mapCaptureStream;
    if (stream == null) return;
    _mapCaptureSubscription = stream.listen(_onMapCaptureFrame);
  }

  void _onMapCaptureFrame(MapCaptureFrame frame) {
    if (!mounted) return;
    _mapCaptureExpiryTimer?.cancel();
    _mapCaptureExpiryTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _latestMapCapture = null);
    });
    setState(() => _latestMapCapture = frame);
  }

  DashboardTelemetry _effectiveTelemetry() {
    final base = _liveTelemetry ?? widget.telemetry;
    final capture = _latestMapCapture;
    if (capture == null || !base.isLive || base.isDemo || base.isStale) {
      return base;
    }
    return base.copyWith(
      lights: capture.lightsOn,
      miniMap: MiniMapState.capture(capture.imageBytes),
    );
  }

  Future<void> _showConnection() async {
    if (_connecting) return;
    if (_locked) {
      _showLockedHint();
      return;
    }
    _connecting = true;
    try {
      if (_controlSession != null) {
        await _disconnect();
      }
      if (!mounted) return;
      _setPairingVisible(true, canSkip: true);
    } finally {
      _connecting = false;
    }
  }

  Future<bool> _attemptConnect(ConnectionSettings settings) async {
    if (_connecting) return false;
    _connecting = true;
    try {
      final ok = await _connect(settings);
      if (ok && mounted) {
        _recenter();
      }
      return ok;
    } finally {
      _connecting = false;
    }
  }

  Future<void> _enterAfterPairing() async {
    if (!mounted ||
        _controlSession == null ||
        _gameSelectionOpen ||
        _detectingEntry ||
        _enteringHud) {
      return;
    }
    // The bridge may have reported the running game while the connected
    // banner was still playing: go straight into that game's HUD.
    if (_hasReceivedGameState) {
      final reported = _reportedGame;
      if (reported != null) {
        await _enterDetectedGame(reported);
      } else {
        await _enterWithManualPicker();
      }
      return;
    }
    setState(() {
      _entryGeneration++;
      _detectingEntry = true;
    });
  }

  void _handleGameDetectTimeout() {
    if (!mounted || _controlSession == null || !_detectingEntry) return;
    unawaited(_enterWithManualPicker());
  }

  Future<void> _enterDetectedGame(Game game) async {
    if (!mounted || _controlSession == null || _enteringHud) return;
    _enteringHud = true;
    if (_detectingEntry && mounted) {
      setState(() => _detectingEntry = false);
    }
    try {
      if (game != _settings.game) {
        final applied = await _applySelectedGame(game);
        if (!mounted || _controlSession == null) return;
        if (!applied) {
          _enteringHud = false;
          await _enterWithManualPicker();
          return;
        }
      }
      if (!mounted || _controlSession == null) return;
      _followedGame = game;
      _hapticSelection();
      _setPairingVisible(false);
      _playGameTransition(game);
    } finally {
      _enteringHud = false;
    }
  }

  Future<void> _enterWithManualPicker() async {
    if (!mounted ||
        _controlSession == null ||
        _gameSelectionOpen ||
        _enteringHud) {
      return;
    }
    _enteringHud = true;
    if (_detectingEntry && mounted) {
      setState(() => _detectingEntry = false);
    }
    try {
      Game? picked;
      _gameSelectionOpen = true;
      _pendingAutoSelectedGame = null;
      try {
        picked = await showGameSelectionDialog(
          context,
          initialGame: _settings.game,
        );
      } finally {
        _gameSelectionOpen = false;
      }
      if (!mounted) return;
      final resolvedGame = _pendingAutoSelectedGame ?? picked;
      _pendingAutoSelectedGame = null;
      if (resolvedGame == null) return;
      final applied = await _applySelectedGame(resolvedGame);
      if (!mounted || _controlSession == null || !applied) return;
      _followedGame = resolvedGame;
      _hapticSelection();
      _setPairingVisible(false);
      _playGameTransition(resolvedGame);
    } finally {
      _gameSelectionOpen = false;
      _pendingAutoSelectedGame = null;
      _enteringHud = false;
    }
  }

  void _handleGameStateMessage(GameStateMessage message) {
    if (!mounted || _controlSession == null) return;
    // Ignore stale payloads from another paired session.
    if (message.sessionId != null && message.sessionId != _settings.sessionId) {
      return;
    }
    _hasReceivedGameState = true;
    _reportedGame = message.game;

    if (message.hasUnknownGame) {
      // A newer bridge reported a game this build does not know yet. Keep the
      // current HUD/controls alive; the manual picker still covers fallback.
      return;
    }

    final game = message.game;
    if (game == null) {
      // No supported game running right now. During post-pairing detection we
      // keep waiting for the grace timeout so a game that is still launching
      // can still auto-open its HUD; once in the HUD we simply stay put.
      _followedGame = null;
      return;
    }

    if (_detectingEntry) {
      unawaited(_enterDetectedGame(game));
      return;
    }

    if (_gameSelectionOpen) {
      // A game started while the fallback picker was open: auto-pick it.
      // Only dismiss the dialog once; later updates just replace the choice.
      final shouldDismiss = _pendingAutoSelectedGame == null;
      _pendingAutoSelectedGame = game;
      if (shouldDismiss) {
        final navigator = Navigator.of(context, rootNavigator: true);
        if (navigator.canPop()) navigator.pop();
      }
      return;
    }

    if (_pairingVisible || _controlSession == null) return;

    if (game == _followedGame) return;
    _followedGame = game;
    unawaited(_autoSwitchToGame(game));
  }

  /// Live HUD switch: rebinds only the telemetry/map listeners for [game] and
  /// plays that game's transition while the control session stays untouched.
  Future<void> _autoSwitchToGame(Game game) async {
    if (!mounted) return;
    if (_autoSwitchRunning) {
      _pendingAutoSwitch = game;
      return;
    }
    _autoSwitchRunning = true;
    try {
      Game? next = game;
      while (mounted && next != null && _controlSession != null) {
        _pendingAutoSwitch = null;
        var changed = false;
        if (next != _settings.game) {
          final applied = await _applySelectedGame(next);
          if (!mounted || _controlSession == null) return;
          if (!applied) {
            // Re-arm on the next game-state heartbeat if the swap failed.
            _followedGame = _settings.game;
            return;
          }
          changed = true;
        }
        // A transient "no game" blip followed by the same game must not replay
        // the transition for a HUD that never changed.
        if (changed) _playGameTransition(next);
        next = _pendingAutoSwitch;
      }
    } finally {
      _autoSwitchRunning = false;
    }
  }

  void _playGameTransition(Game game) {
    if (!mounted) return;
    if (DriveMotion.reducedMotion(context)) {
      if (_activeGameTransition != null) {
        setState(() => _activeGameTransition = null);
      }
      return;
    }
    setState(() {
      _gameTransitionGeneration++;
      _activeGameTransition = _ActiveGameTransition(
        game: game,
        generation: _gameTransitionGeneration,
      );
    });
  }

  void _handleGameTransitionCompleted() {
    if (!mounted || _activeGameTransition == null) return;
    setState(() => _activeGameTransition = null);
  }

  void _resetGameStateTracking() {
    _hasReceivedGameState = false;
    _reportedGame = null;
    _followedGame = null;
    _pendingAutoSwitch = null;
    _pendingAutoSelectedGame = null;
  }

  Future<void> _startGameStateListener(int sessionId) async {
    await _stopGameStateListener();
    final injected = widget.gameStateStream;
    if (injected != null) {
      _gameStateSubscription = injected.listen(
        _handleGameStateMessage,
        onError: (Object _) {},
      );
      return;
    }
    try {
      final client = await GameStateClient.bind(sessionId: sessionId);
      _gameStateClient = client;
      _gameStateSubscription = client.messages.listen(
        _handleGameStateMessage,
        onError: (Object _) {},
      );
    } on Object {
      // Live detection is optional; the manual picker remains available.
    }
  }

  Future<void> _stopGameStateListener() async {
    await _gameStateSubscription?.cancel();
    _gameStateSubscription = null;
    final client = _gameStateClient;
    _gameStateClient = null;
    await client?.close();
    _resetGameStateTracking();
  }

  /// Persists the selected game and swaps only the telemetry/map listeners.
  /// The control session stays connected throughout the transition.
  Future<bool> _applySelectedGame(Game game) async {
    // Serialize concurrent switch requests (e.g. a settings change racing a
    // live game-state update) instead of failing the later caller outright.
    while (_gameSwitching) {
      final inFlight = _gameSwitchDone;
      if (inFlight == null) return false;
      await inFlight.future;
      if (!mounted || _controlSession == null) return false;
      if (game == _settings.game) return true;
    }
    if (game == _settings.game) return true;
    final activeSession = _controlSession;
    if (activeSession == null) return false;
    _gameSwitching = true;
    final switchDone = Completer<void>();
    _gameSwitchDone = switchDone;
    TelemetryClient? nextClient;
    MapCaptureClient? nextMapClient;
    var adopted = false;
    try {
      nextClient = await TelemetryClientFactory.createClient(
        game: game,
        telemetryController: StreamController<DashboardTelemetry>.broadcast(),
        rumbleController:
            StreamController<({int large, int small})>.broadcast(),
      );
      if (!mounted || _controlSession != activeSession) return false;
      if (widget.enableMapCapture && game == Game.fh6) {
        try {
          nextMapClient = await MapCaptureClient.bind(
            sessionId: _settings.sessionId,
          );
        } on Object {
          // Mini-map capture remains optional and never blocks game entry.
        }
      }
      if (!mounted || _controlSession != activeSession) return false;

      final previousClient = _telemetryClient;
      final previousMapClient = _mapCaptureClient;
      // Clear ownership before awaiting closure so dispose cannot close the
      // same sockets a second time while this switch is in progress.
      _telemetryClient = null;
      _mapCaptureClient = null;
      await _telemetrySubscription?.cancel();
      await _rumbleSubscription?.cancel();
      await _mapCaptureSubscription?.cancel();
      _telemetrySubscription = null;
      _rumbleSubscription = null;
      _mapCaptureSubscription = null;
      await previousClient?.close();
      await previousMapClient?.close();
      if (!mounted || _controlSession != activeSession) return false;

      _telemetryClient = nextClient;
      _mapCaptureClient = nextMapClient;
      adopted = true;
      _telemetrySubscription = nextClient.telemetry.listen(_handleTelemetry);
      if (nextClient is Fh6TelemetryClient) {
        _rumbleSubscription = nextClient.rumble.listen(_handleRumble);
      }
      if (nextMapClient != null) {
        _mapCaptureSubscription = nextMapClient.frames.listen(
          _onMapCaptureFrame,
        );
      }
      _saveSettings(_settings.copyWith(game: game));
      if (!mounted) return true;
      setState(() {
        _liveTelemetry = DashboardTelemetry.unavailable();
        _latestMapCapture = null;
      });
      return true;
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not start ${game.name} telemetry: $error'),
          ),
        );
      }
      return false;
    } finally {
      if (!adopted) {
        await nextClient?.close();
        await nextMapClient?.close();
      }
      _gameSwitching = false;
      if (identical(_gameSwitchDone, switchDone)) _gameSwitchDone = null;
      switchDone.complete();
    }
  }

  Future<bool> _connect(ConnectionSettings settings) async {
    await _stopGameStateListener();
    setState(() => _connectionLabel = 'CONNECTING…');
    ControlSession? session;
    TelemetryClient? client;
    MapCaptureClient? mapClient;
    try {
      final connector = widget.controlSessionConnector;
      session = connector != null
          ? await connector(
              host: settings.host,
              sessionId: settings.sessionId,
              initialSequence: _nextSequence,
            )
          : await ControlSession.connect(
              host: settings.host,
              sessionId: settings.sessionId,
              initialSequence: _nextSequence,
            );
      // Create the appropriate telemetry client based on the selected game
      // FH6: phone listens on 20129 (PC forwards telemetry from game on 20127)
      // Sekiro: phone listens on 20128 (direct from external mod)
      client = await TelemetryClientFactory.createClient(
        game: _settings.game,
        port: null, // Use client defaults: FH6=20129, Sekiro=20128
        telemetryController: StreamController<DashboardTelemetry>.broadcast(),
        rumbleController:
            StreamController<({int large, int small})>.broadcast(),
      );
      // Check game config for map capture support (FH6 only)
      final supportsMapCapture = _settings.game == Game.fh6;
      if (widget.enableMapCapture && supportsMapCapture) {
        try {
          mapClient = await MapCaptureClient.bind(
            sessionId: settings.sessionId,
          );
        } on Object {
          // Optional mini-map capture port failure never blocks controls/telemetry.
        }
      }
      if (!mounted) {
        await session.close();
        await client.close();
        await mapClient?.close();
        return false;
      }
      _controlSession = session;
      _telemetryClient = client;
      _mapCaptureClient = mapClient;
      session.start();
      _telemetrySubscription?.cancel();
      _telemetrySubscription = client.telemetry.listen(_handleTelemetry);
      _rumbleSubscription?.cancel();
      if (client is Fh6TelemetryClient) {
        _rumbleSubscription = client.rumble.listen(_handleRumble);
      }
      if (mapClient != null) {
        _mapCaptureSubscription?.cancel();
        _mapCaptureSubscription = mapClient.frames.listen(_onMapCaptureFrame);
      }
      _saveSettings(
        _settings.copyWith(
          host: settings.host,
          sessionId: settings.sessionId,
          nextSequence: session.nextSequence,
          hasPairedHost: true,
        ),
      );
      setState(() {
        _liveTelemetry = DashboardTelemetry.unavailable();
        _latestMapCapture = null;
        _connectionLabel = 'UDP OPEN · SESSION ${settings.sessionId}';
      });
      await _startGameStateListener(settings.sessionId);
      _hapticMedium();
      return true;
    } on Object catch (error) {
      await _stopGameStateListener();
      await session?.close();
      await client?.close();
      await mapClient?.close();
      if (!mounted) return false;
      setState(() => _connectionLabel = 'CONNECTION ERROR');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the connection: $error')),
      );
      return false;
    }
  }

  Future<void> _disconnect() async {
    final session = _controlSession;
    final client = _telemetryClient;
    final mapClient = _mapCaptureClient;
    _controlSession = null;
    _telemetryClient = null;
    _mapCaptureClient = null;
    _detectingEntry = false;
    _pendingAutoSwitch = null;
    _mapCaptureExpiryTimer?.cancel();
    if (session != null) {
      _nextSequence = session.nextSequence + 1;
      _saveSettings(_settings.copyWith(nextSequence: _nextSequence));
    }
    await _telemetrySubscription?.cancel();
    _telemetrySubscription = null;
    await _mapCaptureSubscription?.cancel();
    _mapCaptureSubscription = null;
    _rumbleWatchdog?.cancel();
    await _rumbleSubscription?.cancel();
    _rumbleSubscription = null;
    _applyRumbleAmplitude(0);
    await session?.close();
    await client?.close();
    await mapClient?.close();
    await _stopGameStateListener();
    if (mounted) {
      setState(() {
        _liveTelemetry = null;
        _latestMapCapture = null;
        _connectionLabel = 'CONTROLLER OFFLINE';
        _detectingEntry = false;
        _activeGameTransition = null;
        _pendingAutoSwitch = null;
      });
    }
  }

  void _subscribeTilt() {
    _tiltSubscription?.cancel();
    _tiltCalculator = null;
    _lastTiltSample = null;
    _sensorError = null;
    _resetCalibration();
    _steeringFilter.reset();
    _lastMotionTimestampMs = 0;
    _gyroBiasRate = 0;
    _gyroTrimDegrees = 0;
    final samples = widget.tiltSamples;
    if (samples == null) return;
    _tiltSubscription = samples.listen(
      (sample) {
        if (!mounted) return;
        _lastTiltSample = sample;
        if (sample.isFinite && _sensorError != null) {
          setState(() => _sensorError = null);
        }
        if (_tiltCalculator == null) {
          if (!sample.isFinite) return;
          // Average the first samples to establish a stable neutral pose
          // instead of trusting one noisy accelerometer reading.
          _calibrationSumX += sample.x;
          _calibrationSumY += sample.y;
          _calibrationSumZ += sample.z;
          _calibrationGyroSumY += sample.gyroY;
          _calibrationGyroSumZ += sample.gyroZ;
          _calibrationCount++;
          if (_calibrationCount < _gyroCalibrationSamples) {
            _applyGyroSteering(0);
            return;
          }
          final neutral = TiltSample(
            x: _calibrationSumX / _calibrationCount,
            y: _calibrationSumY / _calibrationCount,
            z: _calibrationSumZ / _calibrationCount,
          );
          _gyroBiasRate =
              (_settings.tiltAxis == TiltAxis.wheelXY
                  ? _calibrationGyroSumZ
                  : _calibrationGyroSumY) /
              _calibrationCount;
          _resetCalibration();
          _rebuildTiltCalculator(neutral);
          _lastMotionTimestampMs = sample.timestampMs;
        }
        if (_mode == SteeringMode.gyro) {
          _applyFusedGyroSteering(sample);
        }
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _sensorError = error);
        _smoothedSteering = 0;
        _setSteering(0);
      },
    );
  }

  void _resetCalibration() {
    _calibrationSumX = 0;
    _calibrationSumY = 0;
    _calibrationSumZ = 0;
    _calibrationGyroSumY = 0;
    _calibrationGyroSumZ = 0;
    _calibrationCount = 0;
  }

  double _angleForSample(TiltSample sample) {
    return _settings.tiltAxis == TiltAxis.wheelXY
        ? math.atan2(sample.y, sample.x)
        : math.atan2(sample.x, sample.z);
  }

  /// Fuses gyroscope rotation with slow accelerometer correction so that
  /// translating/panning the phone does not steer — only rotating it does.
  void _applyFusedGyroSteering(TiltSample sample) {
    final rate =
        (_settings.tiltAxis == TiltAxis.wheelXY ? sample.gyroZ : sample.gyroY) -
        _gyroBiasRate;
    final dtSeconds = _lastMotionTimestampMs == 0 || sample.timestampMs == 0
        ? 0.0167
        : ((sample.timestampMs - _lastMotionTimestampMs) / 1000).clamp(
            0.0,
            0.1,
          );
    _lastMotionTimestampMs = sample.timestampMs;
    final filtered = _steeringFilter.update(
      accelAngleRad: _angleForSample(sample),
      gyroRateRadPerSec: rate,
      dtSeconds: dtSeconds,
    );
    final deltaDegrees =
        wrapAngleRadians(filtered - _neutralAngleRad) * 180 / math.pi +
        _gyroTrimDegrees;
    var raw = gyroSteering(
      deltaDegrees,
      fullLockDegrees: _settings.fullLockDegrees,
      deadZoneDegrees: _settings.deadZoneDegrees,
    );
    if (_settings.invertSteering) raw = -raw;
    final curved = applySteeringResponse(
      raw,
      sensitivity: _settings.steeringSensitivity,
      antiDeadzone: _settings.steeringAntiDeadzone,
    );
    _applyGyroSteering(curved);
  }

  /// Responsive low-pass + slew limiting for gyro output so hand shake is
  /// damped while turn-in and counter-steering remain immediate.
  void _applyGyroSteering(double raw) {
    if (!_controlsEnabled) {
      _smoothedSteering = 0;
      _setSteering(0);
      return;
    }
    final target = raw.clamp(-1.0, 1.0);
    var next = _smoothedSteering + 0.65 * (target - _smoothedSteering);
    final delta = (next - _smoothedSteering).clamp(-0.26, 0.26);
    next = _smoothedSteering + delta;
    if ((target - next).abs() < 0.001) next = target;
    _smoothedSteering = next;
    _setSteering(next);
  }

  void _rebuildTiltCalculator([TiltSample? neutralOverride]) {
    final neutral = neutralOverride ?? _lastTiltSample;
    if (neutral == null) return;
    _tiltCalculator = LandscapeTiltCalculator(
      neutral: neutral,
      fullLockDegrees: _settings.fullLockDegrees,
      deadZoneDegrees: _settings.deadZoneDegrees,
      axis: _settings.tiltAxis,
      invert: _settings.invertSteering,
    );
    _neutralAngleRad = _angleForSample(neutral);
    _steeringFilter.reset();
  }

  void _adjustGyroTrim(double deltaDegrees) {
    if (!_controlsEnabled) return;
    setState(() {
      _gyroTrimDegrees = (_gyroTrimDegrees + deltaDegrees).clamp(-45, 45);
    });
  }

  void _recenter() {
    // Re-run neutral averaging from the current pose and reset smoothing
    // so the next samples re-center without a steering jump.
    _gyroTrimDegrees = 0;
    _tiltCalculator = null;
    _resetCalibration();
    _steeringFilter.reset();
    _lastMotionTimestampMs = 0;
    _smoothedSteering = 0;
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

  void _syncButtons() {
    final combined = _controlsEnabled
        ? ((_deckButtonMask | _sheetButtonMask) & XboxButton.supportedMask)
        : 0;
    if (_lastSentButtons == combined) return;
    _lastSentButtons = combined;
    widget.onButtonsChanged?.call(combined);
    _controlSession?.updateButtons(combined);
  }

  void _setDeckButtons(int mask) {
    if (!_controlsEnabled && mask != 0) return;
    _deckButtonMask = mask;
    _syncButtons();
  }

  void _setSheetButtons(int mask) {
    if (!_controlsEnabled && mask != 0) return;
    _sheetButtonMask = mask;
    _syncButtons();
  }

  List<HudLayoutItem> _itemsForMode(
    SteeringMode mode, [
    DriveSettings? source,
  ]) {
    final settings = source ?? _settings;
    return settings.hudLayouts[mode.name] ?? HudLayoutDefaults.forMode(mode);
  }

  void _applyHudTransitionLocked(
    List<HudLayoutItem> before,
    List<HudLayoutItem> after, {
    required SteeringMode fromMode,
    int direction = 0,
  }) {
    if (DriveMotion.reducedMotion(context)) {
      _enteringHudIds = const <String>{};
      _exitingHudBlocks = const <_ExitingHudBlock>[];
      _exitingHudTimer?.cancel();
      return;
    }
    final beforeIds = <String>{for (final item in before) item.id};
    final afterIds = <String>{for (final item in after) item.id};
    final entering = afterIds.difference(beforeIds);
    final removed = <HudLayoutItem>[
      for (final item in before)
        if (!afterIds.contains(item.id)) item,
    ];
    _hudTransitionGen++;
    _hudTransitionDir = direction;
    _enteringHudIds = entering;
    if (removed.isNotEmpty) {
      _exitingHudBlocks = <_ExitingHudBlock>[
        for (final item in removed)
          _ExitingHudBlock(
            item: item,
            mode: fromMode,
            generation: _hudTransitionGen,
            direction: direction,
          ),
      ];
      _exitingHudTimer?.cancel();
      _exitingHudTimer = Timer(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        setState(() => _exitingHudBlocks = const <_ExitingHudBlock>[]);
      });
    } else if (_exitingHudBlocks.isNotEmpty) {
      _exitingHudTimer?.cancel();
      _exitingHudBlocks = const <_ExitingHudBlock>[];
    }
  }

  void _setMode(SteeringMode mode) {
    if (_locked) {
      _showLockedHint();
      return;
    }
    if (_mode == mode) return;
    _modeTouchedByUser = true;
    _leftSteerPressed = false;
    _rightSteerPressed = false;
    _pressedDeckSlots.clear();
    final previousMode = _mode;
    final before = _itemsForMode(previousMode);
    final after = _itemsForMode(mode);
    final direction = mode.index.compareTo(previousMode.index);
    setState(() {
      _mode = mode;
      _resetGeneration++;
      _applyHudTransitionLocked(
        before,
        after,
        fromMode: previousMode,
        direction: direction,
      );
    });
    _saveSettings(_settings.copyWith(steeringMode: mode));
    _hapticSelection();
    _smoothedSteering = 0;
    _setSteering(0);
  }

  void _toggleLock() {
    setState(() => _locked = !_locked);
  }

  void _showLockedHint() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('Race lock is active. Tap the Lock icon to unlock.'),
        ),
      );
  }

  Future<void> _openDeckSheet() async {
    final updated = await showDeckSheet(
      context,
      currentSlots: _settings.deckSlots,
      onPadButtonsChanged: _setSheetButtons,
      canEdit: !_locked,
    );
    if (updated != null && mounted && !_locked) {
      final before = _itemsForMode(_mode);
      final next = _settings.copyWith(
        deckSlots: updated,
        hudLayouts: _augmentLayoutsForSlots(_settings.hudLayouts, updated),
      );
      final after = _itemsForMode(_mode, next);
      setState(() {
        _saveSettings(next);
        _applyHudTransitionLocked(before, after, fromMode: _mode);
      });
    }
  }

  /// Ensures every quick-deck slot has a footer block in each mode
  /// layout (and that stale blocks for removed buttons disappear).
  /// Footer blocks are re-laid left-to-right in slot order; main-zone
  /// blocks keep their positions.
  static Map<String, List<HudLayoutItem>> _augmentLayoutsForSlots(
    Map<String, List<HudLayoutItem>> layouts,
    List<DeckSlot> slots,
  ) {
    const utilityIds = <String>{'lights', 'map', 'cam', 'menu', 'horn'};
    final wantedIds = <String>[];
    for (final slot in slots) {
      for (final entry in HudCatalog.footerButtons.entries) {
        if (entry.value == slot.button && !wantedIds.contains(entry.key)) {
          wantedIds.add(entry.key);
          break;
        }
      }
    }
    double widthFor(String id) => id == 'deck'
        ? 7
        : utilityIds.contains(id)
        ? 8
        : 11;
    return <String, List<HudLayoutItem>>{
      for (final entry in layouts.entries)
        entry.key: _augmentModeLayout(entry.value, wantedIds, widthFor),
    };
  }

  static List<HudLayoutItem> _augmentModeLayout(
    List<HudLayoutItem> items,
    List<String> wantedIds,
    double Function(String id) widthFor,
  ) {
    final existing = <String, HudLayoutItem>{
      for (final item in items) item.id: item,
    };
    final mainZone = <HudLayoutItem>[
      for (final item in items)
        if (item.y < 70) item,
    ];
    final footerIds = <String>[
      ...wantedIds,
      if (existing.containsKey('deck')) 'deck',
    ];
    final totalWidth =
        footerIds.fold<double>(0, (sum, id) => sum + widthFor(id)) +
        (footerIds.length - 1).clamp(0, 99);
    final scale = totalWidth > 94 ? 94 / totalWidth : 1.0;
    final footer = <HudLayoutItem>[];
    var x = 3.0;
    for (final id in footerIds) {
      final w = widthFor(id) * scale;
      final old = existing[id];
      footer.add(
        HudLayoutItem(
          id: id,
          x: x,
          y: old?.y ?? 78,
          w: w,
          h: old?.h ?? 17,
          scale: old?.scale ?? 100,
          opacity: old?.opacity ?? 95,
        ),
      );
      x += w + scale;
    }
    return <HudLayoutItem>[...mainZone, ...footer];
  }

  Future<void> _openSettingsSheet() async {
    if (_locked) {
      _showLockedHint();
      return;
    }
    if (_openingSettings) return;
    _openingSettings = true;
    try {
      // Notify gamepad navigation that a menu is opening
      _menuOpen = true;
      _gamepadMenuNav.onMenuOpened();

      // Trigger subtle shell depth settle immediately while Settings expands
      // and the gear icon completes its clockwise spin.
      if (!DriveMotion.reducedMotion(context)) {
        setState(() => _shellExiting = true);
      }
      final result = await showDriveSettingsSheet(
        context,
        current: _settings,
        onPadButtonsChanged: _setSheetButtons,
        canEdit: !_locked,
      );
      if (mounted) {
        setState(() => _shellExiting = false);
      }
      if (result == null || !mounted) return;
      // Game changes must also swap the active telemetry listener, not just
      // the saved preference. Keep the control session connected.
      if (result.settings.game != _settings.game && _controlSession != null) {
        final applied = await _applySelectedGame(result.settings.game);
        if (!applied || !mounted) return;
        _followedGame = result.settings.game;
        _playGameTransition(result.settings.game);
      }
      final before = _itemsForMode(_mode);
      final after = _itemsForMode(_mode, result.settings);
      setState(() {
        _saveSettings(result.settings);
        _rebuildTiltCalculator();
        _applyHudTransitionLocked(before, after, fromMode: _mode);
      });
      try {
        if (result.settings.keepScreenAwake) {
          await WakelockPlus.enable();
        } else {
          await WakelockPlus.disable();
        }
      } on Object {
        // Wakelock is best-effort on unsupported platforms.
      }
      if (result.recenterNow) {
        _recenter();
      }
      if (result.openConnection) {
        await _showConnection();
      }
    } finally {
      _openingSettings = false;
      _menuOpen = false;
      _gamepadMenuNav.onMenuClosed();
    }
  }

  void _neutralizeOutput() {
    _steeringFilter.reset();
    _lastMotionTimestampMs = 0;
    _smoothedSteering = 0;
    _steering = 0;
    _throttle = 0;
    _brake = 0;
    _leftSteerPressed = false;
    _rightSteerPressed = false;
    _pressedDeckSlots.clear();
    _deckButtonMask = 0;
    _sheetButtonMask = 0;
    _lastSentButtons = 0;
    widget.onSteeringChanged?.call(0);
    widget.onThrottleChanged?.call(0);
    widget.onBrakeChanged?.call(0);
    widget.onButtonsChanged?.call(0);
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
    await showMotorsportDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: DrivePalette.pitSlate,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: DrivePalette.gunmetal),
        ),
        title: const Row(
          children: <Widget>[
            Icon(
              Icons.pause_circle_outline,
              color: DrivePalette.cautionAmber,
              size: 22,
            ),
            SizedBox(width: 8),
            Text('DRIVE PAUSED'),
          ],
        ),
        content: const Text('All controller outputs are neutral.'),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: DrivePalette.racingBlue,
              foregroundColor: DrivePalette.pitWhite,
            ),
            child: const Text('RESUME'),
          ),
        ],
      ),
    );
    _pauseDialogOpen = false;
    if (mounted) _resumeControls();
  }

  Future<void> _openTelemetryHelp() async {
    final lanIp = _settings.host.trim();
    final ipInstruction = lanIp.isEmpty || lanIp == '127.0.0.1'
        ? "3. Set Data Out IP Address to your PC's LAN IP (recommended) or 127.0.0.1."
        : '3. Set Data Out IP Address to $lanIp (recommended) or 127.0.0.1.';
    await showMotorsportDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: DrivePalette.pitSlate,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: DrivePalette.gunmetal),
        ),
        title: Row(
          children: <Widget>[
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DrivePalette.amberContainer,
                border: Border.all(color: DrivePalette.accentAmber),
                shape: BoxShape.circle,
              ),
              child: const Text(
                '?',
                style: TextStyle(
                  color: DrivePalette.onAmberContainer,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'Space Mono',
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'ENABLE FH6 TELEMETRY',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Text(
            'Turn on Forza Horizon Data Out so RPM, gear, speed, slip, and trail data appear on your phone:\n\n'
            '1. Open Forza Horizon → Settings → HUD and Gameplay.\n'
            '2. Set Data Out to ON.\n'
            '$ipInstruction\n'
            '4. Set Data Out IP Port to 20127.\n'
            '5. Confirm & save HUD settings, then drive un-paused in Free Roam or Race while ApexLink Bridge is running on your PC.',
            style: const TextStyle(
              color: DrivePalette.pitWhite,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
        ),
        actions: <Widget>[
          FilledButton(
            key: const ValueKey<String>('telemetry-help-okay-button'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: DrivePalette.brakeRedBright,
              foregroundColor: const Color(0xFF2B0004),
            ),
            child: const Text(
              'OKAY',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _applySystemUiMode();
      _refreshBatteryLevel();
      if (!_pauseDialogOpen && !_controlsEnabled) _resumeControls();
    } else {
      _suspendControls();
      final session = _controlSession;
      if (session != null) {
        _nextSequence = session.nextSequence + 1;
        _saveSettings(_settings.copyWith(nextSequence: _nextSequence));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mapCaptureExpiryTimer?.cancel();
    _tiltSubscription?.cancel();
    _telemetrySubscription?.cancel();
    _mapCaptureSubscription?.cancel();
    _rumbleWatchdog?.cancel();
    _rumbleSubscription?.cancel();
    _applyRumbleAmplitude(0);
    _beamPulseTimer?.cancel();
    _exitingHudTimer?.cancel();
    final stateSubscription = _gameStateSubscription;
    if (stateSubscription != null) unawaited(stateSubscription.cancel());
    final stateClient = _gameStateClient;
    if (stateClient != null) unawaited(stateClient.close());
    _neutralizeOutput();
    final session = _controlSession;
    if (session != null) {
      _saveSettings(_settings.copyWith(nextSequence: session.nextSequence + 1));
    }
    session?.close();
    _telemetryClient?.close();
    _mapCaptureClient?.close();
    _gamepadMenuNav.dispose();
    super.dispose();
  }

  static void _noopDouble(double _) {}

  static void _noopBool(bool _) {}

  Widget _hudBlock(
    String id,
    BoxConstraints canvas, {
    bool interactive = true,
    SteeringMode? modeOverride,
  }) {
    final compactBlock = canvas.maxWidth < 700;
    final activeMode = modeOverride ?? _mode;
    return switch (id) {
      'wheel-ctrl' => SteeringPanel(
        key: interactive ? const ValueKey<String>('steering-panel') : null,
        mode: activeMode,
        steering: _steering,
        wheelLockDegrees: _settings.wheelLockDegrees,
        onSteeringChanged: interactive
            ? (raw) => _setSteering(
                activeMode == SteeringMode.wheel
                    ? applySteeringResponse(
                        raw,
                        sensitivity: _settings.steeringSensitivity,
                        antiDeadzone: _settings.steeringAntiDeadzone,
                      )
                    : raw,
              )
            : _noopDouble,
        onRecenter: interactive ? _recenter : null,
        sensorError: _sensorError,
        enabled: interactive && _controlsEnabled,
        includeKeys: interactive,
        resetGeneration: _resetGeneration,
      ),
      'steer-left' => SteerPadButton(
        key: interactive ? const ValueKey<String>('left-steer-button') : null,
        label: 'HOLD LEFT',
        icon: Icons.arrow_back,
        pressed: interactive && _leftSteerPressed,
        enabled: interactive && _controlsEnabled,
        resetGeneration: _resetGeneration,
        onChanged: interactive
            ? (pressed) => _setSteerPad(left: true, pressed: pressed)
            : _noopBool,
      ),
      'steer-right' => SteerPadButton(
        key: interactive ? const ValueKey<String>('right-steer-button') : null,
        label: 'HOLD RIGHT',
        icon: Icons.arrow_forward,
        pressed: interactive && _rightSteerPressed,
        enabled: interactive && _controlsEnabled,
        resetGeneration: _resetGeneration,
        onChanged: interactive
            ? (pressed) => _setSteerPad(left: false, pressed: pressed)
            : _noopBool,
      ),
      'telemetry' => DashboardPanel(
        key: interactive ? const ValueKey<String>('dashboard-panel') : null,
        telemetry: _effectiveTelemetry(),
        game: _settings.game,
        steering: _steering,
        steeringDegrees: _steering * _settings.fullLockDegrees,
        shiftRedlineRpm: _settings.shiftRedlineRpm,
        showSteeringBar: activeMode == SteeringMode.gyro,
        steeringUnavailable: _sensorError != null,
        beamMode: _beamMode,
        onCycleBeam: interactive && _controlsEnabled ? _cycleBeamMode : null,
        onRecenter: interactive && _sensorError == null ? _recenter : null,
        onTrimSteering: interactive && _sensorError == null && _controlsEnabled
            ? _adjustGyroTrim
            : null,
        onTelemetryHelp: interactive && _settings.game == Game.fh6
            ? _openTelemetryHelp
            : null,
      ),
      'brake' => PedalPad(
        key: interactive ? const ValueKey<String>('brake-pedal') : null,
        label: 'BRAKE',
        sublabel: 'LT',
        color: DrivePalette.brakeRed,
        restColor: DrivePalette.brakeContainer,
        foreground: DrivePalette.pitWhite,
        enabled: interactive && _controlsEnabled,
        resetGeneration: _resetGeneration,
        hapticsEnabled: interactive && _settings.hapticsEnabled,
        onChanged: interactive ? _setBrake : _noopDouble,
      ),
      'gas' => PedalPad(
        key: interactive ? const ValueKey<String>('throttle-pedal') : null,
        label: 'THROTTLE',
        sublabel: 'RT',
        color: DrivePalette.throttleGreen,
        restColor: DrivePalette.throttleContainer,
        foreground: DrivePalette.pitWhite,
        enabled: interactive && _controlsEnabled,
        resetGeneration: _resetGeneration,
        exponential: _settings.exponentialThrottle,
        hapticsEnabled: interactive && _settings.hapticsEnabled,
        onChanged: interactive ? _setThrottle : _noopDouble,
      ),
      'deck' => _deckOpenButton(interactive: interactive),
      _ => _footerBlock(id, compactBlock, interactive: interactive),
    };
  }

  Widget _footerBlock(String id, bool compact, {bool interactive = true}) {
    final button = HudCatalog.footerButtons[id];
    if (button == null) return const SizedBox.shrink();
    DeckSlot? slot;
    for (final candidate in _settings.deckSlots) {
      if (candidate.button == button) {
        slot = candidate;
        break;
      }
    }
    if (slot == null) return const SizedBox.shrink();
    const utilityIds = <String>{'lights', 'map', 'cam', 'menu', 'horn'};
    final utility = utilityIds.contains(id);
    return DeckActionButton(
      key: interactive ? ValueKey<String>('deck-slot-${slot.id}') : null,
      slot: slot,
      pressed: interactive && _pressedDeckSlots.containsKey(slot.id),
      enabled: interactive && _controlsEnabled,
      resetGeneration: _resetGeneration,
      compact: compact,
      utility: utility,
      icon: utility ? deckUtilityIcon(slot) : null,
      beamMode: utility && id == 'lights' ? _beamMode : null,
      onChanged: interactive
          ? (pressed) => _setDeckSlotPressed(slot!, pressed)
          : _noopBool,
    );
  }

  Widget _deckOpenButton({bool interactive = true}) {
    return Semantics(
      button: true,
      label: 'Open full control deck and editor',
      child: InkWell(
        key: interactive ? const ValueKey<String>('open-deck-button') : null,
        onTap: interactive ? _openDeckSheet : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: DrivePalette.pitSlate,
            border: Border.all(
              color: _locked
                  ? DrivePalette.cautionAmber.withValues(alpha: 0.7)
                  : DrivePalette.throttleGreen,
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(999),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  _locked ? Icons.gamepad_outlined : Icons.tune,
                  size: 15,
                  color: DrivePalette.pitWhite,
                ),
                const SizedBox(width: 4),
                const Text(
                  'DECK',
                  style: TextStyle(
                    color: DrivePalette.pitWhite,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget currentPage;
    if (_pairingVisible) {
      currentPage = PairingPage(
        key: const ValueKey<String>('pairing-page'),
        initialHost: _settings.host,
        initialSessionId: _settings.sessionId,
        allowSkip: _pairingCanSkip,
        onSkip: _pairingCanSkip ? () => _setPairingVisible(false) : null,
        onConnect: _attemptConnect,
        onEnter: () => unawaited(_enterAfterPairing()),
        onOpenSettings: _openSettingsSheet,
        onCheckUpdates: () => unawaited(_checkForUpdates(manual: true)),
        profileHint: _mode == SteeringMode.gyro
            ? 'Gyro ${_settings.fullLockDegrees.round()}°'
            : '${_mode.label} HUD',
      );
    } else {
      currentPage = KeyedSubtree(
        key: const ValueKey<String>('controller-page'),
        child: Scaffold(
          backgroundColor: DrivePalette.surface,
          body: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < constraints.maxHeight) {
                return const _PortraitMessage();
              }
              final compactHeight = constraints.maxHeight < 340;
              final compactWidth = constraints.maxWidth < 680;
              final compact = compactHeight || constraints.maxWidth < 700;
              final spacing = compact ? 6.0 : 8.0;
              final horizontalPadding = compact ? 8.0 : 12.0;

              final layoutItems =
                  _settings.hudLayouts[_mode.name] ??
                  HudLayoutDefaults.forMode(_mode);

              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: spacing,
                ),
                child: Column(
                  children: <Widget>[
                    _TopBar(
                      mode: _mode,
                      game: _settings.game,
                      onModeChanged: _setMode,
                      onPause: _pause,
                      paused: _pauseDialogOpen || !_controlsEnabled,
                      connectionLabel: _connectionLabel,
                      connected: _controlSession != null,
                      bridgeVerified: _liveTelemetry != null,
                      onConnection: _showConnection,
                      onOpenSettings: _openSettingsSheet,
                      locked: _locked,
                      onToggleLock: _toggleLock,
                      batteryPercent:
                          widget.batteryPercent ?? _liveBatteryPercent,
                      compactHeight: compactHeight,
                      compactWidth: compactWidth,
                    ),
                    SizedBox(height: spacing),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, canvas) {
                          final reduced = DriveMotion.reducedMotion(context);
                          final moveDuration = DriveMotion.duration(
                            context,
                            440,
                          );
                          final fadeDuration = DriveMotion.duration(
                            context,
                            280,
                          );
                          final scaleDuration = DriveMotion.duration(
                            context,
                            400,
                          );
                          return ClipRect(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                for (final exit in _exitingHudBlocks)
                                  Positioned(
                                    key: ValueKey<String>(
                                      'hud-exit-${exit.item.id}-${exit.generation}',
                                    ),
                                    left: exit.item.x / 100 * canvas.maxWidth,
                                    top: exit.item.y / 100 * canvas.maxHeight,
                                    width: exit.item.w / 100 * canvas.maxWidth,
                                    height:
                                        exit.item.h / 100 * canvas.maxHeight,
                                    child: IgnorePointer(
                                      child: ExcludeSemantics(
                                        child: _HudExit(
                                          exit: exit,
                                          child: _hudBlock(
                                            exit.item.id,
                                            canvas,
                                            interactive: false,
                                            modeOverride: exit.mode,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                for (final item in layoutItems)
                                  AnimatedPositioned(
                                    key: ValueKey<String>('hud-pos-${item.id}'),
                                    duration: moveDuration,
                                    curve: Curves.fastOutSlowIn,
                                    left: item.x / 100 * canvas.maxWidth,
                                    top: item.y / 100 * canvas.maxHeight,
                                    width: item.w / 100 * canvas.maxWidth,
                                    height: item.h / 100 * canvas.maxHeight,
                                    child: AnimatedOpacity(
                                      duration: fadeDuration,
                                      curve: Curves.easeOutCubic,
                                      opacity: (item.opacity / 100).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      child: AnimatedScale(
                                        duration: scaleDuration,
                                        curve: Curves.fastOutSlowIn,
                                        scale: item.scale / 100,
                                        child:
                                            !reduced &&
                                                _enteringHudIds.contains(
                                                  item.id,
                                                )
                                            ? _HudEnter(
                                                generation: _hudTransitionGen,
                                                id: item.id,
                                                direction: _hudTransitionDir,
                                                child: _hudBlock(
                                                  item.id,
                                                  canvas,
                                                ),
                                              )
                                            : _hudBlock(item.id, canvas),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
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
    // Direction-aware screen transition with wipe overlay (pairing ↔ controller)
    final isForward = !_pairingVisible; // pairing → controller = forward
    final shell = AnimatedOpacity(
      opacity: _shellExiting ? 0 : 1,
      duration: DriveMotion.duration(context, 240),
      curve: DriveMotion.easeOut,
      child: AnimatedScale(
        scale: _shellExiting ? 0.97 : 1,
        duration: DriveMotion.duration(context, 240),
        curve: DriveMotion.springOut,
        child: WipeTransition(
          visible: true,
          transitionKey: _pairingVisible,
          direction: isForward
              ? WipeDirection.rightToLeft
              : WipeDirection.leftToRight,
          child: ScreenTransition(
            isForward: isForward,
            transitionKey: _pairingVisible,
            child: currentPage,
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        shell,
        if (_detectingEntry)
          Positioned.fill(
            child: GameDetectOverlay(
              key: ValueKey<String>('game-detect-overlay-$_entryGeneration'),
              duration: _gameDetectTimeout,
              onTimeout: _handleGameDetectTimeout,
            ),
          ),
        if (_activeGameTransition != null)
          Positioned.fill(
            child: GameTransitionOverlay(
              key: ValueKey<String>(
                'game-transition-${_activeGameTransition!.game.name}-${_activeGameTransition!.generation}',
              ),
              game: _activeGameTransition!.game,
              onCompleted: _handleGameTransitionCompleted,
            ),
          ),
      ],
    );
  }
}

final class _ActiveGameTransition {
  const _ActiveGameTransition({required this.game, required this.generation});

  final Game game;
  final int generation;
}

final class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.mode,
    required this.game,
    required this.onModeChanged,
    required this.onPause,
    this.paused = false,
    required this.connectionLabel,
    required this.connected,
    this.bridgeVerified = false,
    required this.onConnection,
    required this.onOpenSettings,
    required this.locked,
    required this.onToggleLock,
    required this.compactHeight,
    required this.compactWidth,
    this.batteryPercent,
  });

  final SteeringMode mode;
  final Game game;
  final ValueChanged<SteeringMode> onModeChanged;
  final VoidCallback onPause;
  final bool paused;
  final String connectionLabel;
  final bool connected;
  final bool bridgeVerified;
  final VoidCallback onConnection;
  final VoidCallback onOpenSettings;
  final bool locked;
  final VoidCallback onToggleLock;
  final int? batteryPercent;
  final bool compactHeight;
  final bool compactWidth;

  @override
  Widget build(BuildContext context) {
    final barHeight = compactHeight ? 42.0 : 48.0;
    final buttonMin = Size(compactHeight ? 42 : 48, barHeight);
    final trackWidth = compactWidth ? 204.0 : 246.0;

    return Container(
      height: barHeight,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: DrivePalette.pitSlate,
        border: Border.all(color: DrivePalette.gunmetal),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final modeTabs = SlidingPillRail(
            width: trackWidth,
            height: barHeight - 8,
            selectedIndex: mode.index,
            labels: <String>[for (final m in SteeringMode.values) m.label],
            semanticLabels: <String>[
              for (final m in SteeringMode.values) '${m.label} steering mode',
            ],
            fontSize: compactWidth ? 9.5 : 10,
            locked: locked,
            onSelected: (index) => onModeChanged(SteeringMode.values[index]),
          );

          return Row(
            children: <Widget>[
              PressRipple(
                child: IconButton(
                  key: const ValueKey<String>('connection-button'),
                  onPressed: onConnection,
                  tooltip: connected ? 'Disconnect laptop' : 'Connect laptop',
                  icon: const Icon(Icons.arrow_back, size: 20),
                  style: IconButton.styleFrom(
                    foregroundColor: DrivePalette.pitWhite,
                    backgroundColor: DrivePalette.pitElevated,
                    side: const BorderSide(color: DrivePalette.gunmetal),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    minimumSize: buttonMin,
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Semantics(
                label: !connected
                    ? 'LAN offline'
                    : bridgeVerified
                    ? 'LAN connected'
                    : 'UDP open waiting for PC',
                child: AnimatedContainer(
                  duration: DriveMotion.duration(context, 240),
                  curve: DriveMotion.springOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: connected && bridgeVerified
                        ? DrivePalette.throttleContainer
                        : connected
                        ? DrivePalette.amberContainer
                        : DrivePalette.pitElevated,
                    border: Border.all(
                      color: connected && bridgeVerified
                          ? DrivePalette.throttleGreen
                          : connected
                          ? DrivePalette.accentAmber
                          : DrivePalette.gunmetal,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: connected && bridgeVerified
                        ? <BoxShadow>[
                            BoxShadow(
                              color: DrivePalette.throttleGreen.withValues(
                                alpha: 0.25,
                              ),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: DriveMotion.duration(context, 220),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: connected && bridgeVerified
                              ? DrivePalette.throttleBright
                              : DrivePalette.cautionAmber,
                          boxShadow: connected && bridgeVerified
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: DrivePalette.throttleBright
                                        .withValues(alpha: 0.8),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedDefaultTextStyle(
                        duration: DriveMotion.duration(context, 200),
                        style: DefaultTextStyle.of(context).style.copyWith(
                          color: connected && bridgeVerified
                              ? DrivePalette.onThrottleContainer
                              : DrivePalette.cautionAmber,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                        child: Text(
                          !connected
                              ? 'LAN · OFFLINE'
                              : bridgeVerified
                              ? 'LAN · LIVE'
                              : 'LAN · WAIT PC',
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SpinningSettingsButton(
                buttonKey: const ValueKey<String>('settings-button'),
                onPressed: onOpenSettings,
                tooltip: 'Ergonomics and gyro calibration',
                muted: locked,
                size: buttonMin,
              ),
              const SizedBox(width: 4),
              PressRipple(
                child: IconButton(
                  key: const ValueKey<String>('lock-button'),
                  onPressed: onToggleLock,
                  tooltip: locked
                      ? 'Unlock layout & mode'
                      : 'Lock layout & mode',
                  icon: AnimatedScale(
                    scale: locked ? 1.08 : 1.0,
                    duration: DriveMotion.duration(context, 150),
                    curve: DriveMotion.easeOut,
                    child: ElasticMorphIcon(
                      icon: locked ? Icons.lock : Icons.lock_open_outlined,
                      morphKey: locked,
                      color: locked
                          ? DrivePalette.cautionAmber
                          : DrivePalette.slateMuted,
                      size: 19,
                    ),
                  ),
                  style: IconButton.styleFrom(
                    foregroundColor: locked
                        ? DrivePalette.cautionAmber
                        : DrivePalette.slateMuted,
                    backgroundColor: DrivePalette.pitElevated,
                    side: const BorderSide(color: DrivePalette.gunmetal),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    minimumSize: buttonMin,
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              PressRipple(
                child: TextButton.icon(
                  onPressed: onPause,
                  icon: ElasticMorphIcon(
                    icon: paused ? Icons.play_arrow : Icons.pause,
                    morphKey: paused,
                    color: paused
                        ? DrivePalette.throttleBright
                        : DrivePalette.pitWhite,
                    size: 16,
                  ),
                  label: const Text('PAUSE'),
                  style: TextButton.styleFrom(
                    foregroundColor: paused
                        ? DrivePalette.throttleBright
                        : DrivePalette.pitWhite,
                    backgroundColor: paused
                        ? DrivePalette.throttleContainer
                        : DrivePalette.pitElevated,
                    side: BorderSide(
                      color: paused
                          ? DrivePalette.throttleGreen
                          : DrivePalette.gunmetal,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    minimumSize: buttonMin,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              if (constraints.maxWidth >= 740) ...<Widget>[
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        'ApexLink · ${game == Game.sekiro ? 'SEKIRO' : 'FH6'}',
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: DrivePalette.pitWhite,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                      AnimatedTextCrossFade(
                        text: locked
                            ? 'RACE LOCK · MODE & LINK LOCKED'
                            : connectionLabel,
                        style: TextStyle(
                          color: locked
                              ? DrivePalette.cautionAmber
                              : connected
                              ? DrivePalette.throttleGreen
                              : DrivePalette.slateMuted,
                          fontSize: 8,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                if (batteryPercent != null) ...<Widget>[
                  _BatteryGauge(percent: batteryPercent!),
                  const SizedBox(width: 6),
                ],
                modeTabs,
              ] else ...<Widget>[
                if (batteryPercent != null &&
                    constraints.maxWidth >= 600) ...<Widget>[
                  const SizedBox(width: 6),
                  _BatteryGauge(percent: batteryPercent!, compact: true),
                ],
                const SizedBox(width: 6),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: modeTabs,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

final class _BatteryGauge extends StatelessWidget {
  const _BatteryGauge({required this.percent, this.compact = false});

  final int percent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    final fillColor = clamped <= 20
        ? DrivePalette.brakeRed
        : clamped <= 45
        ? DrivePalette.cautionAmber
        : DrivePalette.throttleGreen;
    return Semantics(
      label: 'Phone battery $clamped percent',
      child: Container(
        height: 28,
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
        decoration: BoxDecoration(
          color: DrivePalette.trackWell,
          border: Border.all(color: DrivePalette.gunmetal),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              clamped <= 20
                  ? Icons.battery_1_bar
                  : clamped <= 50
                  ? Icons.battery_4_bar
                  : Icons.battery_full,
              size: 14,
              color: fillColor,
            ),
            if (!compact) ...<Widget>[
              const SizedBox(width: 5),
              Container(
                width: 26,
                height: 5,
                decoration: BoxDecoration(
                  color: DrivePalette.surfaceHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: DriveMotion.duration(context, 200),
                  curve: DriveMotion.surfaceEnter,
                  widthFactor: clamped / 100,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 5),
            Text(
              '$clamped%',
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Update prompt card shown when the published manifest is newer than this
/// build. Download opens the release asset in the browser for install.
final class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.info, required this.onDownload});

  final UpdateInfo info;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final title = info.version.isEmpty
        ? 'A newer ApexLink build is ready'
        : 'ApexLink v${info.version} is ready';
    return Material(
      type: MaterialType.transparency,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: DrivePalette.pitSlate,
          border: Border.all(color: DrivePalette.gunmetal),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'UPDATE AVAILABLE',
              style: TextStyle(
                color: DrivePalette.accentAmber,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                fontFamily: 'Space Mono',
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              info.build.isEmpty
                  ? 'Download the update, then reinstall to apply it.'
                  : 'Build ${info.build} — download the update, then reinstall to apply it.',
              style: const TextStyle(
                color: DrivePalette.slateMuted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('LATER'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onDownload();
                  },
                  child: const Text('DOWNLOAD UPDATE'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Snapshot of a HUD block that is departing after a mode switch or layout edit.
final class _ExitingHudBlock {
  const _ExitingHudBlock({
    required this.item,
    required this.mode,
    required this.generation,
    required this.direction,
  });

  final HudLayoutItem item;
  final SteeringMode mode;
  final int generation;
  final int direction;
}

/// Smoothly animates a departing HUD block (fade, scale down, and
/// directional slide) before removal so mode transitions never pop abruptly.
final class _HudExit extends StatelessWidget {
  const _HudExit({required this.exit, required this.child});

  final _ExitingHudBlock exit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = DriveMotion.duration(context, 320);
    if (duration == Duration.zero) return const SizedBox.shrink();
    final baseOpacity = (exit.item.opacity / 100).clamp(0.0, 1.0);
    final baseScale = exit.item.scale / 100;
    return TweenAnimationBuilder<double>(
      key: ValueKey<String>(
        'hud-exit-tween-${exit.item.id}-${exit.generation}',
      ),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeInCubic,
      builder: (context, t, inner) {
        final dx = exit.direction == 0 ? 0.0 : -exit.direction * 28.0 * t;
        final dy = exit.direction == 0 ? 18.0 * t : 0.0;
        return Transform.translate(
          offset: Offset(dx, dy),
          child: Opacity(
            opacity: (baseOpacity * (1.0 - t)).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: baseScale * (1.0 - 0.26 * t),
              child: inner,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// Smoothly glides a newly introduced HUD block into its layout slot with
/// directional slide, scale settle, and crisp fade-in.
final class _HudEnter extends StatelessWidget {
  const _HudEnter({
    required this.generation,
    required this.id,
    required this.direction,
    required this.child,
  });

  final int generation;
  final String id;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = DriveMotion.duration(context, 420);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey<String>('hud-enter-$id-$generation'),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, inner) {
        final remaining = 1.0 - t;
        final dx = direction == 0 ? 0.0 : direction * 22.0 * remaining;
        final dy = direction == 0 ? 18.0 * remaining : 0.0;
        final fade = (t / 0.65).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(dx, dy),
          child: Opacity(
            opacity: fade,
            child: Transform.scale(scale: 0.74 + 0.26 * t, child: inner),
          ),
        );
      },
      child: child,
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
