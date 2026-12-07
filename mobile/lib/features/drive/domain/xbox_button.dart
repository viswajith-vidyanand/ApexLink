enum XboxButton {
  a(0x1000, 'A', 'HANDBRAKE', 'A · Handbrake'),
  b(0x2000, 'B', 'SHIFT +', 'B · Shift Up'),
  x(0x4000, 'X', 'SHIFT -', 'X · Shift Down'),
  y(0x8000, 'Y', 'REWIND', 'Y · Rewind'),
  leftShoulder(0x0100, 'LB', 'CLUTCH', 'LB · Clutch'),
  rightShoulder(0x0200, 'RB', 'CAMERA', 'RB · Camera'),
  dpadUp(0x0001, 'D-UP', 'PHOTO', 'D-Up · Photo / Telemetry'),
  dpadDown(0x0002, 'D-DN', 'ANNA', 'D-Down · Radio / Anna'),
  dpadLeft(0x0004, 'D-LT', 'CHAT L', 'D-Left · Quick Action'),
  dpadRight(0x0008, 'D-RT', 'CHAT R', 'D-Right · Quick Action'),
  leftThumb(0x0040, 'LS', 'HORN', 'LS · Horn'),
  rightThumb(0x0080, 'RS', 'LOOK BK', 'RS · Look Back'),
  back(0x0020, 'VIEW', 'MAP', 'View · World Map'),
  start(0x0010, 'MENU', 'PAUSE', 'Menu · Forza Menu'),
  guide(0x0400, 'XBOX', 'GUIDE', 'Guide · Xbox Overlay');

  const XboxButton(
    this.bitMask,
    this.shortCode,
    this.defaultActionLabel,
    this.description,
  );

  final int bitMask;
  final String shortCode;
  final String defaultActionLabel;
  final String description;

  static const int supportedMask = 0x0000F7FF;

  static XboxButton? fromName(String? name) {
    if (name == null) return null;
    for (final value in XboxButton.values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static int combineMasks(Iterable<XboxButton> buttons) {
    var mask = 0;
    for (final button in buttons) {
      mask |= button.bitMask;
    }
    return mask & supportedMask;
  }
}
