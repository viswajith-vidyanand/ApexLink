import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/udp_control_sender.dart';

void main() {
  test('sends the exact control frame to the configured UDP destination', () async {
    final receiver = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(receiver.close);
    final sender = await UdpControlSender.connect(
      host: '127.0.0.1',
      port: receiver.port,
    );
    addTearDown(sender.close);
    const frame = ControlFrame(
      sequence: 42,
      sessionId: 7,
      timestampMs: 100,
      steering: 0.25,
      throttle: 0.5,
      brake: 0,
      buttons: 0,
    );

    sender.send(frame);
    final events = StreamIterator<RawSocketEvent>(receiver);
    Datagram? datagram;
    while (await events.moveNext()) {
      if (events.current == RawSocketEvent.read) {
        datagram = receiver.receive();
        break;
      }
    }
    await events.cancel();

    expect(datagram, isNotNull);
    expect(datagram!.data, orderedEquals(encodeControlFrame(frame)));
  });
}
