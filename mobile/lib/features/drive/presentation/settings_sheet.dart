import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/hud_layout.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/deck_sheet.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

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
  ValueChanged<int>? onPadButtonsChanged,
  bool canEdit = true,
}) {
  return Navigator.of(context).push<DriveSettingsResult>(
    buildFluidPageRoute<DriveSettingsResult>(
      context,
      expandFrom: const Alignment(-0.55, -0.85),
      builder: (context) => _DriveSettingsPage(
        current: current,
        onPadButtonsChanged: onPadButtonsChanged,
        canEdit: canEdit,
      ),
    ),
  );
}

/// Controller Studio: layout customizer, gyro/pedal tuning, and LAN/UDP
/// settings in the Stitch AMOLED design.
final class _DriveSettingsPage extends StatefulWidget {
  const _DriveSettingsPage({
    required this.current,
    this.onPadButtonsChanged,
    this.canEdit = true,
  });

  final DriveSettings current;
  final ValueChanged<int>? onPadButtonsChanged;
  final bool canEdit;

  @override
  State<_DriveSettingsPage> createState() => _DriveSettingsPageState();
}

class _DriveSettingsPageState extends State<_DriveSettingsPage>
    with SingleTickerProviderStateMixin {
  late bool _swapSides = widget.current.swapSides;
  late TiltAxis _tiltAxis = widget.current.tiltAxis;
  late bool _invertSteering = widget.current.invertSteering;
  late double _fullLockDegrees = widget.current.fullLockDegrees;
  late double _deadZoneDegrees = widget.current.deadZoneDegrees;
  late double _wheelLockDegrees = widget.current.wheelLockDegrees;
  late double _steeringSensitivity = widget.current.steeringSensitivity;
  late double _steeringAntiDeadzone = widget.current.steeringAntiDeadzone;
  late bool _motionEnabled = widget.current.motionEnabled;
  late bool _gamepadMenuNavigation = widget.current.gamepadMenuNavigation;
  late Game _game = widget.current.game;
  late bool _hapticsEnabled = widget.current.hapticsEnabled;
  late bool _hapticGearShift = widget.current.hapticGearShift;
  late bool _exponentialThrottle = widget.current.exponentialThrottle;
  late bool _autoReconnect = widget.current.autoReconnect;
  late bool _keepScreenAwake = widget.current.keepScreenAwake;
  late final TextEditingController _redlineController = TextEditingController(
    text: widget.current.shiftRedlineRpm > 0
        ? widget.current.shiftRedlineRpm.toString()
        : '',
  );

  late int _tab = 0;
  late SteeringMode _hudMode = widget.current.steeringMode;
  late Map<String, List<HudLayoutItem>> _layouts =
      <String, List<HudLayoutItem>>{
        for (final entry in widget.current.hudLayouts.entries)
          entry.key: <HudLayoutItem>[
            for (final item in entry.value)
              HudLayoutItem(
                id: item.id,
                x: item.x,
                y: item.y,
                w: item.w,
                h: item.h,
                scale: item.scale,
                opacity: item.opacity,
              ),
          ],
      };
  String? _selectedId = 'brake';
  bool _snapToGrid = true;
  bool _draggingNode = false;
  bool _sliderActive = false;
  int? _panPointer;
  Offset? _panLast;
  int? _resizePointer;
  Offset? _resizeLast;
  List<HudLayoutItem> _ghostItems = const <HudLayoutItem>[];
  int _ghostGeneration = 0;
  Timer? _ghostTimer;
  bool _savedFlash = false;
  late final bool _initialMotionEnabled = DriveMotion.motionEnabled;

  late final AnimationController _saveFlashController =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _savedFlash) {
          _popResult();
        }
      });

  @override
  void dispose() {
    _ghostTimer?.cancel();
    _saveFlashController.dispose();
    _redlineController.dispose();
    super.dispose();
  }

  DriveSettings _buildSettings() => widget.current.copyWith(
    swapSides: _swapSides,
    tiltAxis: _tiltAxis,
    invertSteering: _invertSteering,
    fullLockDegrees: _fullLockDegrees,
    deadZoneDegrees: _deadZoneDegrees,
    wheelLockDegrees: _wheelLockDegrees,
    steeringSensitivity: _steeringSensitivity,
    steeringAntiDeadzone: _steeringAntiDeadzone,
    motionEnabled: _motionEnabled,
    game: _game,
    gamepadMenuNavigation: _gamepadMenuNavigation,
    hapticsEnabled: _hapticsEnabled,
    hapticGearShift: _hapticGearShift,
    exponentialThrottle: _exponentialThrottle,
    shiftRedlineRpm: (int.tryParse(_redlineController.text.trim()) ?? 0).clamp(
      0,
      20000,
    ),
    autoReconnect: _autoReconnect,
    keepScreenAwake: _keepScreenAwake,
    hudLayouts: _layouts,
  );

  void _popResult({bool openConnection = false, bool recenterNow = false}) {
    Navigator.of(context).pop(
      DriveSettingsResult(
        settings: _buildSettings(),
        openConnection: openConnection,
        recenterNow: recenterNow,
      ),
    );
  }

  List<HudLayoutItem> get _currentItems =>
      _layouts[_hudMode.name] ?? const <HudLayoutItem>[];

  /// Canvas paint order: the selected node always renders on top (z-index).
  List<HudLayoutItem> get _renderedItems {
    final selectedId = _selected?.id;
    return <HudLayoutItem>[..._currentItems]..sort((a, b) {
      final aSel = a.id == selectedId;
      final bSel = b.id == selectedId;
      return (aSel ? 1 : 0).compareTo(bSel ? 1 : 0);
    });
  }

  HudLayoutItem? get _selected {
    for (final item in _currentItems) {
      if (item.id == _selectedId) return item;
    }
    return _currentItems.isEmpty ? null : _currentItems.first;
  }

  void _updateSelected(HudLayoutItem Function(HudLayoutItem) update) {
    final selected = _selected;
    if (selected == null) return;
    setState(() {
      _layouts[_hudMode.name] = <HudLayoutItem>[
        for (final item in _currentItems)
          item.id == selected.id ? update(item) : item,
      ];
      _selectedId = selected.id;
    });
  }

  double _snap(double v) => _snapToGrid ? (v / 2).round() * 2.0 : v;

  void _swapPedals() {
    setState(() {
      _swapSides = !_swapSides;
      _layouts = HudLayoutDefaults.mirrored(_layouts);
    });
  }

  void _resetHud() {
    final before = _currentItems;
    final reset = _swapSides
        ? HudLayoutDefaults.mirrored(HudLayoutDefaults.copy())
        : HudLayoutDefaults.copy();
    _captureGhosts(before, reset[_hudMode.name] ?? const <HudLayoutItem>[]);
    setState(() {
      _layouts = reset;
      _selectedId = 'brake';
    });
  }

  void _removeSelected() {
    final selected = _selected;
    if (selected == null) return;
    if (_currentItems.length <= 1) return;
    final before = _currentItems;
    final after = <HudLayoutItem>[
      for (final item in before)
        if (item.id != selected.id) item,
    ];
    _captureGhosts(before, after);
    setState(() {
      _layouts[_hudMode.name] = after;
      _selectedId = after.isEmpty ? null : after.first.id;
    });
  }

  void _captureGhosts(List<HudLayoutItem> before, List<HudLayoutItem> after) {
    final afterIds = after.map((e) => e.id).toSet();
    final removed = <HudLayoutItem>[
      for (final item in before)
        if (!afterIds.contains(item.id)) item,
    ];
    if (removed.isEmpty) return;
    _ghostItems = removed;
    _ghostGeneration++;
    _ghostTimer?.cancel();
    _ghostTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _ghostItems = const <HudLayoutItem>[]);
    });
  }

  void _endPan(int pointer) {
    if (_panPointer != pointer) return;
    _panPointer = null;
    _panLast = null;
    if (mounted) setState(() => _draggingNode = false);
  }

  void _endResize(int pointer) {
    if (_resizePointer != pointer) return;
    _resizePointer = null;
    _resizeLast = null;
    if (mounted) setState(() => _draggingNode = false);
  }

  void _handleSaveFlash() {
    if (_savedFlash) return;
    setState(() => _savedFlash = true);
    final duration = DriveMotion.duration(context, 600);
    _saveFlashController.duration = duration;
    if (duration == Duration.zero) {
      _popResult();
    } else {
      _saveFlashController.forward(from: 0);
    }
  }

  void _addToHud(String id) {
    const utilityIds = <String>{'lights', 'map', 'cam', 'menu', 'horn'};
    final isFooter = HudCatalog.footerButtons.containsKey(id) || id == 'deck';
    final w = id == 'deck'
        ? 7.0
        : utilityIds.contains(id)
        ? 8.0
        : isFooter
        ? 11.0
        : 24.0;
    double x = 35;
    if (isFooter) {
      var end = 3.0;
      for (final item in _currentItems) {
        if (item.y >= 70) end = item.x + item.w + 1;
      }
      x = end.clamp(0, 100 - w);
    }
    setState(() {
      _layouts[_hudMode.name] = <HudLayoutItem>[
        ..._currentItems,
        HudLayoutItem(
          id: id,
          x: x,
          y: isFooter ? 78 : 25,
          w: w,
          h: isFooter ? 17 : 40,
        ),
      ];
      _selectedId = id;
    });
  }

  Future<void> _openQuickDeck() async {
    await showDeckSheet(
      context,
      currentSlots: widget.current.deckSlots,
      onPadButtonsChanged: widget.onPadButtonsChanged ?? (_) {},
      canEdit: widget.canEdit,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<DriveSettingsResult>(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) {
          DriveMotion.motionEnabled = _initialMotionEnabled;
        }
      },
      child: Scaffold(
        backgroundColor: DrivePalette.surface,
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _header(),
              const SizedBox(height: 12),
              Expanded(
                child: SlidingFadeSwitcher(
                  switchKey: _tab,
                  index: _tab,
                  durationMs: 340,
                  reverseDurationMs: 260,
                  boundedHeight: true,
                  child: switch (_tab) {
                    0 => _gameTab(),
                    1 => _layoutTab(),
                    2 => _gyroTab(),
                    3 => _lanTab(),
                    _ => _gameTab(),
                  },
                ),
              ),
              const SizedBox(height: 10),
              _bottomActions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: <Widget>[
        PressScale(
          child: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Back to controller',
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        const SizedBox(width: 4),
        const Flexible(
          fit: FlexFit.loose,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Settings',
                  style: TextStyle(
                    color: DrivePalette.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  'Customize your driving layout',
                  style: TextStyle(
                    color: DrivePalette.mutedInk,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        _segmented(
          labels: const <String>['Game', 'Layout', 'Steering', 'Connection'],
          selected: _tab,
          width: 300,
          height: 36,
          onSelected: (i) => setState(() => _tab = i),
        ),
        const SizedBox(width: 12),
        _primaryButton(
          key: const ValueKey<String>('save-profile-button'),
          label: _savedFlash ? 'Saved' : 'Save',
          onTap: _handleSaveFlash,
        ),
      ],
    );
  }

  Widget _segmented({
    required List<String> labels,
    required int selected,
    required ValueChanged<int> onSelected,
    double width = 224,
    double height = 34,
  }) {
    return SlidingPillRail(
      width: width,
      height: height,
      selectedIndex: selected,
      labels: <String>[for (final label in labels) label.toUpperCase()],
      semanticLabels: labels,
      fontSize: 10,
      letterSpacing: 0.6,
      trackColor: DrivePalette.trackWell,
      onSelected: onSelected,
    );
  }

  // ---- Game tab ---------------------------------------------------------

  Widget _gameTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _switchRow(
            key: const ValueKey<String>('game-selector-switch'),
            label: 'Game',
            value: _game == Game.sekiro,
            onChanged: (v) {
              setState(() {
                _game = v ? Game.sekiro : Game.fh6;
              });
            },
          ),
          const SizedBox(height: 16),
          Text(
            _game == Game.fh6
                ? 'Forza Horizon 6 — Native UDP telemetry on port 20127'
                : 'Sekiro: Shadows Die Twice — Requires external telemetry mod on port 20128',
            style: TextStyle(
              color: DrivePalette.slateMuted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'SETUP INSTRUCTIONS',
            style: TextStyle(
              color: DrivePalette.slateMuted,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            _game == Game.fh6
                ? const Fh6TelemetryConfig().setupInstructions
                : const SekiroTelemetryConfig().setupInstructions,
            style: TextStyle(
              color: DrivePalette.pitWhite,
              fontSize: 11,
              height: 1.5,
              fontFamily: 'Space Mono',
            ),
          ),
        ],
      ),
    );
  }

  // ---- Layout tab -------------------------------------------------------

  Widget _layoutTab() {
    final selected = _selected;
    final available = <String>[
      for (final id in HudCatalog.info.keys)
        if (!_currentItems.any((item) => item.id == id)) id,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          flex: 8,
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  HudModeTransition(
                    tag: 'steering-mode-tabs',
                    duration: const Duration(milliseconds: 280),
                    child: _segmented(
                      labels: const <String>['Gyro', 'Wheel', 'Buttons'],
                      selected: _hudMode.index,
                      width: 216,
                      height: 32,
                      onSelected: (i) {
                        final before = _currentItems;
                        setState(() {
                          _hudMode = SteeringMode.values[i];
                          final items = _currentItems;
                          _captureGhosts(before, items);
                          _selectedId = items.isEmpty ? null : items.first.id;
                        });
                      },
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    fit: FlexFit.loose,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        selected == null
                            ? 'None'
                            : HudCatalog.info[selected.id]?.label ??
                                  selected.id,
                        maxLines: 1,
                        style: const TextStyle(
                          color: DrivePalette.throttleBright,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, canvas) {
                    return Container(
                      decoration: BoxDecoration(
                        color: DrivePalette.surface,
                        border: Border.all(
                          color: DrivePalette.gunmetal.withValues(alpha: 0.65),
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Stack(
                          children: <Widget>[
                            Positioned.fill(
                              child: CustomPaint(painter: _DotGridPainter()),
                            ),
                            for (final item in _renderedItems)
                              _canvasBlock(item, canvas),
                            for (final ghost in _ghostItems)
                              _ghostBlock(ghost, canvas),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  const Flexible(
                    fit: FlexFit.loose,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Drag to move · Pull corner to resize',
                        maxLines: 1,
                        style: TextStyle(
                          color: DrivePalette.slateMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    fit: FlexFit.loose,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        selected == null
                            ? 'Empty'
                            : '${selected.w.round()} × ${selected.h.round()}%',
                        maxLines: 1,
                        style: const TextStyle(
                          color: DrivePalette.slateMuted,
                          fontSize: 10,
                          fontFamily: 'Space Mono',
                          fontFeatures: <FontFeature>[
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
        const SizedBox(width: 14),
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: DrivePalette.gunmetal.withValues(alpha: 0.55),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Adjust Control',
                        style: TextStyle(
                          color: DrivePalette.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _dangerButton(
                      key: const ValueKey<String>('remove-control-button'),
                      label: 'Remove',
                      icon: Icons.delete_outline,
                      onTap: selected == null ? null : _removeSelected,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _inspectorSlider(
                                label: 'Width',
                                valueText: '${selected?.w.round() ?? 0}%',
                                value: (selected?.w ?? 8).clamp(8, 60),
                                min: 8,
                                max: 60,
                                onChanged: selected == null
                                    ? null
                                    : (v) => _updateSelected(
                                        (s) => s.copyWith(w: v),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _inspectorSlider(
                                label: 'Height',
                                valueText: '${selected?.h.round() ?? 0}%',
                                value: (selected?.h ?? 10).clamp(10, 88),
                                min: 10,
                                max: 88,
                                onChanged: selected == null
                                    ? null
                                    : (v) => _updateSelected(
                                        (s) => s.copyWith(h: v),
                                      ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _inspectorSlider(
                                label: 'Size',
                                valueText: '${selected?.scale.round() ?? 100}%',
                                value: (selected?.scale ?? 100).clamp(70, 140),
                                min: 70,
                                max: 140,
                                onChanged: selected == null
                                    ? null
                                    : (v) => _updateSelected(
                                        (s) => s.copyWith(scale: v),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _inspectorSlider(
                                label: 'Opacity',
                                valueText:
                                    '${selected?.opacity.round() ?? 95}%',
                                value: (selected?.opacity ?? 95).clamp(35, 100),
                                min: 35,
                                max: 100,
                                onChanged: selected == null
                                    ? null
                                    : (v) => _updateSelected(
                                        (s) => s.copyWith(opacity: v),
                                      ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(),
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            const Text(
                              'ADD BUTTON',
                              style: TextStyle(
                                color: DrivePalette.slateMuted,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${available.length} available',
                              style: const TextStyle(
                                color: DrivePalette.slateMuted,
                                fontSize: 10,
                                fontFamily: 'Space Mono',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final id in available)
                              _trayChip(id, () => _addToHud(id)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _toggleRow(
                          label: 'Snap to grid',
                          value: _snapToGrid,
                          onChanged: (v) => setState(() => _snapToGrid = v),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _secondaryButton(
                        key: const ValueKey<String>('swap-pedals-button'),
                        label: 'Swap Pedals',
                        onTap: _swapPedals,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _secondaryButton(label: 'Reset', onTap: _resetHud),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _secondaryButton(
                  key: const ValueKey<String>('open-quick-deck-button'),
                  label: 'Quick Deck Buttons',
                  onTap: _openQuickDeck,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static IconData? _canvasIcon(String id) => switch (id) {
    'wheel-ctrl' => Icons.sports_motorsports,
    'steer-left' => Icons.arrow_back,
    'steer-right' => Icons.arrow_forward,
    'ebrake' => Icons.album_outlined,
    'shift-down' => Icons.keyboard_arrow_down,
    'shift-up' => Icons.keyboard_arrow_up,
    'rewind' => Icons.fast_rewind,
    'lights' => Icons.light_mode,
    'map' => Icons.map_outlined,
    'cam' => Icons.videocam_outlined,
    'menu' => Icons.menu,
    'clutch' => Icons.donut_small_outlined,
    'horn' => Icons.volume_up_outlined,
    _ => null,
  };

  (Color, Color, Color) _nodeTone(String? tone) => switch (tone) {
    'primary' => (
      DrivePalette.brakeContainer,
      DrivePalette.onBrakeContainer,
      DrivePalette.brakeRed,
    ),
    'secondary' => (
      DrivePalette.throttleContainer,
      DrivePalette.onThrottleContainer,
      DrivePalette.throttleGreen,
    ),
    'tertiary' => (
      DrivePalette.amberContainer,
      DrivePalette.onAmberContainer,
      DrivePalette.accentAmber,
    ),
    'surface' => (
      DrivePalette.pitSlate,
      DrivePalette.pitWhite,
      DrivePalette.gunmetal,
    ),
    'subtle' => (
      DrivePalette.surfaceContainer,
      DrivePalette.slateMuted,
      DrivePalette.gunmetal,
    ),
    _ => (
      DrivePalette.pitElevated,
      DrivePalette.pitWhite,
      DrivePalette.gunmetal,
    ),
  };

  Widget _ghostPreview(HudLayoutItem item) {
    final info = HudCatalog.info[item.id];
    final (bg, fg, border) = _nodeTone(info?.tone);
    final icon = _canvasIcon(item.id);
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: icon != null
            ? Icon(icon, size: 22, color: fg)
            : Text(
                info?.label ?? item.id,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  Widget _ghostBlock(HudLayoutItem item, BoxConstraints canvas) {
    return Positioned(
      key: ValueKey<String>('ghost-pos-${item.id}'),
      left: item.x / 100 * canvas.maxWidth,
      top: item.y / 100 * canvas.maxHeight,
      width: item.w / 100 * canvas.maxWidth,
      height: item.h / 100 * canvas.maxHeight,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: ValueKey<String>('ghost-${item.id}-$_ghostGeneration'),
          tween: Tween<double>(begin: 1.0, end: 0.0),
          duration: DriveMotion.duration(context, 220),
          curve: DriveMotion.easeOut,
          builder: (context, t, _) {
            return Opacity(
              opacity: (t * item.opacity / 100).clamp(0.0, 1.0),
              child: Transform.scale(
                scale: (item.scale / 100) * (0.9 + 0.1 * t),
                child: _ghostPreview(item),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _canvasBlock(HudLayoutItem item, BoxConstraints canvas) {
    final info = HudCatalog.info[item.id];
    final isSelected = item.id == _selected?.id;
    final (bg, fg, border) = _nodeTone(info?.tone);
    final left = item.x / 100 * canvas.maxWidth;
    final top = item.y / 100 * canvas.maxHeight;
    final width = item.w / 100 * canvas.maxWidth;
    final height = item.h / 100 * canvas.maxHeight;
    final draggingThis =
        (_draggingNode && _selectedId == item.id) || _sliderActive;
    final motionDuration = draggingThis
        ? Duration.zero
        : DriveMotion.duration(context, 360);
    return AnimatedPositioned(
      key: ValueKey<String>('editor-node-${item.id}'),
      duration: motionDuration,
      curve: DriveMotion.springOut,
      left: left,
      top: top,
      width: width,
      height: height,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (_resizePointer != null || _panPointer != null) return;
          _panPointer = event.pointer;
          _panLast = event.position;
          setState(() {
            _selectedId = item.id;
            _draggingNode = true;
          });
        },
        onPointerMove: (event) {
          if (event.pointer != _panPointer) return;
          final last = _panLast;
          if (last == null) return;
          _panLast = event.position;
          final delta = event.position - last;
          _updateSelected(
            (s) => s.copyWith(
              x: _clampPct(s.x + delta.dx / canvas.maxWidth * 100, s.w),
              y: _clampPct(s.y + delta.dy / canvas.maxHeight * 100, s.h),
            ),
          );
        },
        onPointerUp: (event) => _endPan(event.pointer),
        onPointerCancel: (event) => _endPan(event.pointer),
        child: TweenAnimationBuilder<double>(
          key: ValueKey<String>('node-enter-${item.id}'),
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: DriveMotion.duration(context, 280),
          curve: DriveMotion.springOut,
          builder: (context, t, stackChild) {
            return Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(scale: 0.9 + 0.1 * t, child: stackChild),
            );
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: AnimatedOpacity(
                  duration: draggingThis
                      ? Duration.zero
                      : DriveMotion.duration(context, 240),
                  curve: DriveMotion.easeOut,
                  opacity: (item.opacity / 100).clamp(0.0, 1.0),
                  child: AnimatedScale(
                    duration: draggingThis
                        ? Duration.zero
                        : DriveMotion.duration(context, 280),
                    curve: DriveMotion.springOut,
                    scale: item.scale / 100,
                    child: AnimatedContainer(
                      duration: draggingThis
                          ? Duration.zero
                          : DriveMotion.duration(context, 200),
                      curve: DriveMotion.easeOut,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        border: Border.all(
                          color: isSelected
                              ? DrivePalette.brakeRedBright
                              : border,
                          width: isSelected ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: isSelected
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: DrivePalette.brakeRedBright.withValues(
                                    alpha: 0.4,
                                  ),
                                  blurRadius: 0,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: switch (_canvasIcon(item.id)) {
                          final icon? => Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              icon,
                              size: item.h >= 40 ? 28 : 18,
                              color: fg,
                            ),
                          ),
                          null => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                info?.label ?? item.id,
                                maxLines: 1,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                info?.sub ?? '',
                                maxLines: 1,
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.75),
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Space Mono',
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        },
                      ),
                    ),
                  ),
                ),
              ),
              if (isSelected)
                Positioned(
                  right: -10,
                  bottom: -10,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) {
                      _resizePointer = event.pointer;
                      _resizeLast = event.position;
                      setState(() {
                        _selectedId = item.id;
                        _draggingNode = true;
                      });
                    },
                    onPointerMove: (event) {
                      if (event.pointer != _resizePointer) return;
                      final last = _resizeLast;
                      if (last == null) return;
                      _resizeLast = event.position;
                      final delta = event.position - last;
                      _updateSelected(
                        (s) => s.copyWith(
                          w: _snap(
                            (s.w + delta.dx / canvas.maxWidth * 100).clamp(
                              8,
                              60,
                            ),
                          ),
                          h: _snap(
                            (s.h + delta.dy / canvas.maxHeight * 100).clamp(
                              10,
                              88,
                            ),
                          ),
                        ),
                      );
                    },
                    onPointerUp: (event) => _endResize(event.pointer),
                    onPointerCancel: (event) => _endResize(event.pointer),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: DrivePalette.brakeRedBright,
                            border: Border.all(color: DrivePalette.gunmetal),
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(8),
                              bottomRight: Radius.circular(9),
                            ),
                          ),
                          child: const Icon(
                            Icons.open_in_full,
                            size: 11,
                            color: DrivePalette.pitWhite,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  double _clampPct(double v, double size) {
    final snapped = _snap(v);
    return snapped.clamp(0, (100 - size).clamp(0, 100));
  }

  // ---- Gyro & Pedals tab ------------------------------------------------

  Widget _gyroTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: _tabCard(
            title: 'Gyroscope & Steering',
            children: <Widget>[
              _sliderRow(
                label: 'Max Lock Angle',
                valueText: '${_fullLockDegrees.round()}°',
                value: _fullLockDegrees,
                min: 15,
                max: 90,
                divisions: 15,
                onChanged: (v) => setState(() => _fullLockDegrees = v),
              ),
              _sliderRow(
                label: 'Wheel Lock Angle',
                valueText: '${_wheelLockDegrees.round()}°',
                value: _wheelLockDegrees,
                min: 25,
                max: 90,
                divisions: 13,
                onChanged: (v) => setState(() => _wheelLockDegrees = v),
              ),
              _sliderRow(
                label: 'Steering Sensitivity',
                valueText: '${_steeringSensitivity.toStringAsFixed(2)}x',
                value: _steeringSensitivity,
                min: 0.8,
                max: 2.5,
                divisions: 17,
                onChanged: (v) => setState(() => _steeringSensitivity = v),
              ),
              _sliderRow(
                label: 'Stick Anti-Deadzone',
                valueText: '${(_steeringAntiDeadzone * 100).round()}%',
                value: _steeringAntiDeadzone,
                min: 0.0,
                max: 0.28,
                divisions: 14,
                onChanged: (v) => setState(() => _steeringAntiDeadzone = v),
              ),
              _sliderRow(
                label: 'Center Deadzone',
                valueText: '${_deadZoneDegrees.toStringAsFixed(1)}°',
                value: _deadZoneDegrees,
                min: 0,
                max: 3,
                divisions: 6,
                onChanged: (v) => setState(() => _deadZoneDegrees = v),
              ),
              const Text(
                'GYRO AXIS',
                style: TextStyle(
                  color: DrivePalette.slateMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  for (final axis in TiltAxis.values)
                    ChoiceChip(
                      label: Text(axis.label),
                      selected: _tiltAxis == axis,
                      onSelected: (_) => setState(() => _tiltAxis = axis),
                    ),
                ],
              ),
              Text(
                _tiltAxis.description,
                style: const TextStyle(
                  color: DrivePalette.mutedInk,
                  fontSize: 12,
                ),
              ),
              _switchRow(
                label: 'Invert Steering',
                value: _invertSteering,
                onChanged: (v) => setState(() => _invertSteering = v),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _tabCard(
            title: 'Pedal Response & Haptics',
            children: <Widget>[
              _switchRow(
                key: const ValueKey<String>('haptics-master-switch'),
                label: 'Haptic Feedback',
                value: _hapticsEnabled,
                onChanged: (v) => setState(() => _hapticsEnabled = v),
              ),
              _switchRow(
                key: const ValueKey<String>('motion-master-switch'),
                label: 'UI Motion',
                value: _motionEnabled,
                onChanged: (v) {
                  // Apply immediately so the change is visible without
                  // saving; every motion widget reads this flag live.
                  setState(() {
                    _motionEnabled = v;
                    DriveMotion.motionEnabled = v;
                  });
                },
              ),
              _switchRow(
                key: const ValueKey<String>('gamepad-menu-nav-switch'),
                label: 'Gamepad Menu Navigation',
                value: _gamepadMenuNavigation,
                onChanged: (v) {
                  setState(() {
                    _gamepadMenuNavigation = v;
                  });
                },
              ),
              _switchRow(
                label: 'Haptic Gear Shift',
                value: _hapticGearShift,
                onChanged: _hapticsEnabled
                    ? (v) => setState(() => _hapticGearShift = v)
                    : (_) {},
              ),
              _switchRow(
                label: 'Exponential Throttle',
                value: _exponentialThrottle,
                onChanged: (v) => setState(() => _exponentialThrottle = v),
              ),
              const Text(
                'Exponential throttle applies a v^1.5 curve for finer '
                'low-end control. Pedal locks live on the pedals themselves '
                '(padlock button, bottom-right).',
                style: TextStyle(
                  color: DrivePalette.mutedInk,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- LAN & UDP tab ----------------------------------------------------

  Widget _lanTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: _tabCard(
            title: 'UDP Telemetry Stream',
            children: <Widget>[
              const Text(
                'FORZA DATA OUT PORT',
                style: TextStyle(
                  color: DrivePalette.slateMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              TextFormField(
                initialValue: '20127',
                enabled: false,
                decoration: const InputDecoration(
                  helperText: 'The bridge listens on UDP 20127 — set FH6 Data Out to 127.0.0.1:20127.',
                ),
                keyboardType: TextInputType.number,
                style: const TextStyle(fontFamily: 'Space Mono'),
              ),
              const Text(
                'SHIFT REDLINE (RPM)',
                style: TextStyle(
                  color: DrivePalette.slateMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              TextFormField(
                controller: _redlineController,
                decoration: const InputDecoration(
                  hintText: 'Auto (80% of max)',
                  helperText:
                      'Leave empty to light SHIFT at 80% of the car’s redline.',
                ),
                keyboardType: TextInputType.number,
                style: const TextStyle(fontFamily: 'Space Mono'),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _tabCard(
            title: 'Session & Security',
            children: <Widget>[
              _switchRow(
                label: 'Auto-Reconnect Last PC',
                value: _autoReconnect,
                onChanged: (v) => setState(() => _autoReconnect = v),
              ),
              _switchRow(
                label: 'Keep Screen Awake',
                value: _keepScreenAwake,
                onChanged: (v) => setState(() => _keepScreenAwake = v),
              ),
              const Text(
                'Session IDs filter packets; they are not encryption. '
                'Use ApexLink only on a private trusted LAN.',
                style: TextStyle(
                  color: DrivePalette.mutedInk,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- Shared pieces ----------------------------------------------------

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: DrivePalette.pitSlate,
      border: Border.all(color: DrivePalette.gunmetal),
      borderRadius: BorderRadius.circular(16),
    );
  }

  Widget _tabCard({required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: const TextStyle(
                color: DrivePalette.ink,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < children.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 14),
              children[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: DrivePalette.slateMuted,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 11,
                fontFamily: 'Space Mono',
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SpringSlider(
          value: value,
          onChanged: onChanged,
          min: min,
          max: max,
          divisions: divisions,
          activeColor: DrivePalette.throttleGreen,
          inactiveColor: DrivePalette.gunmetal,
          thumbColor: DrivePalette.pitWhite,
          trackHeight: 4,
          thumbRadius: 12,
          hapticsEnabled: _hapticsEnabled,
          onDragStart: () => setState(() => _sliderActive = true),
          onDragEnd: () => setState(() => _sliderActive = false),
        ),
      ],
    );
  }

  Widget _inspectorSlider({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double>? onChanged,
  }) {
    final divisions = (max - min).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: DrivePalette.slateMuted,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 11,
                fontFamily: 'Space Mono',
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SpringSlider(
          value: value,
          onChanged: onChanged ?? (_) {},
          min: min,
          max: max,
          divisions: divisions,
          activeColor: DrivePalette.throttleGreen,
          inactiveColor: DrivePalette.gunmetal,
          thumbColor: DrivePalette.pitWhite,
          trackHeight: 4,
          thumbRadius: 12,
          hapticsEnabled: _hapticsEnabled,
          onDragStart: onChanged != null
              ? () => setState(() => _sliderActive = true)
              : null,
          onDragEnd: onChanged != null
              ? () => setState(() => _sliderActive = false)
              : null,
        ),
      ],
    );
  }

  Widget _switchRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
    Key? key,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: DrivePalette.trackWell,
        border: Border.all(color: DrivePalette.gunmetal),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TogglePop(
            value: value,
            child: Switch(key: key, value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
  }

  Widget _toggleRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return _switchRow(label: label, value: value, onChanged: onChanged);
  }

  Widget _trayChip(String id, VoidCallback onTap) {
    final info = HudCatalog.info[id];
    return Semantics(
      button: true,
      label: 'Add ${info?.label ?? id} to HUD',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressRipple(
          maxRadius: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: DrivePalette.trackWell,
              border: Border.all(color: DrivePalette.gunmetal),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  '+ ',
                  style: TextStyle(
                    color: DrivePalette.throttleBright,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Space Mono',
                  ),
                ),
                Text(
                  info?.label ?? id,
                  style: const TextStyle(
                    color: DrivePalette.pitWhite,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _secondaryButton({
    required String label,
    required VoidCallback onTap,
    Key? key,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressRipple(
          maxRadius: 18,
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DrivePalette.pitElevated,
              border: Border.all(color: DrivePalette.gunmetal),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback onTap,
    Key? key,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressRipple(
          rippleColor: DrivePalette.brakeRedBright,
          maxRadius: 18,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DrivePalette.brakeRedBright,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: Color(0xFF2B0004),
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dangerButton({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    Key? key,
  }) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressRipple(
          maxRadius: 14,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: DrivePalette.brakeContainer,
              border: Border.all(
                color: enabled
                    ? DrivePalette.brakeRedBright
                    : DrivePalette.gunmetal,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  icon,
                  size: 14,
                  color: enabled
                      ? DrivePalette.onBrakeContainer
                      : DrivePalette.slateMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: enabled
                        ? DrivePalette.onBrakeContainer
                        : DrivePalette.slateMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Space Mono',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomActions() {
    return Row(
      children: <Widget>[
        TextButton(
          onPressed: () => _popResult(openConnection: true),
          child: Text(
            'LINK (${widget.current.host}:${widget.current.sessionId})',
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: () => _popResult(recenterNow: true),
          child: const Text('APPLY & RECENTER'),
        ),
      ],
    );
  }
}

final class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DrivePalette.pitWhite.withValues(alpha: 0.08);
    for (var x = 10.0; x < size.width; x += 20) {
      for (var y = 10.0; y < size.height; y += 20) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter oldDelegate) => false;
}
