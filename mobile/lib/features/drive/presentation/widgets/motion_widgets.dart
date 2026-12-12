import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' as services;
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
    this.transitionKey,
    super.key,
  });

  final Widget child;
  final bool visible;
  final Duration duration;
  final WipeDirection direction;
  final Object? transitionKey;

  @override
  State<WipeTransition> createState() => _WipeTransitionState();
}

enum WipeDirection { leftToRight, rightToLeft }

class _WipeTransitionState extends State<WipeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    if (widget.visible) {
      _controller.forward();
      _armSafetyNet();
    }
  }

  /// The wipe is an OPAQUE full-screen panel at animation start, so if the
  /// frames stall it simply stays covering the entire app - a black screen
  /// with no error reported anywhere. Force the settled state so the wipe is
  /// always guaranteed to retract.
  void _armSafetyNet() {
    _safetyTimer?.cancel();
    _safetyTimer = Timer(
      widget.duration + const Duration(milliseconds: 400),
      () {
        if (mounted && _controller.value < 1) {
          _controller.value = 1;
        }
      },
    );
  }

  @override
  void didUpdateWidget(WipeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      if (widget.visible) {
        _controller.forward(from: 0);
        _armSafetyNet();
      } else {
        _controller.reverse();
      }
    } else if (widget.visible &&
        (widget.transitionKey != oldWidget.transitionKey ||
            widget.direction != oldWidget.direction)) {
      _controller.forward(from: 0);
      _armSafetyNet();
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        // Both directions must retract to nothing at rest. The panel is an
        // opaque full-screen rectangle, so any direction that grows it to
        // widthFactor 1 on settle leaves the app covered in black. Direction
        // only changes which edge the panel shrinks toward.
        final scaleX = (1 - t).clamp(0.0, 1.0);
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
    this.transitionKey,
    super.key,
  });

  final Widget child;
  final bool isForward;
  final Duration duration;
  final double slideDistance;
  final double scaleBegin;
  final Duration staggerDelay;
  final Duration staggerStep;
  final Object? transitionKey;

  @override
  State<ScreenTransition> createState() => _ScreenTransitionState();
}

