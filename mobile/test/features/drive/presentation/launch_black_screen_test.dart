// Reproduces the production launch path with the real app root widget
// (SimRacingApp, which is what main() runs) and measures whether the UI is
// actually visible, rather than just present in the tree.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/app.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

void main() {
  testWidgets('production launch renders visible content', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const SimRacingApp());
    await tester.pump();

    // Finish the splash, screen, and pairing enter animations.
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    final renderObject = tester.renderObject<RenderBox>(
      find.byType(MaterialApp),
    );
    expect(renderObject.size.width, greaterThan(0));
    expect(renderObject.size.height, greaterThan(0));

    // Pairing is the first interactive screen. Game selection intentionally
    // waits until a bridge connection succeeds.
    final pairing = find.textContaining('Link your PC');
    expect(pairing, findsOneWidget, reason: 'pairing hub not rendered');
    expect(find.text('Choose your game'), findsNothing);
    final pairingRect = tester.getRect(pairing);
    expect(pairingRect.width, greaterThan(0));
    expect(pairingRect.height, greaterThan(0));

    final opacities = tester.widgetList<Opacity>(
      find.ancestor(of: pairing, matching: find.byType(Opacity)),
    );
    for (final opacity in opacities) {
      expect(
        opacity.opacity,
        greaterThan(0),
        reason: 'an Opacity ancestor of the pairing hub is fully transparent',
      );
    }

    // The WipeTransition panel must not cover the pairing screen.
    final wipePanel = find.byWidgetPredicate(
      (w) => w is Container && w.color == DrivePalette.amoledBlack,
    );
    if (wipePanel.evaluate().isNotEmpty) {
      final wipeRect = tester.getRect(wipePanel);
      expect(
        wipeRect.width,
        lessThanOrEqualTo(1.0),
        reason: 'the WipeTransition panel still covers the screen',
      );
    }
  });
}
