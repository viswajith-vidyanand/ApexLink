import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// A wipe overlay that sweeps across the screen during route transitions.
/// Matches the JS `apx-wipe` behavior: scaleX from right (enter) or left (exit).
class WipeTransition extends StatefulWidget {
  const WipeTransition({
    required this.child,
    required this.visible,
    this.duration = const Duration(milliseconds: 440),
    this.direction = WipeDirection.rightToLeft,
    super.key,
  });

  final Widget child;
  final bool visible;
  final Duration duration;
  final WipeDirection direction;

  @override
  State<WipeTransition> createState() => _WipeTransitionState();
}

enum WipeDirection { leftToRight, rightToLeft }

class _WipeTransitionState extends State<WipeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    if (widget.visible) _controller.forward();
  }

  @override
  void didUpdateWidget(WipeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      if (widget.visible) {
        _controller.forward(from: 0);
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        final scaleX = widget.direction == WipeDirection.rightToLeft ? 1 - t : t;
        final origin = widget.direction == WipeDirection.rightToLeft
            ? Alignment.centerRight
            : Alignment.centerLeft;

        return Stack(
          children: [
            widget.child,
            IgnorePointer(
              child: Align(
                alignment: origin,
                child: FractionallySizedBox(
                  widthFactor: scaleX,
                  heightFactor: 1,
                  child: Container(color: DrivePalette.amoledBlack),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Direction-aware screen enter/exit with slide, scale, and staggered children.
/// Matches JS `enter()`: 420ms, 28px slide, scale 0.985, wipe, staggered children.
class ScreenTransition extends StatefulWidget {
  const ScreenTransition({
    required this.child,
    required this.isForward,
    this.duration = const Duration(milliseconds: 420),
    this.slideDistance = 28,
    this.scaleBegin = 0.985,
    this.staggerDelay = const Duration(milliseconds: 80),
    this.staggerStep = const Duration(milliseconds: 60),
    super.key,
  });

  final Widget child;
  final bool isForward;
  final Duration duration;
  final double slideDistance;
  final double scaleBegin;
  final Duration staggerDelay;
  final Duration staggerStep;

  @override
  State<ScreenTransition> createState() => _ScreenTransitionState();
}

class _ScreenTransitionState extends State<ScreenTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(ScreenTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isForward != oldWidget.isForward) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.springOut.transform(_controller.value);
        final slide = widget.slideDistance * (widget.isForward ? 1 - t : t);
        final scale = widget.scaleBegin + (1 - widget.scaleBegin) * t;

        return Transform.translate(
          offset: Offset(slide, 0),
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: t,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

/// Staggered list item enter animation for screen children.
/// Usage: wrap each child in `StaggeredEnter(index: i, delay: 80ms, step: 60ms)`.
class StaggeredEnter extends StatefulWidget {
  const StaggeredEnter({
    required this.child,
    required this.index,
    this.baseDelay = const Duration(milliseconds: 80),
    this.stepDelay = const Duration(milliseconds: 60),
    this.duration = const Duration(milliseconds: 380),
    this.slideDistance = 12,
    super.key,
  });

  final Widget child;
  final int index;
  final Duration baseDelay;
  final Duration stepDelay;
  final Duration duration;
  final double slideDistance;

  @override
  State<StaggeredEnter> createState() => _StaggeredEnterState();
}

class _StaggeredEnterState extends State<StaggeredEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    final delayMs =
        widget.baseDelay.inMilliseconds + widget.index * widget.stepDelay.inMilliseconds;
    _delayTimer = Timer(Duration(milliseconds: delayMs), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.easeOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, widget.slideDistance * (1 - t)),
          child: Opacity(opacity: t, child: widget.child),
        );
      },
    );
  }
}

/// Number count-up animation with cubic ease-out.
/// Matches JS: 450ms, `1 - (1 - k)^3` easing.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    required this.value,
    this.duration = const Duration(milliseconds: 450),
    this.style,
    this.formatter,
    super.key,
  });

  final num value;
  final Duration duration;
  final TextStyle? style;
  final String Function(num)? formatter;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late num _currentValue = widget.value;
  num? _previousValue;

  @override
  void didUpdateWidget(AnimatedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _previousValue = _currentValue;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced || _previousValue == null) {
      final display = widget.formatter?.call(widget.value) ?? widget.value.toString();
      return Text(display, style: widget.style);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final k = _controller.value;
        // Cubic ease-out: 1 - (1 - k)^3
        final eased = 1 - math.pow(1 - k, 3);
        final interpolated = _previousValue! + (widget.value - _previousValue!) * eased;
        _currentValue = interpolated;
        final display = widget.formatter?.call(interpolated) ?? interpolated.round().toString();
        return Text(display, style: widget.style);
      },
    );
  }
}

