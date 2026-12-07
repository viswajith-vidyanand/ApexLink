import 'dart:math' as math;

import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/control_math.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class PedalsPanel extends StatelessWidget {
  const PedalsPanel({
    this.enabled = true,
    this.resetGeneration = 0,
    this.onThrottleChanged,
    this.onBrakeChanged,
    super.key,
  });

  final bool enabled;
  final int resetGeneration;
  final ValueChanged<double>? onThrottleChanged;
  final ValueChanged<double>? onBrakeChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: PedalPad(
            label: 'BRAKE',
            sublabel: 'LT',
            color: DrivePalette.brakeRed,
            restColor: DrivePalette.brakeContainer,
            foreground: DrivePalette.pitWhite,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: onBrakeChanged,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PedalPad(
            label: 'THROTTLE',
            sublabel: 'RT',
            color: DrivePalette.throttleGreen,
            restColor: DrivePalette.throttleContainer,
            foreground: DrivePalette.pitWhite,
            enabled: enabled,
            resetGeneration: resetGeneration,
            onChanged: onThrottleChanged,
          ),
        ),
      ],
    );
  }
}

final class PedalPad extends StatefulWidget {
  const PedalPad({
    required this.label,
    required this.color,
    required this.foreground,
    this.sublabel,
    this.restColor,
    this.onChanged,
    this.enabled = true,
    this.resetGeneration = 0,
    this.exponential = false,
    this.hapticsEnabled = false,
    super.key,
  });

  final String label;
  final String? sublabel;

  /// Applies an exponential (v^1.5) response curve to reported travel.
  final bool exponential;

  /// Enables lock-toggle and full-lock haptic clicks on this pedal.
  final bool hapticsEnabled;
  final Color color;
  final Color? restColor;
  final Color foreground;
  final ValueChanged<double>? onChanged;
  final bool enabled;
  final int resetGeneration;

  @override
  State<PedalPad> createState() => _PedalPadState();
}

class _PedalPadState extends State<PedalPad> {
  final GlobalKey _lockKey = GlobalKey();
  int? _activePointer;
  double _value = 0;
  bool _locked = false;

  bool _isOverLock(Offset globalPosition) {
    final context = _lockKey.currentContext;
    if (context == null) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final local = box.globalToLocal(globalPosition);
    const pad = 6.0;
    return local.dx >= -pad &&
        local.dy >= -pad &&
        local.dx <= box.size.width + pad &&
        local.dy <= box.size.height + pad;
  }

