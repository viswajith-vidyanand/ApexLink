import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

IconData? deckActionIcon(DeckSlot slot) {
  final upper = slot.label.toUpperCase();
  return switch (slot.button) {
    XboxButton.x when upper.contains('SHIFT') => Icons.keyboard_arrow_down,
    XboxButton.b when upper.contains('SHIFT') => Icons.keyboard_arrow_up,
    XboxButton.y when upper.contains('REWIND') => Icons.fast_rewind,
    XboxButton.rightShoulder when upper.contains('CAM') =>
      Icons.videocam_outlined,
    XboxButton.back when upper.contains('MAP') => Icons.map_outlined,
    XboxButton.start when upper.contains('MENU') || upper.contains('PAUSE') =>
      Icons.menu,
    XboxButton.leftThumb when upper.contains('LIGHT') =>
      Icons.light_mode_outlined,
    _ => null,
  };
}

/// Icon for a utility-well deck slot, by button (shared with the HUD
/// canvas footer blocks).
IconData? deckUtilityIcon(DeckSlot slot) {
  return switch (slot.button) {
    XboxButton.back => Icons.map_outlined,
    XboxButton.rightShoulder => Icons.videocam_outlined,
    XboxButton.start => Icons.menu,
    XboxButton.leftThumb =>
      slot.label.toUpperCase().contains('LIGHT')
          ? Icons.light_mode_outlined
          : Icons.volume_up_outlined,
    XboxButton.guide => Icons.sports_esports_outlined,
    _ => null,
  };
}

final class ActionDeckBar extends StatefulWidget {
  const ActionDeckBar({
    required this.slots,
    required this.onButtonsChanged,
    required this.onOpenDeck,
    this.beamMode,
    this.onLightsTapped,
    this.enabled = true,
    this.locked = false,
    this.resetGeneration = 0,
    this.compact = false,
    super.key,
  });

  final List<DeckSlot> slots;
  final ValueChanged<int> onButtonsChanged;
  final VoidCallback onOpenDeck;
  final BeamLightMode? beamMode;
  final VoidCallback? onLightsTapped;
  final bool enabled;
  final bool locked;
  final int resetGeneration;
  final bool compact;

  @override
  State<ActionDeckBar> createState() => _ActionDeckBarState();
}

class _ActionDeckBarState extends State<ActionDeckBar> {
  final Map<String, XboxButton> _activeSlots = <String, XboxButton>{};

