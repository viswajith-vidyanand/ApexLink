import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/map_capture_client.dart';

Uint8List _encodeMapPacket({
  required int sessionId,
  required int sequence,
  required List<int> payload,
  int flags = 0,
}) {
  final bytes = Uint8List(14 + payload.length);
  bytes[0] = 0x53; // S
  bytes[1] = 0x52; // R
  bytes[2] = 0x4D; // M
  bytes[3] = 0x31; // 1
  bytes[4] = 1;
  bytes[5] = flags;
  final header = ByteData.sublistView(bytes, 0, 14);
  header.setUint32(6, sessionId, Endian.little);
  header.setUint32(10, sequence, Endian.little);
  bytes.setRange(14, bytes.length, payload);
  return bytes;
}

void main() {
  test('decodes valid SRM1 map capture packet and lights flags', () {
    final packet = _encodeMapPacket(
      sessionId: 42,
      sequence: 7,
      flags: mapCaptureFlagLightsKnown | mapCaptureFlagLightsOn,
      payload: <int>[0xFF, 0xD8, 0xFF, 0xD9],
    );

    final frame = decodeMapCapturePacket(packet);
    expect(frame, isNotNull);
    expect(frame!.sessionId, 42);
    expect(frame.sequence, 7);
    expect(frame.lightsOn, isTrue);
    expect(frame.imageBytes, orderedEquals(<int>[0xFF, 0xD8, 0xFF, 0xD9]));
  });

  test('rejects invalid SRM1 magic, flags, or empty payload', () {
    final valid = _encodeMapPacket(
      sessionId: 1,
      sequence: 1,
      payload: <int>[1, 2, 3],
    );
    expect(decodeMapCapturePacket(valid), isNotNull);

    final badMagic = Uint8List.fromList(valid)..[0] = 0x58;
    expect(decodeMapCapturePacket(badMagic), isNull);

    final badFlags = Uint8List.fromList(valid)..[5] = 0x80;
    expect(decodeMapCapturePacket(badFlags), isNull);

    final illegalLights = Uint8List.fromList(valid)..[5] = mapCaptureFlagLightsOn;
    expect(decodeMapCapturePacket(illegalLights), isNull);

    final emptyPayload = _encodeMapPacket(
      sessionId: 1,
      sequence: 1,
      payload: const <int>[],
    );
    expect(decodeMapCapturePacket(emptyPayload), isNull);
  });

  test('MapCaptureClient filters wrong session and stale sequences over UDP', () async {
    final client = await MapCaptureClient.bind(sessionId: 42, port: 0);
    addTearDown(client.close);
    final sender = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(sender.close);

    final received = client.frames.take(2).toList();
    sender.send(
      _encodeMapPacket(sessionId: 99, sequence: 50, payload: <int>[1, 2]),
      InternetAddress.loopbackIPv4,
      client.port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    sender.send(
      _encodeMapPacket(sessionId: 42, sequence: 10, payload: <int>[3, 4]),
      InternetAddress.loopbackIPv4,
      client.port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    sender.send(
      _encodeMapPacket(sessionId: 42, sequence: 9, payload: <int>[5, 6]),
      InternetAddress.loopbackIPv4,
      client.port,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    sender.send(
      _encodeMapPacket(
        sessionId: 42,
        sequence: 11,
        flags: mapCaptureFlagLightsKnown,
        payload: <int>[7, 8],
      ),
      InternetAddress.loopbackIPv4,
      client.port,
    );

    final frames = await received.timeout(const Duration(seconds: 2));
    expect(frames.length, 2);
    expect(frames.first.sequence, 10);
    expect(frames.first.lightsOn, isNull);
    expect(frames.last.sequence, 11);
    expect(frames.last.lightsOn, isFalse);
  });
}
