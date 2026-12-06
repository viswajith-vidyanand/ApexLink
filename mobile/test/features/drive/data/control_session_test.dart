import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';
import 'package:sim_racing_controller/features/drive/data/control_session.dart';

final class FakeControlFrameSink implements ControlFrameSink {
  final frames = <ControlFrame>[];
  bool closed = false;

  @override
  void send(ControlFrame frame) => frames.add(frame);

  @override
  void close() => closed = true;
}

void main() {
  test('session sends current inputs with increasing sequence numbers', () async {
    final sink = FakeControlFrameSink();
    final session = ControlSession(
      sink: sink,
      sessionId: 99,
      updateInterval: const Duration(milliseconds: 5),
    );
    addTearDown(session.close);

    session.updateSteering(0.5);
    session.updateThrottle(0.25);
    session.updateBrake(0.75);
    session.start();
    await Future<void>.delayed(const Duration(milliseconds: 25));

    expect(sink.frames.length, greaterThan(1));
    expect(sink.frames.last.sessionId, 99);
    expect(sink.frames.last.steering, 0.5);
    expect(sink.frames.last.throttle, 0.25);
    expect(sink.frames.last.brake, 0.75);
    expect(
      sink.frames.last.sequence,
      greaterThan(sink.frames.first.sequence),
    );
  });

  test('neutralize and close release all outputs and stop transmission', () async {
    final sink = FakeControlFrameSink();
    final session = ControlSession(
      sink: sink,
      sessionId: 7,
      updateInterval: const Duration(milliseconds: 5),
    );

    session.updateSteering(1);
    session.updateThrottle(1);
    session.updateBrake(1);
    session.updateButtons(12);
    session.start();
    session.neutralize();
    expect(sink.frames.last.steering, 0);
    expect(sink.frames.last.throttle, 0);
    expect(sink.frames.last.brake, 0);
    expect(sink.frames.last.buttons, 0);

    await session.close();
    expect(sink.closed, isTrue);
    final count = sink.frames.length;
    await Future<void>.delayed(const Duration(milliseconds: 15));
    expect(sink.frames.length, count);
  });
}