/// Text cross-fade on content change.
/// Matches JS: 260ms fade + 8px vertical slide.
class AnimatedTextCrossFade extends StatefulWidget {
  const AnimatedTextCrossFade({
    required this.text,
    this.duration = const Duration(milliseconds: 260),
    this.style,
    this.slideDistance = 8,
    this.overflow,
    this.textAlign,
    super.key,
  });

  final String text;
  final Duration duration;
  final TextStyle? style;
  final double slideDistance;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<AnimatedTextCrossFade> createState() => _AnimatedTextCrossFadeState();
}

class _AnimatedTextCrossFadeState extends State<AnimatedTextCrossFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  String _currentText = '';

  @override
  void initState() {
    super.initState();
    _currentText = widget.text;
    _controller.value = 1;
  }

  @override
  void didUpdateWidget(AnimatedTextCrossFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) {
      _controller.forward(from: 0);
      _currentText = widget.text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) {
      return Text(
        widget.text,
        style: widget.style,
        overflow: widget.overflow,
        textAlign: widget.textAlign,
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.easeOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, widget.slideDistance * (1 - t)),
          child: Opacity(
            opacity: t,
            child: Text(
              _currentText,
              style: widget.style,
              overflow: widget.overflow,
              textAlign: widget.textAlign,
            ),
          ),
        );
      },
    );
  }
}

/// Icon pop-in with spring overshoot and counter-rotation.
/// Matches JS: 340ms spring, scale 0.3→1, rotate -90deg→0.
class AnimatedIconPop extends StatefulWidget {
  const AnimatedIconPop({
    required this.icon,
    required this.color,
    required this.size,
    this.duration = const Duration(milliseconds: 340),
    this.keyTrigger,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;
  final Duration duration;
  final Object? keyTrigger;

  @override
  State<AnimatedIconPop> createState() => _AnimatedIconPopState();
}

class _AnimatedIconPopState extends State<AnimatedIconPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(AnimatedIconPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.keyTrigger != oldWidget.keyTrigger || widget.icon != oldWidget.icon) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) {
      return Icon(widget.icon, color: widget.color, size: widget.size);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.elasticOut.transform(_controller.value);
        final scale = 0.3 + 0.7 * t;
        final rotate = -0.25 * (1 - t); // -90deg to 0 in turns
        return Transform.rotate(
          angle: rotate * 2 * math.pi,
          child: Transform.scale(
            scale: scale,
            child: Opacity(opacity: t, child: Icon(widget.icon, color: widget.color, size: widget.size)),
          ),
        );
      },
    );
  }
}

/// Value pop animation for numeric displays (e.g., slider value labels).
/// Matches JS: 200ms, scale 1→1.25→1 at 35% offset.
class AnimatedValuePop extends StatefulWidget {
  const AnimatedValuePop({
    required this.child,
    required this.trigger,
    this.duration = const Duration(milliseconds: 200),
    super.key,
  });

  final Widget child;
  final Object trigger;
  final Duration duration;

  @override
  State<AnimatedValuePop> createState() => _AnimatedValuePopState();
}

class _AnimatedValuePopState extends State<AnimatedValuePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(AnimatedValuePop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Scale: 1 → 1.25 at 35% → 1
        double scale;
        if (_controller.value < 0.35) {
          scale = 1 + 0.25 * (_controller.value / 0.35);
        } else {
          scale = 1.25 - 0.25 * ((_controller.value - 0.35) / 0.65);
        }
        return Transform.scale(scale: scale, child: widget.child);
      },
    );
  }
}

/// Enhanced press feedback with ripple ring.
/// Matches JS: 480ms composite box-shadow ring expanding to 9-14px.
class PressRipple extends StatefulWidget {
  const PressRipple({
    required this.child,
    this.rippleColor,
    this.duration = const Duration(milliseconds: 480),
    this.maxRadius = 14,
    super.key,
  });

  final Widget child;
  final Color? rippleColor;
  final Duration duration;
  final double maxRadius;

  @override
  State<PressRipple> createState() => _PressRippleState();
}

