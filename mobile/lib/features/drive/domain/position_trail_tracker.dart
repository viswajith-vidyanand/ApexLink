import 'dart:math' as math;
import 'dart:ui';

final class PositionTrailTracker {
  PositionTrailTracker({this.maxPoints = 48}) {
    if (maxPoints < 2) {
      throw ArgumentError.value(maxPoints, 'maxPoints', 'Must be at least two.');
    }
  }

  final int maxPoints;
  final List<Offset> _worldPoints = <Offset>[];

  void add(double x, double z) {
    if (!x.isFinite || !z.isFinite) return;
    if (_worldPoints.isNotEmpty) {
      final last = _worldPoints.last;
      final distance = math.sqrt(math.pow(x - last.dx, 2) + math.pow(z - last.dy, 2));
      if (distance < 1) return;
    }
    _worldPoints.add(Offset(x, z));
    if (_worldPoints.length > maxPoints) _worldPoints.removeAt(0);
  }

  List<Offset> get points {
    if (_worldPoints.isEmpty) return const <Offset>[];
    if (_worldPoints.length == 1) return const <Offset>[Offset(0.5, 0.5)];

    final xs = _worldPoints.map((point) => point.dx);
    final zs = _worldPoints.map((point) => point.dy);
    final minX = xs.reduce(math.min);
    final maxX = xs.reduce(math.max);
    final minZ = zs.reduce(math.min);
    final maxZ = zs.reduce(math.max);
    final centerX = (minX + maxX) / 2;
    final centerZ = (minZ + maxZ) / 2;
    final range = math.max(maxX - minX, maxZ - minZ);
    if (range == 0) return List<Offset>.filled(_worldPoints.length, const Offset(0.5, 0.5));

    return List<Offset>.unmodifiable(
      _worldPoints.map((point) {
        final dx = 0.5 + ((point.dx - centerX) / range) * 0.8;
        final dy = 0.5 - ((point.dy - centerZ) / range) * 0.8;
        return Offset(dx.clamp(0.1, 0.9), dy.clamp(0.1, 0.9));
      }),
    );
  }
}