class _ScreenTransitionState extends State<ScreenTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _armSafetyNet();
  }

  /// The enter animation fades the page in from opacity 0, so if the frames
  /// stall (backgrounded activity, a suspended ticker, a device that stops
  /// animations) the UI would stay invisible and the user sees a black
  /// screen. Force the settled end state on a timer so visibility never
  /// depends on the animation actually running.
  void _armSafetyNet() {
    _safetyTimer?.cancel();
    _safetyTimer = Timer(
      widget.duration + const Duration(milliseconds: 400),
      () {
        if (mounted && _controller.value < 1) {
          _controller.value = 1;
        }
      },
    );
  }

  @override
  void didUpdateWidget(ScreenTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isForward != oldWidget.isForward ||
        widget.transitionKey != oldWidget.transitionKey) {
      _controller.forward(from: 0);
      _armSafetyNet();
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.springOut.transform(_controller.value);
        final slide = widget.slideDistance * (widget.isForward ? 1 - t : -(1 - t));
        final scale = widget.scaleBegin + (1 - widget.scaleBegin) * t;

        return Transform.translate(
          offset: Offset(slide, 0),
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: t.clamp(0.0, 1.0),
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
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _delayTimer;
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    final delayMs =
        widget.baseDelay.inMilliseconds + widget.index * widget.stepDelay.inMilliseconds;
    _delayTimer = Timer(Duration(milliseconds: delayMs), () {
      if (mounted) {
        _controller.forward();
        _armSafetyNet();
      }
    });
    // Armed immediately too: even if the delay timer never fires, the child
    // starts at opacity 0 and must still become visible.
    _armSafetyNet();
  }

  /// Same contract as ScreenTransition: the child fades in from opacity 0, so
  /// a stalled ticker would otherwise leave it permanently invisible - a black
  /// screen with no error anywhere.
  void _armSafetyNet() {
    _safetyTimer?.cancel();
    final total = widget.baseDelay +
        Duration(
          milliseconds:
              widget.index * widget.stepDelay.inMilliseconds,
        ) +
        widget.duration;
    _safetyTimer = Timer(total + const Duration(milliseconds: 400), () {
      if (mounted && _controller.value < 1) {
        _controller.value = 1;
      }
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _safetyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = DriveMotion.easeOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, widget.slideDistance * (1 - t)),
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: widget.child),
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
    animationBehavior: AnimationBehavior.preserve,
  );
  late num _currentValue = widget.value;
  num? _previousValue;

  double _interpolatedValue() {
    if (_previousValue == null) return widget.value.toDouble();
    final k = _controller.value;
    final eased = 1 - math.pow(1 - k, 3);
    return (_previousValue! + (widget.value - _previousValue!) * eased)
        .toDouble();
  }

  @override
  void didUpdateWidget(AnimatedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.value != oldWidget.value) {
      _currentValue = _interpolatedValue();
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
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced || _previousValue == null) {
      final display = widget.formatter?.call(widget.value) ?? widget.value.toString();
      return Text(display, style: widget.style);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final interpolated = _interpolatedValue();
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: Icon(widget.icon, color: widget.color, size: widget.size)),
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
    animationBehavior: AnimationBehavior.preserve,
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
    final reduced = DriveMotion.reducedMotion(context);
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
      animationBehavior: AnimationBehavior.preserve,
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
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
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

/// Spring-based animated slider for HUD elements.
/// Provides fluid, springy value changes with haptic feedback on interaction.
class SpringSlider extends StatefulWidget {
  const SpringSlider({
    required this.value,
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
    this.trackHeight = 4,
    this.thumbRadius = 12,
    this.springDuration = const Duration(milliseconds: 350),
    this.onDragStart,
    this.onDragEnd,
    this.hapticsEnabled = true,
    super.key,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? thumbColor;
  final double trackHeight;
  final double thumbRadius;
  final Duration springDuration;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;
  final bool hapticsEnabled;

  @override
  State<SpringSlider> createState() => _SpringSliderState();
}

class _SpringSliderState extends State<SpringSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _springController = AnimationController(
    vsync: this,
    duration: widget.springDuration,
    animationBehavior: AnimationBehavior.preserve,
  );
  late final CurvedAnimation _springCurve;
  double _dragValue = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _dragValue = widget.value;
    _springCurve = CurvedAnimation(
      parent: _springController,
      curve: DriveMotion.springOut,
    );
  }

  @override
  void didUpdateWidget(SpringSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && widget.value != oldWidget.value) {
      _dragValue = widget.value;
      _springController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _springController.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) {
    _isDragging = true;
    widget.onDragStart?.call();
    if (widget.hapticsEnabled) {
      services.HapticFeedback.selectionClick();
    }
    _springController.forward(from: 0);
  }

  void _onDragUpdate(DragUpdateDetails details, BoxConstraints constraints) {
    final trackWidth = constraints.maxWidth;
    final delta = details.primaryDelta ?? 0;
    final valueChange = (delta / trackWidth) * (widget.max - widget.min);
    setState(() {
      _dragValue = (_dragValue + valueChange).clamp(widget.min, widget.max);
    });
    widget.onChanged(_dragValue);
  }

  void _onDragEnd(DragEndDetails details) {
    _isDragging = false;
    widget.onDragEnd?.call();
    if (widget.hapticsEnabled) {
      services.HapticFeedback.lightImpact();
    }
    // Spring back to snapped value
    _springController.forward(from: 0);
  }

  double _snapValue(double value) {
    if (widget.divisions != null && widget.divisions! > 0) {
      final step = (widget.max - widget.min) / widget.divisions!;
      return ((value - widget.min) / step).round() * step + widget.min;
    }
    return value;
  }

  double _lerpDouble(double a, double b, double t) => a + (b - a) * t;

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    final activeColor = widget.activeColor ?? DrivePalette.throttleGreen;
    final inactiveColor = widget.inactiveColor ?? DrivePalette.gunmetal;
    final thumbColor = widget.thumbColor ?? DrivePalette.pitWhite;

    return Semantics(
      slider: true,
      value: '${(_dragValue * 100).round()}%',
      increasedValue: '${((_dragValue + 0.1).clamp(widget.min, widget.max) * 100).round()}%',
      decreasedValue: '${((_dragValue - 0.1).clamp(widget.min, widget.max) * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _onDragStart(d),
            onHorizontalDragUpdate: (d) => _onDragUpdate(d, constraints),
            onHorizontalDragEnd: _onDragEnd,
            onTapDown: (details) {
              // Tapping is an input affordance, never motion: this must work
              // even when motion is disabled.
              final trackWidth = constraints.maxWidth;
              final localPos = details.localPosition.dx;
              final newValue = widget.min + (localPos / trackWidth) * (widget.max - widget.min);
              setState(() => _dragValue = _snapValue(newValue.clamp(widget.min, widget.max)));
              widget.onChanged(_dragValue);
              if (widget.hapticsEnabled) services.HapticFeedback.selectionClick();
            },
            child: AnimatedBuilder(
              animation: _springController,
              builder: (context, _) {
                final springProgress = reduced ? 1.0 : _springCurve.value;
                final displayValue = _isDragging
                    ? _dragValue
                    : _lerpDouble(_dragValue, _snapValue(_dragValue), springProgress);

                final thumbPos = ((displayValue - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);

                return SizedBox(
                  height: math.max(widget.thumbRadius * 2 + 12, 36),
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      // Track
                      Container(
                        height: widget.trackHeight,
                        decoration: BoxDecoration(
                          color: inactiveColor.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(widget.trackHeight / 2),
                        ),
                      ),
                      // Active track
                      AnimatedContainer(
                        duration: reduced ? Duration.zero : const Duration(milliseconds: 120),
                        curve: Curves.easeOut,
                        width: constraints.maxWidth * thumbPos,
                        height: widget.trackHeight,
                        decoration: BoxDecoration(
                          color: activeColor,
                          borderRadius: BorderRadius.circular(widget.trackHeight / 2),
                          boxShadow: [
                            BoxShadow(
                              color: activeColor.withValues(alpha: 0.4),
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                      // Thumb
                      Transform.translate(
                        offset: Offset(
                          math.max(0.0, constraints.maxWidth - widget.thumbRadius * 2) * thumbPos,
                          0,
                        ),
                        child: AnimatedScale(
                          scale: _isDragging ? 1.25 : 1.0,
                          duration: DriveMotion.duration(context, 150),
                          curve: DriveMotion.springOut,
                          child: Container(
                            width: widget.thumbRadius * 2,
                            height: widget.thumbRadius * 2,
                            decoration: BoxDecoration(
                              color: thumbColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                                if (_isDragging)
                                  BoxShadow(
                                    color: activeColor.withValues(alpha: 0.5),
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Fluid shared-element transition for HUD mode switching.
/// Wraps content with a hero-like tag for seamless morphing between layouts.
class HudModeTransition extends StatefulWidget {
  const HudModeTransition({
    required this.tag,
    required this.child,
    this.duration = const Duration(milliseconds: 420),
    this.curve = DriveMotion.springOut,
    super.key,
  });

  final String tag;
  final Widget child;
  final Duration duration;
  final Curve curve;

  @override
  State<HudModeTransition> createState() => _HudModeTransitionState();
}

class _HudModeTransitionState extends State<HudModeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(HudModeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tag != oldWidget.tag) {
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
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = widget.curve.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.92 + 0.08 * t,
            child: widget.child,
          ),
        );
      },
    );
  }
}

/// Animated gear indicator with drum-roll effect.
class AnimatedGearIndicator extends StatefulWidget {
  const AnimatedGearIndicator({
    required this.gear,
    this.shiftActive = false,
    this.fontSize = 64,
    super.key,
  });

  final String? gear;
  final bool shiftActive;
  final double fontSize;

  @override
  State<AnimatedGearIndicator> createState() => _AnimatedGearIndicatorState();
}

class _AnimatedGearIndicatorState extends State<AnimatedGearIndicator>
    with SingleTickerProviderStateMixin {
  static const int _outMs = 110;
  static const int _inMs = 240;
  static const int _totalMs = _outMs + _inMs;

  /// Unknown gear shows "N/A" at this fixed size, in both the animated and
  /// reduced-motion paths, so the readout looks identical either way.
  static const double _unknownFontSize = 28;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  int _direction = 1;
  String? _outgoingGear;
  String? _incomingGear;

  @override
  void initState() {
    super.initState();
    _outgoingGear = widget.gear;
    _incomingGear = widget.gear;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AnimatedGearIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gear != widget.gear) {
      final oldRank = _gearRank(oldWidget.gear);
      final newRank = _gearRank(widget.gear);
      _direction = newRank >= oldRank ? 1 : -1;
      _outgoingGear = _incomingGear;
      _incomingGear = widget.gear;
      final duration = DriveMotion.duration(context, _totalMs);
      _controller.duration = duration;
      if (duration == Duration.zero) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  static int _gearRank(String? gear) {
    if (gear == null || gear.isEmpty) return 0;
    final upper = gear.trim().toUpperCase();
    if (upper == 'R') return -1;
    if (upper == 'N') return 0;
    return int.tryParse(upper) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    final knownGear = widget.gear != null;
    if (reduced) {
      return Text(
        widget.gear ?? 'N/A',
        style: TextStyle(
          color: !knownGear
              ? DrivePalette.slateMuted
              : widget.shiftActive
              ? DrivePalette.onBrakeContainer
              : DrivePalette.brakeRedBright,
          fontSize: knownGear ? widget.fontSize : _unknownFontSize,
          height: 0.9,
          fontWeight: FontWeight.w900,
        ),
      );
    }

    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final elapsed = _controller.value * _totalMs;
          final outgoing = elapsed < _outMs;
          final shown = outgoing ? _outgoingGear : _incomingGear;
          final known = shown != null;
          var dy = 0.0;
          var scale = 1.0;
          var opacity = 1.0;
          if (_controller.value < 1) {
            if (outgoing) {
              final p = Curves.easeInCubic.transform(elapsed / _outMs);
              dy = _direction >= 0 ? -28 * p : 28 * p;
              scale = 1 - 0.15 * p;
              opacity = 1 - p;
            } else {
              final inElapsed = elapsed - _outMs;
              final p = DriveMotion.springOut.transform(inElapsed / _inMs);
              dy = _direction >= 0 ? 28 * (1 - p) : -28 * (1 - p);
              scale = 0.85 + 0.15 * p;
              opacity = Curves.easeOutCubic.transform((inElapsed / 200).clamp(0.0, 1.0));
            }
          }
          return Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Text(
                  shown ?? 'N/A',
                  key: ValueKey<String>('gear-${shown ?? 'none'}'),
                  style: TextStyle(
                    color: !known
                        ? DrivePalette.slateMuted
                        : widget.shiftActive
                            ? DrivePalette.onBrakeContainer
                            : DrivePalette.brakeRedBright,
                    fontSize: known ? widget.fontSize : _unknownFontSize,
                    height: 0.9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Staggered entrance animation for a list of widgets.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    required this.children,
    this.baseDelay = const Duration(milliseconds: 80),
    this.stepDelay = const Duration(milliseconds: 60),
    this.duration = const Duration(milliseconds: 480),
    this.slideDistance = 24,
    this.curve = DriveMotion.springOut,
    super.key,
  });

  final List<Widget> children;
  final Duration baseDelay;
  final Duration stepDelay;
  final Duration duration;
  final double slideDistance;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    if (reduced) return Column(children: children);

    return Column(
      children: List.generate(children.length, (i) {
        return _StaggeredItem(
          index: i,
          baseDelay: baseDelay,
          stepDelay: stepDelay,
          duration: duration,
          slideDistance: slideDistance,
          curve: curve,
          child: children[i],
        );
      }),
    );
  }
}

class _StaggeredItem extends StatefulWidget {
  const _StaggeredItem({
    required this.index,
    required this.baseDelay,
    required this.stepDelay,
    required this.duration,
    required this.slideDistance,
    required this.curve,
    required this.child,
  });

  final int index;
  final Duration baseDelay;
  final Duration stepDelay;
  final Duration duration;
  final double slideDistance;
  final Curve curve;
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    final delayMs = widget.baseDelay.inMilliseconds + widget.index * widget.stepDelay.inMilliseconds;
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = widget.curve.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, widget.slideDistance * (1 - t)),
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: widget.child),
        );
      },
    );
  }
}