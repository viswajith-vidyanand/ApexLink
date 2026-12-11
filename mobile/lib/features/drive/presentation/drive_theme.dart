import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

abstract final class DrivePalette {
  // AMOLED Motorsport shared palette tokens (synced 1:1 with Windows Bridge).
  // Canonical Stitch values: pure-black grounds, warm neutral surfaces,
  // signal-green throttle, signal-red brake, and amber caution.
  static const amoledBlack = Color(0xFF000000);
  static const surfaceLowest = Color(0xFF000000);
  static const surface = Color(0xFF050505);
  static const surfaceLow = Color(0xFF0C0B0C);
  static const surfaceContainer = Color(0xFF121011);
  static const surfaceHigh = Color(0xFF1A1718);
  static const surfaceHighest = Color(0xFF242022);
  static const outlineVariant = Color(0xFF2B2628);
  static const outline = Color(0xFF8C8284);
  static const onSurface = Color(0xFFF3EFEF);
  static const onSurfaceVariant = Color(0xFFA89F9F);

  static const accentAmber = Color(0xFFFFB800);
  static const amberContainer = Color(0xFF2E2000);
  static const onAmberContainer = Color(0xFFFFDEA8);
  static const brakeRed = Color(0xFFFF3B4E);
  static const brakeRedBright = Color(0xFFFF525C);
  static const brakeContainer = Color(0xFF3D0A10);
  static const onBrakeContainer = Color(0xFFFFDAD8);
  static const throttleGreen = Color(0xFF1CE88A);
  static const throttleBright = Color(0xFF44FD9D);
  static const throttleContainer = Color(0xFF052E1A);
  static const onThrottle = Color(0xFF00391D);
  static const onThrottleContainer = Color(0xFF9CFFC6);

  // Legacy token names retained for existing widgets/call sites. `racingBlue`
  // now resolves to the redesign's throttle green; `racingCrimson` resolves to
  // the redesign's brake red.
  static const carbon = amoledBlack;
  static const pitSlate = surfaceLow;
  static const pitContainer = surfaceContainer;
  static const pitElevated = surfaceHigh;
  static const trackWell = surfaceLowest;
  static const gunmetal = outlineVariant;
  static const racingBlue = throttleGreen;
  static const racingBlueDeep = throttleContainer;
  static const pitWhite = onSurface;
  static const slateMuted = onSurfaceVariant;
  static const cautionAmber = accentAmber;
  static const racingCrimson = brakeRed;
  static const racingCrimsonDeep = brakeContainer;

  // Semantic aliases kept consistent across screens and sheets
  static const asphalt = carbon;
  static const asphaltRaised = pitSlate;
  static const asphaltSunken = trackWell;
  static const hairline = gunmetal;
  static const route = throttleGreen;
  static const ink = onSurface;
  static const mutedInk = onSurfaceVariant;
  static const amber = accentAmber;
  static const critical = brakeRed;
}

abstract final class DriveMotion {
  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeIn = Curves.easeInCubic;
  static const Curve springOut = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve elasticOut = Cubic(0.34, 1.56, 0.64, 1.0);

  // Design-system surface tokens: enter 200ms cubic(0.2,0,0,1), exit 140ms
  // cubic(0.3,0,1,1); pageFadeOut 240ms cubic(0.4,0,1,1).
  static const Curve surfaceEnter = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve surfaceExit = Cubic(0.3, 0.0, 1.0, 1.0);
  static const Curve pageExit = Cubic(0.4, 0.0, 1.0, 1.0);

  /// App-owned master switch for the motion system.
  ///
  /// Motion here is core product feedback (slider springs, tab morphs, HUD
  /// gear pops), not decoration, so an OS-level "remove animations" /
  /// "reduce motion" setting must never silently collapse every transition
  /// into a no-op. Motion stays ON by default; the user can opt out through
  /// Settings -> Motion rather than having a device setting decide for them.
  static bool motionEnabled = true;

  /// True when the motion system should render static end-states.
  static bool reducedMotion(BuildContext context) => !motionEnabled;

  static Duration duration(BuildContext context, int milliseconds) {
    if (reducedMotion(context)) {
      return Duration.zero;
    }
    return Duration(milliseconds: milliseconds);
  }
}

/// Shared 3-state headlight cycle synchronized between the dashboard pill
/// and the footer action deck lights key.
enum BeamLightMode {
  high('HIGH'),
  low('LOW'),
  off('OFF');

  const BeamLightMode(this.label);
  final String label;