class _PressRippleState extends State<PressRipple> with TickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  void _handlePointerDown(PointerDownEvent _) {
    if (!_pressed && mounted) {
      setState(() => _pressed = true);
      _controller.forward(from: 0);
    }
  }

  void _handlePointerUp(PointerUpEvent _) {
    if (_pressed && mounted) {
      setState(() => _pressed = false);
    }
  }

  void _handlePointerCancel(PointerCancelEvent _) {
    if (_pressed && mounted) {
      setState(() => _pressed = false);
    }
  }

  @override
  void dispose() {
    _controller.stop();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return Listener(
      onPointerDown: _handlePointerDown,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      behavior: HitTestBehavior.deferToChild,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (!_pressed && _controller.value == 0) return widget.child;
          final t = _controller.value;
          final radius = widget.maxRadius * t;
          final opacity = 1 - t;
          final color = (widget.rippleColor ?? Theme.of(context).colorScheme.primary)
              .withValues(alpha: 0.4 * opacity);
          return Stack(
            children: [
              widget.child,
              if (_pressed || t > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: color,
                            blurRadius: radius,
                            spreadRadius: radius * 0.3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Chevron nudge animation for shift buttons.
/// Matches JS: 300ms, translate Y ±7px at 40% offset.
class ChevronNudge extends StatefulWidget {
  const ChevronNudge({
    required this.child,
    required this.direction, // -1 for up, +1 for down
    this.trigger,
    this.duration = const Duration(milliseconds: 300),
    this.distance = 7,
    super.key,
  });

  final Widget child;
  final int direction; // -1 = up, +1 = down
  final Object? trigger;
  final Duration duration;
  final double distance;

  @override
  State<ChevronNudge> createState() => _ChevronNudgeState();
}

class _ChevronNudgeState extends State<ChevronNudge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(ChevronNudge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        double translateY = 0;
        if (_controller.value < 0.4) {
          translateY = widget.distance * widget.direction * (_controller.value / 0.4);
        } else {
          translateY = widget.distance * widget.direction *
              (1 - (_controller.value - 0.4) / 0.6);
        }
        return Transform.translate(
          offset: Offset(0, translateY),
          child: widget.child,
        );
      },
    );
  }
}

/// Checkbox/toggle pop animation.
/// Matches JS: 320ms, scale 1→0.78→1.2→1 at offsets 0.3/0.65.
class TogglePop extends StatefulWidget {
  const TogglePop({
    required this.child,
    required this.value,
    this.duration = const Duration(milliseconds: 320),
    super.key,
  });

  final Widget child;
  final bool value;
  final Duration duration;

  @override
  State<TogglePop> createState() => _TogglePopState();
}

class _TogglePopState extends State<TogglePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didUpdateWidget(TogglePop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        double scale;
        final t = _controller.value;
        if (t < 0.3) {
          scale = 1 - 0.22 * (t / 0.3); // 1 → 0.78
        } else if (t < 0.65) {
          scale = 0.78 + 0.42 * ((t - 0.3) / 0.35); // 0.78 → 1.2
        } else {
          scale = 1.2 - 0.2 * ((t - 0.65) / 0.35); // 1.2 → 1
        }
        return Transform.scale(scale: scale, child: widget.child);
      },
    );
  }
}

/// RPM LED self-test sweep on screen enter.
/// Matches JS: 420ms per LED, delayed 500ms + 24ms * index, brightness 1→2.6→1, scale Y 1→1.5.
class RpmLedSweep extends StatefulWidget {
  const RpmLedSweep({
    required this.children,
    this.duration = const Duration(milliseconds: 420),
    this.baseDelay = const Duration(milliseconds: 500),
    this.stepDelay = const Duration(milliseconds: 24),
    super.key,
  });

  final List<Widget> children;
  final Duration duration;
  final Duration baseDelay;
  final Duration stepDelay;

  @override
  State<RpmLedSweep> createState() => _RpmLedSweepState();
}

class _RpmLedSweepState extends State<RpmLedSweep>
    with TickerProviderStateMixin {
  late final List<AnimationController> _controllers = List.generate(
    widget.children.length,
    (i) => AnimationController(
      vsync: this,
      duration: widget.duration,
    ),
  );

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _controllers.length; i++) {
      final delay = widget.baseDelay + widget.stepDelay * i;
      Future.delayed(delay, () {
        if (mounted) _controllers[i].forward();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) return Row(children: widget.children);

    return Row(
      children: List.generate(widget.children.length, (i) {
        return AnimatedBuilder(
          animation: _controllers[i],
          builder: (context, _) {
            final t = _controllers[i].value;
            double brightness = 1;
            double scaleY = 1;
            if (t < 0.4) {
              final p = t / 0.4;
              brightness = 1 + 1.6 * p;
              scaleY = 1 + 0.5 * p;
            } else {
              final p = (t - 0.4) / 0.6;
              brightness = 2.6 - 1.6 * p;
              scaleY = 1.5 - 0.5 * p;
            }
            return Transform.scale(
              scaleY: scaleY,
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  Colors.white.withValues(alpha: brightness > 1 ? 1 : brightness),
                  BlendMode.modulate,
                ),
                child: widget.children[i],
              ),
            );
          },
        );
      }),
    );
  }
}