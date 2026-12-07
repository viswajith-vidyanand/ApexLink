import 'package:sim_racing_controller/features/drive/domain/xbox_button.dart';

final class DeckSlot {
  const DeckSlot({required this.id, required this.label, required this.button});

  final String id;
  final String label;
  final XboxButton button;

  DeckSlot copyWith({String? id, String? label, XboxButton? button}) {
    return DeckSlot(
      id: id ?? this.id,
      label: label ?? this.label,
      button: button ?? this.button,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'button': button.name,
  };

  static DeckSlot? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'];
    final label = raw['label'];
    final buttonRaw = raw['button'];
    final button = XboxButton.fromName(buttonRaw is String ? buttonRaw : null);
    if (id is! String || id.isEmpty || label is! String || button == null) {
      return null;
    }
    final trimmed = label.trim();
    return DeckSlot(
      id: id,
      label: trimmed.isEmpty ? button.defaultActionLabel : trimmed,
      button: button,
    );
  }
}

enum DeckPreset {
  // Default layout mirrors the Stitch AMOLED footer 1:1:
  // E-Brake / Shift - | Lights / Map / Cam / Menu | Shift + / Rewind.
  // The footer groups slots by button (A/X left, B/Y right, the rest in the
  // middle utility well), so customized decks keep the same structure.
  horizonRace('FORZA RACE', <DeckSlot>[
    DeckSlot(id: 'slot-1', label: 'E-Brake', button: XboxButton.a),
    DeckSlot(id: 'slot-2', label: 'Shift -', button: XboxButton.x),
    DeckSlot(id: 'slot-3', label: 'Lights', button: XboxButton.leftThumb),
    DeckSlot(id: 'slot-4', label: 'Map', button: XboxButton.back),
    DeckSlot(id: 'slot-5', label: 'Cam', button: XboxButton.rightShoulder),
    DeckSlot(id: 'slot-6', label: 'Menu', button: XboxButton.start),
    DeckSlot(id: 'slot-7', label: 'Shift +', button: XboxButton.b),
    DeckSlot(id: 'slot-8', label: 'Rewind', button: XboxButton.y),
  ]),
  driftManual('DRIFT / CLUTCH', <DeckSlot>[
    DeckSlot(id: 'slot-1', label: 'HANDBRAKE', button: XboxButton.a),
    DeckSlot(id: 'slot-2', label: 'CLUTCH', button: XboxButton.leftShoulder),
    DeckSlot(id: 'slot-3', label: 'SHIFT -', button: XboxButton.x),
    DeckSlot(id: 'slot-4', label: 'SHIFT +', button: XboxButton.b),
    DeckSlot(id: 'slot-5', label: 'LOOK BK', button: XboxButton.rightThumb),
  ]),
  cruiseExplore('CRUISE / EXPLORE', <DeckSlot>[
    DeckSlot(id: 'slot-1', label: 'HORN', button: XboxButton.leftThumb),
    DeckSlot(id: 'slot-2', label: 'MAP', button: XboxButton.back),
    DeckSlot(id: 'slot-3', label: 'CAMERA', button: XboxButton.rightShoulder),
    DeckSlot(id: 'slot-4', label: 'PHOTO', button: XboxButton.dpadUp),
    DeckSlot(id: 'slot-5', label: 'MENU', button: XboxButton.start),
  ]);

  const DeckPreset(this.label, this.slots);

  final String label;
  final List<DeckSlot> slots;
}
