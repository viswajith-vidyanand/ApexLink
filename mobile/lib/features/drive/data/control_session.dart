import 'dart:async';

import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_sink.dart';
import 'package:sim_racing_controller/features/drive/data/udp_control_sender.dart';

export 'package:sim_racing_controller/features/drive/data/control_frame_sink.dart';

final class ControlSession {
  factory ControlSession({
    required ControlFrameSink sink,
    required int sessionId,
    Duration updateInterval = const Duration(microseconds: 16667),
  }) {
    if (sessionId <= 0 || sessionId > 0xFFFFFFFF) {
      throw ArgumentError.value(sessionId, 'sessionId', 'Must be a nonzero uint32.');
    }
    return ControlSession._(
      sink,
      sessionId: sessionId,
      updateInterval: updateInterval,
    );
  }

  ControlSession._(
    this._sink, {
    required this.sessionId,
    required this.updateInterval,
  });

  static Future<ControlSession> connect({
    required String host,
    required int sessionId,
    int port = 20128,
  }) async {
    final sink = await UdpControlSender.connect(host: host, port: port);
    return ControlSession(sink: sink, sessionId: sessionId);
  }

  final ControlFrameSink _sink;
  final int sessionId;
  final Duration updateInterval;
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _timer;
  int _sequence = 0;
  double _steering = 0;
  double _throttle = 0;
  double _brake = 0;
  int _buttons = 0;
  bool _closed = false;

  void updateSteering(double value) => _steering = value;
  void updateThrottle(double value) => _throttle = value;
  void updateBrake(double value) => _brake = value;
  void updateButtons(int value) => _buttons = value;

  void start() {
    if (_closed) throw StateError('Cannot restart a closed control session.');
    if (_timer != null) return;
    sendNow();
    _timer = Timer.periodic(updateInterval, (_) => sendNow());
  }

  void sendNow() {
    if (_closed) return;
    final frame = ControlFrame(
      sequence: _sequence++,
      sessionId: sessionId,
      timestampMs: _clock.elapsedMilliseconds,
      steering: _steering,
      throttle: _throttle,
      brake: _brake,
      buttons: _buttons,
    );
    _sink.send(frame);
  }

  void neutralize() {
    _steering = 0;
    _throttle = 0;
    _brake = 0;
    _buttons = 0;
    sendNow();
  }

  Future<void> close() async {
    if (_closed) return;
    _timer?.cancel();
    neutralize();
    _closed = true;
    _clock.stop();
    _sink.close();
  }
}