  /// Cycle order matches the in-game headlight toggle: off -> dipped -> high.
  BeamLightMode next() => switch (this) {
    BeamLightMode.high => BeamLightMode.off,
    BeamLightMode.low => BeamLightMode.high,
    BeamLightMode.off => BeamLightMode.low,
  };
}

/// Morphs cleanly between icons with scale overshoot + counter-rotation
/// matching the Stitch AMOLED `.icon-morph-in` / `.icon-morph-out` curves.
final class ElasticMorphIcon extends StatelessWidget {
  const ElasticMorphIcon({
    required this.icon,
    required this.color,
    required this.size,
    this.morphKey,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;
  final Object? morphKey;

  @override
  Widget build(BuildContext context) {
    final duration = DriveMotion.duration(context, 240);
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: DriveMotion.duration(context, 120),
      switchInCurve: DriveMotion.elasticOut,
      switchOutCurve: DriveMotion.easeIn,
      transitionBuilder: (child, animation) {
        if (duration == Duration.zero) return child;
        return AnimatedBuilder(
          animation: animation,
          builder: (context, inner) {
            final t = animation.value;
            final opacity = t.clamp(0.0, 1.0);
            final scale = 0.4 + 0.6 * t;
            final turns = -0.125 * (1.0 - t);
            return Opacity(
              opacity: opacity,
              child: Transform.rotate(
                angle: turns * 2 * math.pi,
                child: Transform.scale(scale: scale, child: inner),
              ),
            );
          },
          child: child,
        );
      },
      child: Icon(
        icon,
        key: ValueKey<Object>(morphKey ?? icon),
        color: color,
        size: size,
      ),
    );
  }
}

/// Fluid expand-and-fade route for full-screen sheets and scanners, anchored
/// toward the trigger button so transitions feel continuous rather than snapped.
PageRoute<T> buildFluidPageRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment expandFrom = Alignment.center,
}) {
  final reducedMotion = DriveMotion.reducedMotion(context);
  return PageRouteBuilder<T>(
    opaque: false,
    barrierColor: const Color(0xB8000000),
    transitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 280),
    reverseTransitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 240),
    pageBuilder: (routeContext, _, _) => builder(routeContext),
    transitionsBuilder: (routeContext, animation, _, child) {
      if (reducedMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: DriveMotion.springOut,
        reverseCurve: DriveMotion.pageExit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            alignment: expandFrom,
            scale: Tween<double>(begin: 0.985, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

/// Shared segmented control with a luminous capsule pill that glides smoothly
/// between options when switching steering modes or connection tabs.
final class SlidingPillRail extends StatelessWidget {
  const SlidingPillRail({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.semanticLabels,
    this.height = 40,
    this.width,
    this.fontSize = 10,
    this.letterSpacing = 0.6,
    this.locked = false,
    this.trackColor,
    super.key,
  });

  final List<String> labels;
  final List<String>? semanticLabels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final double height;
  final double? width;
  final double fontSize;
  final double letterSpacing;
  final bool locked;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final count = labels.length;
    final clampedIndex = count > 0 ? selectedIndex.clamp(0, count - 1) : 0;
    final xAlign = count > 1 ? -1.0 + (2.0 * clampedIndex) / (count - 1) : 0.0;
    final rail = Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor ?? DrivePalette.trackWell,
        border: Border.all(
          color: locked
              ? DrivePalette.gunmetal.withValues(alpha: 0.7)
              : DrivePalette.gunmetal,
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Stack(
        children: <Widget>[
          if (count > 0)
            AnimatedAlign(
              alignment: Alignment(xAlign, 0),
              duration: DriveMotion.duration(context, 280),
              curve: DriveMotion.springOut,
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: AnimatedContainer(
                  duration: DriveMotion.duration(context, 220),
                  curve: DriveMotion.springOut,
                  decoration: BoxDecoration(
                    color: DrivePalette.pitWhite,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: DrivePalette.pitWhite.withValues(alpha: 0.24),
                        blurRadius: 10,
                        spreadRadius: 0.5,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            children: <Widget>[
              for (var i = 0; i < count; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == clampedIndex,
                    label: semanticLabels != null && i < semanticLabels!.length
                        ? semanticLabels![i]
                        : labels[i],
                    child: InkWell(
                      onTap: () => onSelected(i),
                      borderRadius: BorderRadius.circular(999),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: DriveMotion.duration(context, 180),
                            curve: DriveMotion.easeOut,
                            style: DefaultTextStyle.of(context).style.copyWith(
                              color: i == clampedIndex
                                  ? DrivePalette.carbon
                                  : locked
                                  ? DrivePalette.slateMuted.withValues(
                                      alpha: 0.6,
                                    )
                                  : DrivePalette.slateMuted,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w900,
                              letterSpacing: letterSpacing,
                            ),
                            child: Text(labels[i], maxLines: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return rail;
  }
}

/// Reusable panel switcher matching the mock panel-enter: incoming panel
/// fades/slides/scales in over 260ms (hub) or 280ms (settings) while the
/// outgoing panel is hidden instantly.
final class SlidingFadeSwitcher extends StatelessWidget {
  const SlidingFadeSwitcher({
    required this.switchKey,
    required this.child,
    this.durationMs = 260,
    super.key,
  });

  final Object switchKey;
  final Widget child;
  final int durationMs;

  @override
  Widget build(BuildContext context) {
    final duration = DriveMotion.duration(context, durationMs);
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: DriveMotion.duration(context, 1),
      switchInCurve: DriveMotion.springOut,
      switchOutCurve: DriveMotion.easeOut,
      transitionBuilder: (tabChild, animation) {
        if (duration == Duration.zero) return tabChild;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(animation),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1.0).animate(animation),
              child: tabChild,
            ),
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey<Object>(switchKey), child: child),
    );
  }
}

/// Physical press feedback: scales to 0.95 on pointer-down over 120ms
/// (mock `active:scale-95`) and springs back on release. Wrap any
/// custom-tappable button content with this.
final class PressScale extends StatefulWidget {
  const PressScale({
    required this.child,
    this.scale = 0.95,
    this.durationMs = 120,
    super.key,
  });

  final Widget child;
  final double scale;
  final int durationMs;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: DriveMotion.duration(context, widget.durationMs),
        curve: DriveMotion.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Settings gear button that spins smoothly on open and winds back on close.
final class SpinningSettingsButton extends StatefulWidget {
  const SpinningSettingsButton({
    required this.onPressed,
    this.tooltip = 'Settings',
    this.muted = false,
    this.size = const Size(44, 44),
    this.iconSize = 19,
    this.backgroundColor,
    this.buttonKey,
    super.key,
  });

  final FutureOr<void> Function() onPressed;
  final String tooltip;
  final bool muted;
  final Size size;
  final double iconSize;
  final Color? backgroundColor;
  final Key? buttonKey;

  @override
  State<SpinningSettingsButton> createState() => _SpinningSettingsButtonState();
}

class _SpinningSettingsButtonState extends State<SpinningSettingsButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  bool _pressing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    final duration = DriveMotion.duration(context, 380);
    _controller.duration = duration;
    if (duration > Duration.zero) {
      unawaited(_controller.forward(from: 0));
    }
    await widget.onPressed();
    if (mounted && duration > Duration.zero && _controller.value > 0) {
      unawaited(_controller.reverse());
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.muted ? DrivePalette.slateMuted : DrivePalette.pitWhite;
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        child: Listener(
          onPointerDown: (_) => setState(() => _pressing = true),
          onPointerUp: (_) => setState(() => _pressing = false),
          onPointerCancel: (_) => setState(() => _pressing = false),
          child: InkWell(
            key: widget.buttonKey,
            onTap: _handleTap,
            borderRadius: BorderRadius.circular(10),
            child: AnimatedScale(
              scale: _pressing ? 0.90 : 1.0,
              duration: DriveMotion.duration(context, 90),
              curve: DriveMotion.easeOut,
              child: Container(
                width: widget.size.width,
                height: widget.size.height,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.backgroundColor ?? DrivePalette.pitElevated,
                  border: Border.all(color: DrivePalette.gunmetal),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = DriveMotion.springOut.transform(
                      _controller.value,
                    );
                    final scale = 1.0 + 0.14 * math.sin(t * math.pi);
                    return Transform.rotate(
                      angle: t * math.pi * 1.5,
                      child: Transform.scale(scale: scale, child: child),
                    );
                  },
                  child: Icon(
                    Icons.settings_outlined,
                    color: fg,
                    size: widget.iconSize,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showMotorsportDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final reducedMotion = DriveMotion.reducedMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xCC000000),
    transitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 200),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, _, child) {
      if (reducedMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: DriveMotion.surfaceEnter,
        reverseCurve: DriveMotion.surfaceExit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

Future<T?> showMidnightDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showMotorsportDialog<T>(context: context, builder: builder);
