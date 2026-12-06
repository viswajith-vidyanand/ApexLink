import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/domain/position_trail_tracker.dart';

void main() {
  test('keeps a bounded trail and normalizes it inside a safe viewport', () {
    final tracker = PositionTrailTracker(maxPoints: 3);
    tracker.add(0, 0);
    tracker.add(2, 0);
    tracker.add(4, 0);
    tracker.add(6, 0);

    final points = tracker.points;
    expect(points.length, 3);
    for (final point in points) {
      expect(point.dx, greaterThanOrEqualTo(0.1));
      expect(point.dx, lessThanOrEqualTo(0.9));
      expect(point.dy, greaterThanOrEqualTo(0.1));
      expect(point.dy, lessThanOrEqualTo(0.9));
    }
  });

  test('ignores sub-meter jitter and non-finite positions', () {
    final tracker = PositionTrailTracker();
    tracker.add(0, 0);
    tracker.add(0.2, 0.2);
    tracker.add(double.nan, 2);
    tracker.add(double.infinity, 2);

    expect(tracker.points.length, 1);
  });
}