  @override
  void didUpdateWidget(ActionDeckBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration ||
        oldWidget.slots != widget.slots) {
      if (_activeSlots.isNotEmpty) {
        _activeSlots.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onButtonsChanged(0);
        });
      }
    }
  }

  void _setSlotPressed(DeckSlot slot, bool pressed) {
    if (!widget.enabled && pressed) return;
    setState(() {
      if (pressed) {
        _activeSlots[slot.id] = slot.button;
      } else {
        _activeSlots.remove(slot.id);
      }
    });
    widget.onButtonsChanged(XboxButton.combineMasks(_activeSlots.values));
  }

  IconData? _utilityIcon(DeckSlot slot) => deckUtilityIcon(slot);

  Widget _slot(DeckSlot slot, {required bool utility}) {
    final isLights =
        slot.button == XboxButton.leftThumb &&
        slot.label.toUpperCase().contains('LIGHT');
    return DeckActionButton(
      key: ValueKey<String>('deck-slot-${slot.id}'),
      slot: slot,
      pressed: _activeSlots.containsKey(slot.id),
      enabled: widget.enabled,
      resetGeneration: widget.resetGeneration,
      compact: widget.compact,
      utility: utility,
      icon: utility ? _utilityIcon(slot) : null,
      beamMode: isLights ? widget.beamMode : null,
      onChanged: (pressed) {
        _setSlotPressed(slot, pressed);
        if (isLights && pressed) {
          widget.onLightsTapped?.call();
        }
      },
    );
  }

  Widget _groupRow(List<DeckSlot> group, {required bool utility}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < group.length; i++) ...<Widget>[
          Expanded(child: _slot(group[i], utility: utility)),
          if (i != group.length - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.compact ? 42.0 : 48.0;
    // Stitch footer grouping: A/X primary left, utilities in a bordered
    // middle well, B/Y primary right (Rewind highlighted amber). Customized
    // decks keep this structure; any other buttons join the middle well.
    final slots = widget.slots;
    final left = <DeckSlot>[
      for (final button in <XboxButton>[XboxButton.a, XboxButton.x])
        for (final slot in slots)
          if (slot.button == button) slot,
    ];
    final right = <DeckSlot>[
      for (final button in <XboxButton>[XboxButton.b, XboxButton.y])
        for (final slot in slots)
          if (slot.button == button) slot,
    ];
    final middle = <DeckSlot>[
      for (final slot in slots)
        if (slot.button != XboxButton.a &&
            slot.button != XboxButton.x &&
            slot.button != XboxButton.b &&
            slot.button != XboxButton.y)
          slot,
    ];
    final groups = <Widget>[];
    void addGroup(Widget group, int flex) {
      if (groups.isNotEmpty) groups.add(const SizedBox(width: 8));
      groups.add(Expanded(flex: flex, child: group));
    }

    if (left.isNotEmpty) addGroup(_groupRow(left, utility: false), 3);
    if (middle.isNotEmpty) {
      addGroup(
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: DrivePalette.pitSlate,
            border: Border.all(color: DrivePalette.gunmetal),
            borderRadius: BorderRadius.circular(12),
          ),
          child: _groupRow(middle, utility: true),
        ),
        6,
      );
    }
    if (right.isNotEmpty) addGroup(_groupRow(right, utility: false), 3);

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ...groups,
          if (groups.isNotEmpty) const SizedBox(width: 8),
          SizedBox(
            height: height,
            child: Semantics(
              button: true,
              label: 'Open full control deck and editor',
              child: InkWell(
                key: const ValueKey<String>('open-deck-button'),
                onTap: widget.onOpenDeck,
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: DriveMotion.duration(context, 130),
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 10 : 12,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DrivePalette.pitSlate,
                    border: Border.all(
                      color: widget.locked
                          ? DrivePalette.cautionAmber.withValues(alpha: 0.7)
                          : DrivePalette.throttleGreen,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        widget.locked ? Icons.gamepad_outlined : Icons.tune,
                        size: 16,
                        color: DrivePalette.pitWhite,
                      ),
                      const SizedBox(width: 5),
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
          ),
        ],
      ),
    );
  }
}

final class DeckActionButton extends StatefulWidget {
  const DeckActionButton({
    required this.slot,
    required this.pressed,
    required this.enabled,
    required this.resetGeneration,
    required this.compact,
    required this.onChanged,
    this.utility = false,
    this.icon,
    this.beamMode,
    super.key,
  });

  final DeckSlot slot;
  final bool pressed;
  final bool enabled;
  final int resetGeneration;
  final bool compact;
  final bool utility;
  final IconData? icon;
  final BeamLightMode? beamMode;
  final ValueChanged<bool> onChanged;

  @override
  State<DeckActionButton> createState() => DeckActionButtonState();
}

class DeckActionButtonState extends State<DeckActionButton> {
  final Set<int> _pointers = <int>{};
  bool _semanticHeld = false;

