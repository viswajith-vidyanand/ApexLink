import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

/// Screen-enter motion must never be able to leave the UI invisible.
///
/// ScreenTransition, StaggeredEnter and WipeTransition all render either
/// `Opacity(0)` or an opaque full-screen black panel at animation start, and
/// rely on the animation reaching its end to become visible. That silently
/// worked only because the OS "reduce motion" flag used to make them render
/// the child directly. Removing that flag exposed it: on a device where the
/// frames stall, the app presents as a black screen with no error anywhere.
void main() {
  testWidgets('ScreenTransition settles visible even without ticking frames', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ScreenTransition(
          isForward: true,
          child: const SizedBox(key: ValueKey<String>('page')),
        ),
      ),
    );
    await tester.pump();

    // Advance only enough time to prove the content has not yet settled by
    // its own animation, then far enough that the safety net must have won.
    // Either way the page has to end up fully visible.
    await tester.pump(const Duration(milliseconds: 10));
    final early = tester.widget<Opacity>(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('page')),
        matching: find.byType(Opacity),
      ),
    );
    expect(early.opacity, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 900));
    final settled = tester.widget<Opacity>(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('page')),
        matching: find.byType(Opacity),
      ),
    );
    expect(settled.opacity, 1.0);
  });

  testWidgets('WipeTransition always retracts its opaque panel', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WipeTransition(
          visible: true,
          child: const SizedBox(key: ValueKey<String>('page')),
        ),
      ),
    );
    await tester.pump();

    // The wipe is an opaque black panel whose widthFactor starts at 1 (fully
    // covering). After the safety window it must not cover the app.
    await tester.pump(const Duration(milliseconds: 900));

    final boxes = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox));
    expect(boxes, isNotEmpty);
    for (final box in boxes) {
      expect(box.widthFactor, lessThanOrEqualTo(0.0));
    }

    expect(find.byKey(const ValueKey<String>('page')), findsOneWidget);
  });

  testWidgets('StaggeredEnter settles visible', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StaggeredEnter(
          index: 3,
          child: const SizedBox(key: ValueKey<String>('child')),
        ),
      ),
    );
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 1500));
    final opacity = tester.widget<Opacity>(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('child')),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, 1.0);
  });
}