import 'dart:io';

import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_sink.dart';

final class UdpControlSender implements ControlFrameSink {
  const UdpControlSender._(this._socket, this._destination, this._port);

  final RawDatagramSocket _socket;
  final InternetAddress _destination;
  final int _port;

  static Future<UdpControlSender> connect({
    required String host,
    required int port,
  }) async {
    if (port < 1 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Must be between 1 and 65535.');
    }
    final destination = (await InternetAddress.lookup(host)).firstWhere(
      (address) => address.type == InternetAddressType.IPv4,
      orElse: () => throw const SocketException('No IPv4 destination found.'),
    );
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    return UdpControlSender._(socket, destination, port);
  }

  @override
  void send(ControlFrame frame) {
    _socket.send(encodeControlFrame(frame), _destination, _port);
  }

  @override
  void close() => _socket.close();
}
