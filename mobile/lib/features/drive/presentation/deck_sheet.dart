import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

Future<List<DeckSlot>?> showDeckSheet(
  BuildContext context, {
  required List<DeckSlot> currentSlots,
  required ValueChanged<int> onPadButtonsChanged,
  bool canEdit = true,
}) async {
  try {
    return await Navigator.of(context).push<List<DeckSlot>>(
      buildFluidPageRoute<List<DeckSlot>>(
        context,
        expandFrom: const Alignment(0.92, 0.85),
        builder: (context) => ControlDeckPage(
          currentSlots: currentSlots,
          onPadButtonsChanged: onPadButtonsChanged,
          canEdit: canEdit,
        ),
      ),
    );
  } finally {
    onPadButtonsChanged(0);
  }
}

/// Full-screen control deck editor: hold-to-press Full Pad plus the
/// quick-deck customizer (presets, add/edit/remove slots).
final class ControlDeckPage extends StatefulWidget {
  const ControlDeckPage({
    required this.currentSlots,
    required this.onPadButtonsChanged,
    required this.canEdit,
    super.key,
  });

  final List<DeckSlot> currentSlots;
  final ValueChanged<int> onPadButtonsChanged;
  final bool canEdit;

  @override
  State<ControlDeckPage> createState() => _ControlDeckPageState();
}

class _ControlDeckPageState extends State<ControlDeckPage> {
  late List<DeckSlot> _slots = List<DeckSlot>.from(widget.currentSlots);
  bool _editMode = false;
  final Set<XboxButton> _heldButtons = <XboxButton>{};

  void _setButtonHeld(XboxButton button, bool held) {
    setState(() {
      if (held) {
        _heldButtons.add(button);
      } else {
        _heldButtons.remove(button);
      }
    });
    widget.onPadButtonsChanged(XboxButton.combineMasks(_heldButtons));
  }

  void _applyPreset(DeckPreset preset) {
    setState(() {
      _slots = List<DeckSlot>.from(preset.slots);
    });
  }

  void _addSlot() {
    if (_slots.length >= 8) return;
    final used = _slots.map((s) => s.button).toSet();
    final candidate = XboxButton.values.firstWhere(
      (b) => !used.contains(b),
      orElse: () => XboxButton.leftShoulder,
    );
    setState(() {
      _slots.add(
        DeckSlot(
          id: 'slot-${DateTime.now().microsecondsSinceEpoch}',
          label: candidate.defaultActionLabel,
          button: candidate,
        ),
      );
    });
  }

