import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/steering_panel.dart';

final class _SteeringHarness extends StatefulWidget {
  const _SteeringHarness({
    required this.mode,
    required this.values,
    this.enabled = true,
  });

  final SteeringMode mode;
  final List<double> values;
  final bool enabled;

  @override
  State<_SteeringHarness> createState() => _SteeringHarnessState();
}

final class _SteeringHarnessState extends State<_SteeringHarness> {
  double _steering = 0;

  void _onChanged(double value) {
    widget.values.add(value);
    setState(() => _steering = value);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 340,
        height: 280,
        child: SteeringPanel(
          mode: widget.mode,
          steering: _steering,
          onSteeringChanged: _onChanged,
          enabled: widget.enabled,
        ),
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required SteeringMode mode,
  required List<double> values,
  bool enabled = true,
  bool disableAnimations = false,
}) async {
  // Motion is app-owned (DriveMotion.motionEnabled), so a device
  // "reduce motion" flag no longer stops it. Set the app flag directly and
  // restore it afterwards, so this test file does not leak state into
  // others in the suite.
  DriveMotion.motionEnabled = !disableAnimations;
  addTearDown(() => DriveMotion.motionEnabled = true);
  await tester.pumpWidget(
    MaterialApp(
      home: _SteeringHarness(
        mode: mode,
        values: values,
        enabled: enabled,
      ),
    ),
  );
  await tester.pump();
}

int _displayedDegrees(WidgetTester tester) {
  final texts = tester
      .widgetList<Text>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data != null &&
              RegExp(r'^-?\d+°$').hasMatch(widget.data!),
        ),
      )
      .map((text) => text.data!)
      .toList();
  expect(texts, hasLength(1));
  return int.parse(texts.single.replaceAll('°', ''));
}

/// Point on the wheel rim at [degrees] clockwise from top (0 = top).
Offset _rimPoint(Offset center, double radius, double degrees) {
  final rad = degrees * math.pi / 180;
  return center + Offset(math.sin(rad) * radius, -math.cos(rad) * radius);
}

