import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';

void main() {
  test('encodes the shared v1 golden frame', () {
    const frame = ControlFrame(
      sequence: 0x01020304,
      sessionId: 0xA0B0C0D0,
      timestampMs: 0x0102030405060708,
      steering: 0.5,
      throttle: 0.25,
      brake: 1,
      buttons: 0x11223344,
    );

    final bytes = encodeControlFrame(frame);

    expect(bytes.length, 32);
    expect(
      bytes.take(22),
      orderedEquals(<int>[
        0x53, 0x52, 0x43, 0x31,
        0x01, 0x00,
        0x04, 0x03, 0x02, 0x01,
        0xD0, 0xC0, 0xB0, 0xA0,
        0x08, 0x07, 0x06, 0x05, 0x04, 0x03, 0x02, 0x01,
      ]),
    );
    expect(bytes.sublist(22), orderedEquals(<int>[
      0x00, 0x40,
      0x00, 0x40,
      0xFF, 0xFF,
      0x44, 0x33, 0x22, 0x11,
    ]));
  });

  test('encodes negative steering as a signed 16-bit value', () {
    const frame = ControlFrame(
      sequence: 1,
      sessionId: 2,
      timestampMs: 3,
      steering: -1,
      throttle: 0,
      brake: 0,
      buttons: 0,
    );

    expect(encodeControlFrame(frame).sublist(22, 24), orderedEquals(<int>[1, 128]));
  });

  test('neutral preserves identity and releases every input', () {
    const frame = ControlFrame(
      sequence: 8,
      sessionId: 9,
      timestampMs: 10,
      steering: 0.8,
      throttle: 1,
      brake: 1,
      buttons: 99,
    );

    final neutral = frame.neutral();

    expect(neutral.sequence, 8);
    expect(neutral.sessionId, 9);
    expect(neutral.timestampMs, 10);
    expect(neutral.steering, 0);
    expect(neutral.throttle, 0);
    expect(neutral.brake, 0);
    expect(neutral.buttons, 0);
  });

  test('rejects non-finite and out-of-range analog inputs', () {
    ControlFrame frameWith(double value) => ControlFrame(
      sequence: 1,
      sessionId: 2,
      timestampMs: 3,
      steering: value,
      throttle: 0,
      brake: 0,
      buttons: 0,
    );

    expect(() => encodeControlFrame(frameWith(double.nan)), throwsArgumentError);
    expect(() => encodeControlFrame(frameWith(1.1)), throwsArgumentError);
    expect(() => encodeControlFrame(frameWith(-1.1)), throwsArgumentError);
  });

  test('byte data is independent between encodes', () {
    const frame = ControlFrame(
      sequence: 1,
      sessionId: 2,
      timestampMs: 3,
      steering: 0,
      throttle: 0,
      brake: 0,
      buttons: 0,
    );

    final Uint8List first = encodeControlFrame(frame);
    final Uint8List second = encodeControlFrame(frame);
    first[0] = 0;

    expect(second[0], 0x53);
  });
}