  Future<void> _editSlot(int index) async {
    final existing = _slots[index];
    final controller = TextEditingController(text: existing.label);
    var selectedButton = existing.button;

    final updated = await showMotorsportDialog<DeckSlot>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocalState) => AlertDialog(
          backgroundColor: DrivePalette.asphaltRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: DrivePalette.gunmetal),
          ),
          title: const Text('EDIT QUICK SLOT'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const ValueKey<String>('slot-label-field'),
                controller: controller,
                maxLength: 12,
                decoration: const InputDecoration(labelText: 'Button label'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<XboxButton>(
                key: const ValueKey<String>('slot-xbox-dropdown'),
                initialValue: selectedButton,
                dropdownColor: DrivePalette.asphaltRaised,
                decoration: const InputDecoration(labelText: 'Xbox 360 action'),
                items: XboxButton.values
                    .map(
                      (button) => DropdownMenuItem<XboxButton>(
                        value: button,
                        child: Text(button.description),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setLocalState(() {
                    if (controller.text.trim().isEmpty ||
                        controller.text.trim() ==
                            selectedButton.defaultActionLabel) {
                      controller.text = value.defaultActionLabel;
                    }
                    selectedButton = value;
                  });
                },
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('CANCEL'),
            ),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                Navigator.of(dialogContext).pop(
                  existing.copyWith(
                    label: text.isEmpty
                        ? selectedButton.defaultActionLabel
                        : text.toUpperCase(),
                    button: selectedButton,
                  ),
                );
              },
              child: const Text('APPLY'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (updated != null && mounted) {
      setState(() => _slots[index] = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.surface,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                PressScale(
                  child: IconButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .pop(widget.canEdit ? _slots : null),
                    tooltip: 'Back to controller',
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'HORIZON CONTROL DECK',
                        style: TextStyle(
                          color: DrivePalette.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      Text(
                        'Customize the quick deck or press the full pad',
                        style: TextStyle(
                          color: DrivePalette.mutedInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.canEdit) ...<Widget>[
                  SlidingPillRail(
                    width: 208,
                    height: 36,
                    selectedIndex: _editMode ? 1 : 0,
                    labels: const <String>['FULL PAD', 'CUSTOMIZE'],
                    semanticLabels: const <String>[
                      'Full pad',
                      'Customize deck',
                    ],
                    fontSize: 10,
                    onSelected: (i) {
                      setState(() {
                        _editMode = i == 1;
                        if (_editMode) _heldButtons.clear();
                      });
                      if (i == 1) widget.onPadButtonsChanged(0);
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SlidingFadeSwitcher(
                switchKey: _editMode,
                index: _editMode ? 1 : 0,
                durationMs: 320,
                reverseDurationMs: 250,
                boundedHeight: true,
                child: _editMode
                    ? _CustomizeView(
                        slots: _slots,
                        onApplyPreset: _applyPreset,
                        onEditSlot: _editSlot,
                        onRemoveSlot: _slots.length > 2
                            ? (index) => setState(() => _slots.removeAt(index))
                            : null,
                        onAddSlot: _slots.length < 8 ? _addSlot : null,
                      )
                    : _FullPadGrid(
                        heldButtons: _heldButtons,
                        onButtonHeld: _setButtonHeld,
                      ),
              ),
            ),
            if (_editMode) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('DISCARD'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_slots),
                    child: const Text('SAVE DECK'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _FullPadGrid extends StatelessWidget {
  const _FullPadGrid({required this.heldButtons, required this.onButtonHeld});

  final Set<XboxButton> heldButtons;
  final void Function(XboxButton button, bool held) onButtonHeld;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.9,
      ),
      itemCount: XboxButton.values.length,
      itemBuilder: (context, index) {
        final button = XboxButton.values[index];
        final held = heldButtons.contains(button);
        return _PadHoldButton(
          button: button,
          held: held,
          onChanged: (state) => onButtonHeld(button, state),
        );
      },
    );
  }
}

final class _PadHoldButton extends StatefulWidget {
  const _PadHoldButton({
    required this.button,
    required this.held,
    required this.onChanged,
  });

  final XboxButton button;
  final bool held;
  final ValueChanged<bool> onChanged;

  @override
  State<_PadHoldButton> createState() => _PadHoldButtonState();
}

class _PadHoldButtonState extends State<_PadHoldButton> {
  final Set<int> _pointers = <int>{};

  @override
  Widget build(BuildContext context) {
    final fg = widget.held
        ? DrivePalette.onThrottleContainer
        : DrivePalette.pitWhite;
    return Semantics(
      button: true,
      toggled: widget.held,
      label: widget.button.description,
      onTap: () => widget.onChanged(!widget.held),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          final empty = _pointers.isEmpty;
          _pointers.add(event.pointer);
          if (empty) widget.onChanged(true);
        },
        onPointerUp: (event) {
          if (_pointers.remove(event.pointer) && _pointers.isEmpty) {
            widget.onChanged(false);
          }
        },
        onPointerCancel: (event) {
          if (_pointers.remove(event.pointer) && _pointers.isEmpty) {
            widget.onChanged(false);
          }
        },
        child: AnimatedScale(
          scale: widget.held ? 0.94 : 1.0,
          duration: DriveMotion.duration(context, 70),
          curve: DriveMotion.easeOut,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 95),
            curve: DriveMotion.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: widget.held
                  ? DrivePalette.throttleContainer
                  : DrivePalette.pitElevated,
              border: Border.all(
                color: widget.held
                    ? DrivePalette.throttleGreen
                    : DrivePalette.gunmetal,
                width: widget.held ? 1.5 : 1,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    widget.button.defaultActionLabel,
                    style: TextStyle(
                      color: fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    widget.button.shortCode,
                    style: TextStyle(
                      color: widget.held
                          ? DrivePalette.pitWhite.withValues(alpha: 0.85)
                          : DrivePalette.slateMuted,
                      fontSize: 9,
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

final class _CustomizeView extends StatelessWidget {
  const _CustomizeView({
    required this.slots,
    required this.onApplyPreset,
    required this.onEditSlot,
    required this.onRemoveSlot,
    required this.onAddSlot,
  });

  final List<DeckSlot> slots;
  final ValueChanged<DeckPreset> onApplyPreset;
  final ValueChanged<int> onEditSlot;
  final ValueChanged<int>? onRemoveSlot;
  final VoidCallback? onAddSlot;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in DeckPreset.values)
                ActionChip(
                  label: Text(preset.label),
                  onPressed: () => onApplyPreset(preset),
                ),
              if (onAddSlot != null)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('ADD SLOT'),
                  onPressed: onAddSlot,
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < slots.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: DrivePalette.trackWell,
                border: Border.all(color: DrivePalette.gunmetal),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${slots[i].label}  (${slots[i].button.description})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: DrivePalette.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    key: ValueKey<String>('edit-slot-$i'),
                    onPressed: () => onEditSlot(i),
                    child: const Text('EDIT'),
                  ),
                  if (onRemoveSlot != null)
                    IconButton(
                      onPressed: () => onRemoveSlot!(i),
                      tooltip: 'Remove slot',
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
