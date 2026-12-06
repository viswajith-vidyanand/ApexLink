import 'dart:typed_data';

final class ControlFrame {
  const ControlFrame({
    required this.sequence,
    required this.sessionId,
    required this.timestampMs,
    required this.steering,
    required this.throttle,
    required this.brake,
    required this.buttons,
  });

  final int sequence;
  final int sessionId;
  final int timestampMs;
  final double steering;
  final double throttle;
  final double brake;
  final int buttons;

  ControlFrame neutral() => ControlFrame(
    sequence: sequence,
    sessionId: sessionId,
    timestampMs: timestampMs,
    steering: 0,
    throttle: 0,
    brake: 0,
    buttons: 0,
  );
}

Uint8List encodeControlFrame(ControlFrame frame) {
  _validateUnsigned(frame.sequence, BigInt.from(0xFFFFFFFF), 'sequence');
  _validateUnsigned(frame.sessionId, BigInt.from(0xFFFFFFFF), 'sessionId');
  _validateUnsigned(
    frame.timestampMs,
    BigInt.parse('FFFFFFFFFFFFFFFF', radix: 16),
    'timestampMs',
  );
  _validateUnsigned(frame.buttons, BigInt.from(0xFFFFFFFF), 'buttons');
  _validateAnalog(frame.steering, -1, 1, 'steering');
  _validateAnalog(frame.throttle, 0, 1, 'throttle');
  _validateAnalog(frame.brake, 0, 1, 'brake');

  final bytes = Uint8List(32);
  final data = ByteData.view(bytes.buffer);
  data.setUint8(0, 0x53);
  data.setUint8(1, 0x52);
  data.setUint8(2, 0x43);
  data.setUint8(3, 0x31);
  data.setUint8(4, 1);
  data.setUint8(5, 0);
  data.setUint32(6, frame.sequence, Endian.little);
  data.setUint32(10, frame.sessionId, Endian.little);
  data.setUint64(14, frame.timestampMs, Endian.little);
  data.setInt16(22, (frame.steering * 32767).round(), Endian.little);
  data.setUint16(24, (frame.throttle * 65535).round(), Endian.little);
  data.setUint16(26, (frame.brake * 65535).round(), Endian.little);
  data.setUint32(28, frame.buttons, Endian.little);
  return bytes;
}

void _validateUnsigned(int value, BigInt maximum, String name) {
  if (value < 0 || BigInt.from(value) > maximum) {
    throw ArgumentError.value(value, name, 'Must fit the protocol integer.');
  }
}

void _validateAnalog(double value, double min, double max, String name) {
  if (!value.isFinite || value < min || value > max) {
    throw ArgumentError.value(value, name, 'Must be finite and within $min…$max.');
  }
}