  @override
  void didUpdateWidget(DeckActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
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
    final isRewind = !widget.utility && widget.slot.button == XboxButton.y;
    final beam = widget.beamMode;
    final (beamBg, beamBorder, beamFg, beamIcon) = switch (beam) {
      BeamLightMode.high => (
        DrivePalette.throttleContainer,
        DrivePalette.throttleGreen,
        DrivePalette.onThrottleContainer,
        Icons.light_mode,
      ),
      BeamLightMode.low => (
        DrivePalette.amberContainer,
        DrivePalette.accentAmber,
        DrivePalette.onAmberContainer,
        Icons.wb_twilight,
      ),
      BeamLightMode.off => (
        DrivePalette.pitElevated,
        DrivePalette.gunmetal,
        DrivePalette.slateMuted,
        Icons.flashlight_off,
      ),
      null => (null, null, null, null),
    };
    final foreground = widget.pressed
        ? isRewind
              ? DrivePalette.carbon
              : DrivePalette.onThrottleContainer
        : beamFg ??
              (isRewind
                  ? DrivePalette.onAmberContainer
                  : DrivePalette.pitWhite);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: widget.pressed,
      label: '${widget.slot.label}, Xbox ${widget.slot.button.shortCode}',
      onTap: widget.enabled ? _toggleSemanticHold : null,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _pointerDown(event.pointer),
        onPointerUp: (event) => _pointerUp(event.pointer),
        onPointerCancel: (event) => _pointerUp(event.pointer),
        child: AnimatedScale(
          scale: widget.pressed ? 0.93 : 1.0,
          duration: DriveMotion.duration(context, 110),
          curve: DriveMotion.easeOut,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 160),
            curve: DriveMotion.springOut,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: widget.pressed
                  ? isRewind
                        ? DrivePalette.accentAmber
                        : DrivePalette.throttleContainer
                  : beamBg ??
                        (isRewind
                            ? DrivePalette.amberContainer
                            : DrivePalette.pitElevated),
              border: Border.all(
                color: widget.pressed
                    ? isRewind
                          ? DrivePalette.accentAmber
                          : DrivePalette.throttleGreen
                    : beamBorder ??
                          (isRewind
                              ? DrivePalette.accentAmber
                              : DrivePalette.gunmetal),
                width: widget.pressed || isRewind || beam == BeamLightMode.high
                    ? 1.5
                    : 1,
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: widget.pressed
                  ? <BoxShadow>[
                      BoxShadow(
                        color:
                            (isRewind
                                    ? DrivePalette.accentAmber
                                    : DrivePalette.throttleGreen)
                                .withValues(alpha: 0.42),
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
            child: widget.utility
                ? Center(
                    child: beamIcon != null
                        ? ElasticMorphIcon(
                            icon: beamIcon,
                            morphKey: beam ?? beamIcon,
                            size: widget.compact ? 17 : 19,
                            color: foreground,
                          )
                        : Icon(
                            widget.icon ??
                                deckActionIcon(widget.slot) ??
                                Icons.circle_outlined,
                            size: widget.compact ? 17 : 19,
                            color: foreground,
                          ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.slot.button == XboxButton.a &&
                            widget.slot.label.toUpperCase().contains(
                              'BRAKE',
                            )) ...<Widget>[
                          _HandbrakeGlyph(
                            color: foreground,
                            size: widget.compact ? 16 : 18,
                          ),
                          const SizedBox(width: 5),
                        ] else if ((widget.icon ??
                                deckActionIcon(widget.slot)) !=
                            null) ...<Widget>[
                          Icon(
                            widget.icon ?? deckActionIcon(widget.slot),
                            size: widget.compact ? 16 : 18,
                            color: foreground,
                          ),
                          const SizedBox(width: 4),
                        ] else ...<Widget>[
                          Text(
                            widget.slot.label,
                            maxLines: 1,
                            style: TextStyle(
                              color: foreground,
                              fontSize: widget.compact ? 10 : 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          widget.slot.button.shortCode,
                          maxLines: 1,
                          style: TextStyle(
                            color: isRewind && !widget.pressed
                                ? DrivePalette.accentAmber
                                : foreground.withValues(alpha: 0.78),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

final class _HandbrakeGlyph extends StatelessWidget {
  const _HandbrakeGlyph({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HandbrakePainter(color),
    );
  }
}

final class _HandbrakePainter extends CustomPainter {
  const _HandbrakePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(Offset(12 * s, 12 * s), 6 * s, stroke);
    final leftArc = Rect.fromCircle(
      center: Offset(12 * s, 12 * s),
      radius: 9.2 * s,
    );
    canvas.drawArc(leftArc, 2.35, 1.58, false, stroke);
    canvas.drawArc(leftArc, -0.79, 1.58, false, stroke);

    final tp = TextPainter(
      text: TextSpan(
        text: 'P',
        style: TextStyle(
          color: color,
          fontSize: 7.5 * s,
          fontWeight: FontWeight.w900,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(12 * s - tp.width / 2, 12 * s - tp.height / 2));
  }

  @override
  bool shouldRepaint(_HandbrakePainter oldDelegate) =>
      oldDelegate.color != color;
}