void main() {
  testWidgets('touch wheel display maps 1:1 while dragging', (tester) async {
    final values = <double>[];
    await _pump(tester, mode: SteeringMode.wheel, values: values);

    final wheel = find.byKey(const ValueKey<String>('touch-wheel'));
    final size = tester.getSize(wheel);
    final center = tester.getCenter(wheel);
    final rimRadius = size.height * 0.4;
    final gesture = await tester.startGesture(_rimPoint(center, rimRadius, 0));
    await gesture.moveTo(_rimPoint(center, rimRadius, 45));
    await tester.pump();

    expect(values.last, closeTo(0.5, 0.001));
    expect(_displayedDegrees(tester), 45);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'touch wheel settles to center over a short spring on release and retargets on a new drag',
    (tester) async {
      final values = <double>[];
      await _pump(tester, mode: SteeringMode.wheel, values: values);

      final wheel = find.byKey(const ValueKey<String>('touch-wheel'));
      final size = tester.getSize(wheel);
      final center = tester.getCenter(wheel);
      final rimRadius = size.height * 0.4;
      final gesture = await tester.startGesture(
        _rimPoint(center, rimRadius, 0),
      );
      await gesture.moveTo(_rimPoint(center, rimRadius, 45));
      await tester.pump();
      expect(_displayedDegrees(tester), 45);

      await gesture.up();
      await tester.pump();
      expect(_displayedDegrees(tester), 45);

      await tester.pump(const Duration(milliseconds: 90));
      final midway = _displayedDegrees(tester);
      expect(midway, greaterThan(0));
      expect(midway, lessThan(45));

      // A new drag interrupts (retargets) the settle animation and rotates
      // relative to the new grab point.
      final retarget = await tester.startGesture(
        _rimPoint(center, rimRadius, 0),
      );
      await retarget.moveTo(_rimPoint(center, rimRadius, 72));
      await tester.pump();
      expect(values.last, closeTo(0.8, 0.001));
      expect(_displayedDegrees(tester), 72);
      await retarget.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(_displayedDegrees(tester), 0);
    },
  );

  testWidgets('touch wheel settle is immediate with reduced motion', (
    tester,
  ) async {
    final values = <double>[];
    await _pump(
      tester,
      mode: SteeringMode.wheel,
      values: values,
      disableAnimations: true,
    );

    final wheel = find.byKey(const ValueKey<String>('touch-wheel'));
    final size = tester.getSize(wheel);
    final center = tester.getCenter(wheel);
    final rimRadius = size.height * 0.4;
    final gesture = await tester.startGesture(_rimPoint(center, rimRadius, 0));
    await gesture.moveTo(_rimPoint(center, rimRadius, 45));
    await tester.pump();
    expect(_displayedDegrees(tester), 45);

    await gesture.up();
    await tester.pump();
    expect(_displayedDegrees(tester), 0);
  });

  testWidgets(
    'touch wheel exposes slider semantics adjusting steering by 0.1',
    (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      final values = <double>[];
      await _pump(tester, mode: SteeringMode.wheel, values: values);

      final wheel = find.byKey(const ValueKey<String>('touch-wheel'));
      final node = tester.getSemantics(wheel);
      expect(
        node,
        isSemantics(
          label: 'Steering',
          value: '0%',
          isSlider: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );

      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pump();
      expect(values.last, closeTo(0.1, 1e-9));

      final refreshed = tester.getSemantics(wheel);
      refreshed.owner!.performAction(refreshed.id, SemanticsAction.decrease);
      await tester.pump();
      expect(values.last, closeTo(0.0, 1e-9));
      semanticsHandle.dispose();
    },
  );

  testWidgets(
    'touch wheel slider semantics are disabled when controls are disabled',
    (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      final values = <double>[];
      await _pump(
        tester,
        mode: SteeringMode.wheel,
        values: values,
        enabled: false,
      );

      final node = tester.getSemantics(
        find.byKey(const ValueKey<String>('touch-wheel')),
      );
      expect(
        node,
        isSemantics(
          label: 'Steering',
          value: '0%',
          isSlider: true,
          hasIncreaseAction: false,
          hasDecreaseAction: false,
        ),
      );
      semanticsHandle.dispose();
    },
  );

  testWidgets(
    'touch wheel center has no % overlay and fills generous wheel diameter',
    (tester) async {
      final values = <double>[];
      await _pump(tester, mode: SteeringMode.wheel, values: values);

      expect(
        find.byKey(const ValueKey<String>('steer-label-pill')),
        findsNothing,
      );
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('STEER'), findsNothing);
      expect(find.text('0°'), findsOneWidget);

      final graphic = find.byKey(const ValueKey<String>('wheel-graphic'));
      final size = tester.getSize(graphic);
      expect(size.width, greaterThanOrEqualTo(180));
      expect(size.height, greaterThanOrEqualTo(180));
    },
  );

  testWidgets(
    'button steering pads fill the panel with large arrows and low labels',
    (tester) async {
      final values = <double>[];
      await _pump(tester, mode: SteeringMode.buttons, values: values);

      final leftButton = find.byKey(
        const ValueKey<String>('left-steer-button'),
      );
      final leftSize = tester.getSize(leftButton);
      expect(leftSize.height, greaterThanOrEqualTo(160));

      final leftIcon = tester.widget<Icon>(
        find.descendant(
          of: leftButton,
          matching: find.byIcon(Icons.arrow_back),
        ),
      );
      expect(leftIcon.size, greaterThanOrEqualTo(32));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('right-steer-button')),
          matching: find.byIcon(Icons.arrow_forward),
        ),
        findsOneWidget,
      );

      final buttonRect = tester.getRect(leftButton);
      final labelRect = tester.getRect(find.text('HOLD LEFT'));
      expect(labelRect.top, greaterThan(buttonRect.center.dy));
      expect(buttonRect.bottom - labelRect.bottom, lessThanOrEqualTo(20));
    },
  );

  testWidgets(
    'pressed button pad uses flat elevated fill, 1.5px border and 0.97 scale',
    (tester) async {
      final values = <double>[];
      await _pump(tester, mode: SteeringMode.buttons, values: values);

      final rightButton = find.byKey(
        const ValueKey<String>('right-steer-button'),
      );

      BoxDecoration decorationOf(Finder button) {
        final container = tester.widget<AnimatedContainer>(
          find.descendant(of: button, matching: find.byType(AnimatedContainer)),
        );
        return container.decoration! as BoxDecoration;
      }

      final resting = decorationOf(rightButton);
      expect((resting.border! as Border).top.width, 1.5);
      expect(resting.gradient, isNull);

      final gesture = await tester.startGesture(tester.getCenter(rightButton));
      await tester.pump();

      final scale = tester.widget<AnimatedScale>(
        find.descendant(of: rightButton, matching: find.byType(AnimatedScale)),
      );
      expect(scale.scale, 0.97);

      final pressed = decorationOf(rightButton);
      expect((pressed.border! as Border).top.width, 1.5);
      expect(pressed.gradient, isNull);

      await gesture.up();
      await tester.pump();
    },
  );

  testWidgets('wheel step buttons nudge steering by 15 degrees and recenter', (
    tester,
  ) async {
    final values = <double>[];
    await _pump(tester, mode: SteeringMode.wheel, values: values);

    await tester.tap(find.byKey(const ValueKey<String>('steer-right-step')));
    await tester.pump();
    expect(values.last, closeTo(15 / 90, 0.001));

    await tester.tap(find.byKey(const ValueKey<String>('steer-right-step')));
    await tester.pump();
    expect(values.last, closeTo(30 / 90, 0.001));

    await tester.tap(find.byKey(const ValueKey<String>('steer-left-step')));
    await tester.pump();
    expect(values.last, closeTo(15 / 90, 0.001));

    await tester.tap(find.byKey(const ValueKey<String>('steer-recenter')));
    await tester.pump();
    expect(values.last, 0);
  });
}