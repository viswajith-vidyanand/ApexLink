import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

final class MapCaptureFrame {
  const MapCaptureFrame({
    required this.sessionId,
    required this.sequence,
    required this.lightsOn,
    required this.imageBytes,
  });

  final int sessionId;
  final int sequence;
  final bool? lightsOn;
  final Uint8List imageBytes;
}

const int mapCaptureHeaderLength = 14;
const int mapCaptureMaxPayloadBytes = 32768;
const int mapCaptureVersion = 1;
const int mapCaptureFlagLightsKnown = 0x01;
const int mapCaptureFlagLightsOn = 0x02;
const int _supportedFlagMask = mapCaptureFlagLightsKnown | mapCaptureFlagLightsOn;

MapCaptureFrame? decodeMapCapturePacket(Uint8List packet) {
  if (packet.length <= mapCaptureHeaderLength) return null;
  if (packet[0] != 0x53 ||
      packet[1] != 0x52 ||
      packet[2] != 0x4D ||
      packet[3] != 0x31) {
    return null;
  }
  if (packet[4] != mapCaptureVersion) return null;
  final flags = packet[5];
  if ((flags & ~_supportedFlagMask) != 0) return null;

  final lightsKnown = (flags & mapCaptureFlagLightsKnown) != 0;
  final lightsOnFlag = (flags & mapCaptureFlagLightsOn) != 0;
  if (lightsOnFlag && !lightsKnown) return null;

  final payloadLength = packet.length - mapCaptureHeaderLength;
  if (payloadLength > mapCaptureMaxPayloadBytes) return null;

  final header = ByteData.sublistView(packet, 0, mapCaptureHeaderLength);
  final sessionId = header.getUint32(6, Endian.little);
  if (sessionId == 0) return null;

  final sequence = header.getUint32(10, Endian.little);
  final bool? lightsOn = lightsKnown ? lightsOnFlag : null;
  return MapCaptureFrame(
    sessionId: sessionId,
    sequence: sequence,
    lightsOn: lightsOn,
    imageBytes: Uint8List.fromList(packet.sublist(mapCaptureHeaderLength)),
  );
}

final class MapCaptureClient {
  MapCaptureClient._(this._socket, this._sessionId) {
    _subscription = _socket.listen(_handleEvent);
  }

  final RawDatagramSocket _socket;
  final int _sessionId;
  final StreamController<MapCaptureFrame> _controller =
      StreamController<MapCaptureFrame>.broadcast();
  StreamSubscription<RawSocketEvent>? _subscription;
  int? _lastSequence;

  static Future<MapCaptureClient> bind({
    required int sessionId,
    int port = 20130,
  }) async {
    if (sessionId <= 0 || sessionId > 0xFFFFFFFF) {
      throw ArgumentError.value(sessionId, 'sessionId', 'Must be a nonzero uint32.');
    }
    if (port < 0 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Must be between 0 and 65535.');
    }
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    return MapCaptureClient._(socket, sessionId);
  }

  int get port => _socket.port;
  Stream<MapCaptureFrame> get frames => _controller.stream;

  void _handleEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    while (true) {
      final datagram = _socket.receive();
      if (datagram == null) break;
      final frame = decodeMapCapturePacket(datagram.data);
      if (frame == null || frame.sessionId != _sessionId) continue;
      if (_lastSequence != null && frame.sequence <= _lastSequence!) continue;
      _lastSequence = frame.sequence;
      _controller.add(frame);
    }
  }

  Future<void> close() async {
    await _subscription?.cancel();
    _socket.close();
    await _controller.close();
  }
}
