import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class ActionDeckBar extends StatefulWidget {
  const ActionDeckBar({
    required this.slots,
    required this.onButtonsChanged,
    required this.onOpenDeck,
    this.enabled = true,
    this.locked = false,
    this.resetGeneration = 0,
    this.compact = false,
    super.key,
  });

  final List<DeckSlot> slots;
  final ValueChanged<int> onButtonsChanged;
  final VoidCallback onOpenDeck;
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

  @override
  Widget build(BuildContext context) {
    final height = widget.compact ? 42.0 : 48.0;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < widget.slots.length; i++) ...<Widget>[
            Expanded(
              child: _DeckActionButton(
                key: ValueKey<String>('deck-slot-${widget.slots[i].id}'),
                slot: widget.slots[i],
                pressed: _activeSlots.containsKey(widget.slots[i].id),
                enabled: widget.enabled,
                resetGeneration: widget.resetGeneration,
                compact: widget.compact,
                onChanged: (pressed) =>
                    _setSlotPressed(widget.slots[i], pressed),
              ),
            ),
            const SizedBox(width: 6),
          ],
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

final class _DeckActionButton extends StatefulWidget {
  const _DeckActionButton({
    required this.slot,
    required this.pressed,
    required this.enabled,
    required this.resetGeneration,
    required this.compact,
    required this.onChanged,
    super.key,
  });

  final DeckSlot slot;
  final bool pressed;
  final bool enabled;
  final int resetGeneration;
  final bool compact;
  final ValueChanged<bool> onChanged;

  @override
  State<_DeckActionButton> createState() => _DeckActionButtonState();
}

class _DeckActionButtonState extends State<_DeckActionButton> {
  final Set<int> _pointers = <int>{};
  bool _semanticHeld = false;

  @override
  void didUpdateWidget(_DeckActionButton oldWidget) {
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
    final foreground = widget.pressed
        ? DrivePalette.onThrottleContainer
        : DrivePalette.pitWhite;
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
          scale: widget.pressed ? 0.95 : 1.0,
          duration: DriveMotion.duration(context, 70),
          curve: DriveMotion.easeOut,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 95),
            curve: DriveMotion.easeOut,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: widget.pressed
                  ? DrivePalette.throttleContainer
                  : DrivePalette.pitElevated,
              border: Border.all(
                color: widget.pressed
                    ? DrivePalette.throttleGreen
                    : DrivePalette.gunmetal,
                width: widget.pressed ? 1.5 : 1,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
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
                  if (!widget.compact)
                    Text(
                      widget.slot.button.shortCode,
                      maxLines: 1,
                      style: TextStyle(
                        color: foreground.withValues(alpha: 0.72),
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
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
