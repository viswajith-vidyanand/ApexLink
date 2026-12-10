// Reproduces the production launch path with the real app root widget
// (SimRacingApp, which is what main() runs) and measures whether the UI is
// actually visible, rather than just present in the tree.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/app.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

void main() {
  testWidgets('production launch renders visible content', (tester) async {
    // Set a phone-sized surface, matching the Android target.
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const SimRacingApp());
    await tester.pump();

    // Let every enter animation (wipe, screen, stagger, laser) finish. A
    // frames loop rather than one big pump: the state load rebuilds the tree
    // part-way through, so some animations start later than the first frame.
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    // 1. The app root must have laid out to a non-zero size. A black screen
    //    with no content is the signature of a subtree that laid out to zero
    //    or painted at opacity 0.
    final renderObject = tester.renderObject<RenderBox>(
      find.byType(MaterialApp),
    );
    expect(
      renderObject.size.width,
      greaterThan(0),
      reason: 'app laid out to zero width',
    );
    expect(
      renderObject.size.height,
      greaterThan(0),
      reason: 'app laid out to zero height',
    );

    // 2. The pairing hub must be on screen and occupy real space.
    final pairing = find.textContaining('Link your PC');
    expect(pairing, findsOneWidget, reason: 'pairing hub not rendered');
    final pairingRect = tester.getRect(pairing);
    expect(pairingRect.width, greaterThan(0));
    expect(pairingRect.height, greaterThan(0));

    // 3. Opacity of every widget in the path to that text must not be 0.
    //    ScreenTransition and StaggeredEnter both render Opacity(t) starting
    //    from 0; WipeTransition covers the screen with an opaque panel at
    //    widthFactor 1. Any of those left unanimated = invisible app.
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

    // 4. The wipe panel must not still cover the screen. It is the only
    //    amoledBlack Container in the app, so match on that rather than on
    //    the subtree: WipeTransition wraps the whole app, which makes any
    //    descendant finder match unrelated layout widgets too.
    final wipePanel = find.byWidgetPredicate(
      (w) => w is Container && w.color == DrivePalette.amoledBlack,
    );
    expect(wipePanel, findsOneWidget,
        reason: 'wipe panel not found (it may have been removed)');
    final wipeRect = tester.getRect(wipePanel);
    // ignore: avoid_print
    print('DIAGNOSTIC: wipe panel rect = $wipeRect');
    expect(
      wipeRect.width,
      lessThanOrEqualTo(1.0),
      reason: 'the WipeTransition panel still covers the screen',
    );
  });
}