  @override
  void didUpdateWidget(PedalPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.resetGeneration != widget.resetGeneration) {
      _activePointer = null;
      _value = 0;
      _locked = false;
    }
  }

  void _update(PointerEvent event, double height) {
    if (!mounted ||
        !widget.enabled ||
        _locked ||
        _activePointer != event.pointer) {
      return;
    }
    final raw = pedalTravel(event.localPosition.dy, height: height);
    final next = widget.exponential ? math.pow(raw, 1.5).toDouble() : raw;
    final crossedFullLock = _value < 0.99 && next >= 0.99;
    setState(() => _value = next);
    widget.onChanged?.call(next);
    if (crossedFullLock && widget.hapticsEnabled) {
      try {
        services.HapticFeedback.lightImpact();
      } on Object {
        // Haptics are best-effort on unsupported devices.
      }
    }
  }

  void _release(PointerEvent event) {
    if (!mounted || _activePointer != event.pointer) return;
    setState(() {
      _activePointer = null;
      if (!_locked) _value = 0;
    });
    if (!_locked) widget.onChanged?.call(0);
  }

  void _adjust(double delta) {
    if (!widget.enabled || _locked) return;
    final next = (_value + delta).clamp(0.0, 1.0);
    setState(() => _value = next);
    widget.onChanged?.call(next);
  }

  /// Freezes the pedal at its current value (cruise throttle / held brake)
  /// until tapped again. Pause, disconnect, and mode resets unlock via
  /// didUpdateWidget so a lock can never stick through a safety reset.
  void _toggleLock() {
    if (!widget.enabled) return;
    if (widget.hapticsEnabled) {
      try {
        services.HapticFeedback.mediumImpact();
      } on Object {
        // Haptics are best-effort on unsupported devices.
      }
    }
    setState(() => _locked = !_locked);
    if (!_locked) {
      _value = 0;
      widget.onChanged?.call(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final percentage = (_value * 100).round();
    final engaged = _locked || _activePointer != null || _value > 0;
    final labelColor = widget.enabled
        ? widget.color
        : widget.color.withValues(alpha: 0.5);

    return Semantics(
      slider: true,
      label: widget.label,
      value: '$percentage percent',
      increasedValue: '${(_value * 100 + 5).clamp(0, 100).round()} percent',
      decreasedValue: '${(_value * 100 - 5).clamp(0, 100).round()} percent',
      onIncrease: () => _adjust(0.05),
      onDecrease: () => _adjust(-0.05),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 110 || constraints.maxHeight < 230;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              if (!widget.enabled || _locked || _activePointer != null) return;
              // Do not press the pedal when tapping the lock toggle.
              if (_isOverLock(event.position)) {
                return;
              }
              _activePointer = event.pointer;
              _update(event, constraints.maxHeight);
            },
            onPointerMove: (event) => _update(event, constraints.maxHeight),
            onPointerUp: _release,
            onPointerCancel: _release,
            child: AnimatedScale(
              scale: engaged ? 0.97 : 1.0,
              duration: DriveMotion.duration(context, 110),
              curve: DriveMotion.easeOut,
              child: AnimatedContainer(
                duration: DriveMotion.duration(context, 100),
                curve: DriveMotion.easeOut,
                decoration: BoxDecoration(
                  color: DrivePalette.trackWell.withValues(alpha: 0.72),
                  border: Border.all(
                    color: _locked
                        ? DrivePalette.cautionAmber
                        : engaged
                        ? widget.foreground
                        : widget.color.withValues(alpha: 0.72),
                    width: engaged ? 2 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _PedalScalePainter(
                            tickColor: DrivePalette.slateMuted.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedFractionallySizedBox(
                          duration: _activePointer != null
                              ? Duration.zero
                              : DriveMotion.duration(context, 240),
                          curve: DriveMotion.springOut,
                          widthFactor: 1,
                          heightFactor: _value,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: widget.color.withValues(alpha: 0.28),
                              border: _value > 0.01
                                  ? Border(
                                      top: BorderSide(
                                        color: widget.color,
                                        width: 2,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(compact ? 8 : 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: labelColor,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.9,
                                ),
                              ),
                            ),
                            if (!compact && widget.sublabel != null)
                              Text(
                                widget.sublabel!,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: DrivePalette.slateMuted,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            const Spacer(),
                            if (constraints.maxWidth >= 96)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: <Widget>[
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '$percentage%',
                                          maxLines: 1,
                                          style: TextStyle(
                                            color: _locked
                                                ? DrivePalette.cautionAmber
                                                : widget.foreground,
                                            fontSize: 32,
                                            fontWeight: FontWeight.w800,
                                            fontFeatures: const <FontFeature>[
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  _buildLockButton(size: compact ? 30 : 34),
                                ],
                              )
                            else ...<Widget>[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '$percentage%',
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: _locked
                                          ? DrivePalette.cautionAmber
                                          : widget.foreground,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _buildLockButton(size: 28),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLockButton({required double size}) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: _locked,
      label: _locked
          ? 'Unlock ${widget.label}'
          : 'Lock ${widget.label} at current value',
      child: GestureDetector(
        key: _lockKey,
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _toggleLock : null,
        child: AnimatedContainer(
          key: ValueKey<String>('pedal-lock-${widget.label}'),
          duration: DriveMotion.duration(context, 180),
          curve: DriveMotion.springOut,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _locked
                ? DrivePalette.amberContainer
                : DrivePalette.pitElevated.withValues(alpha: 0.92),
            border: Border.all(
              color: _locked
                  ? DrivePalette.cautionAmber
                  : DrivePalette.gunmetal,
            ),
            boxShadow: _locked
                ? <BoxShadow>[
                    BoxShadow(
                      color: DrivePalette.cautionAmber.withValues(alpha: 0.35),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: AnimatedSwitcher(
            duration: DriveMotion.duration(context, 160),
            switchInCurve: DriveMotion.springOut,
            child: Icon(
              _locked ? Icons.lock : Icons.lock_open_outlined,
              key: ValueKey<bool>(_locked),
              size: size * 0.5,
              color: _locked
                  ? DrivePalette.cautionAmber
                  : DrivePalette.slateMuted,
            ),
          ),
        ),
      ),
    );
  }
}

final class _PedalScalePainter extends CustomPainter {
  const _PedalScalePainter({required this.tickColor});

  final Color tickColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = tickColor
      ..strokeWidth = 1.2;
    for (final fraction in const <double>[0.25, 0.5, 0.75]) {
      final y = size.height * fraction;
      canvas.drawLine(Offset(size.width - 14, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_PedalScalePainter oldDelegate) =>
      oldDelegate.tickColor != tickColor;
}
