import 'package:sim_racing_controller/features/drive/data/control_frame_codec.dart';

abstract interface class ControlFrameSink {
  void send(ControlFrame frame);
  void close();
}
