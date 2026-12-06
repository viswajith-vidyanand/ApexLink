import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class DashboardPanel extends StatelessWidget {
  const DashboardPanel({required this.telemetry, super.key});

  final DashboardTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    final rpmRatio = switch ((telemetry.rpm, telemetry.maxRpm)) {
      (final rpm?, final maxRpm?) when maxRpm > 0 =>
        (rpm / maxRpm).clamp(0.0, 1.0),
      _ => 0.0,
    };

    return Container(
      decoration: BoxDecoration(
        color: DrivePalette.asphaltRaised,
        border: Border.all(color: DrivePalette.mutedInk.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ClipRect(
        child: Stack(
          children: <Widget>[
            _MiniMapLayer(state: telemetry.miniMap),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'FH6 · DASH',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: DrivePalette.mutedInk,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        telemetry.isDemo
                            ? 'DEMO DATA'
                            : telemetry.isLive
                            ? 'TELEMETRY LIVE'
                            : 'WAITING FOR DRIVE',
                        style: TextStyle(
                          color: telemetry.isLive
                              ? DrivePalette.ink
                              : DrivePalette.amber,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _RevBand(value: rpmRatio),
                  const SizedBox(height: 5),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      telemetry.rpm == null
                          ? '—'
                          : '${_formatNumber(telemetry.rpm!)} RPM',
                      style: const TextStyle(
                        color: DrivePalette.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text(
                              telemetry.gear ?? '—',
                              style: const TextStyle(
                                color: DrivePalette.ink,
                                fontSize: 64,
                                height: 0.9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Text(
                              'GEAR',
                              style: TextStyle(
                                color: DrivePalette.mutedInk,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 24),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              telemetry.speedKph == null
                                  ? '—'
                                  : telemetry.speedKph!.round().toString(),
                              style: const TextStyle(
                                color: DrivePalette.ink,
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Text(
                              'km/h',
                              style: TextStyle(
                                color: DrivePalette.mutedInk,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      _Indicator(
                        label: 'SHIFT',
                        active: rpmRatio >= 0.8 && telemetry.isLive,
                      ),
                      const _Indicator(label: 'SLIP —'),
                      const _Indicator(label: 'LIGHTS —'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatNumber(double value) {
    return value.round().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }
}

final class _RevBand extends StatelessWidget {
  const _RevBand({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Engine RPM ${(value * 100).round()} percent',
      child: Container(
        height: 13,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          border: Border.all(color: DrivePalette.mutedInk),
          color: DrivePalette.asphalt,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value,
            child: ColoredBox(
              color: value >= 0.8 ? DrivePalette.amber : DrivePalette.ink,
            ),
          ),
        ),
      ),
    );
  }
}

final class _Indicator extends StatelessWidget {
  const _Indicator({required this.label, this.active = false});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: active ? DrivePalette.amber : DrivePalette.asphalt,
        border: Border.all(
          color: active ? DrivePalette.ink : DrivePalette.mutedInk,
          width: active ? 2 : 1,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? DrivePalette.asphalt : DrivePalette.mutedInk,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}

final class _MiniMapLayer extends StatelessWidget {
  const _MiniMapLayer({required this.state});

  final MiniMapState state;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: state.visible ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Opacity(
                  opacity: 0.18,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const RadialGradient(
                      colors: <Color>[Colors.white, Colors.transparent],
                      stops: <double>[0.35, 1],
                    ).createShader(bounds),
                    child: CustomPaint(painter: _TrailPainter(state.points)),
                  ),
                ),
              ),
              if (state.isDemo)
                const Positioned(
                  left: 12,
                  bottom: 48,
                  child: Text(
                    'DEMO TRAIL',
                    style: TextStyle(
                      color: DrivePalette.mutedInk,
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _TrailPainter extends CustomPainter {
  const _TrailPainter(this.points);

  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path();
    final first = points.first;
    path.moveTo(first.dx * size.width, first.dy * size.height);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx * size.width, point.dy * size.height);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = DrivePalette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) => oldDelegate.points != points;
}
