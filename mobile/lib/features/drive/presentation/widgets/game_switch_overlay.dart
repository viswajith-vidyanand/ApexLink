import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Per-game visual treatment used when the HUD switches to follow the laptop.
enum GameTransitionStyle { forzaSpeedWipe, sekiroSlash, generic }

final class GameTransitionSpec {
  const GameTransitionSpec({
    required this.style,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.secondary,
  });

  final GameTransitionStyle style;
  final String title;
  final String subtitle;
  final Color accent;
  final Color secondary;
}

/// Registry of game-specific interstitials.
///
/// Adding a future game only needs a new [Game] entry plus a spec here (or a
/// generic fallback); detection, HUD swapping, and control-session handling
/// stay untouched.
abstract final class GameTransitionRegistry {
  static const int durationMs = 960;

  static GameTransitionSpec specFor(Game game) => switch (game) {
    Game.fh6 => const GameTransitionSpec(
      style: GameTransitionStyle.forzaSpeedWipe,
      title: 'FORZA HORIZON 6',
      subtitle: 'APEXLINK TELEMETRY LINKED',
      accent: DrivePalette.throttleGreen,
      secondary: DrivePalette.accentAmber,
    ),
    Game.sekiro => const GameTransitionSpec(
      style: GameTransitionStyle.sekiroSlash,
      title: 'SEKIRO',
      subtitle: 'SHADOWS DIE TWICE',
      accent: Color(0xFFB3122E),
      secondary: Color(0xFFEDE4D3),
    ),
  };
}

/// Full-screen, non-interactive interlude played while the new game's HUD is
/// being revealed underneath. Calls [onCompleted] exactly once when finished.
final class GameTransitionOverlay extends StatefulWidget {
  const GameTransitionOverlay({
    required this.game,
    required this.onCompleted,
    this.duration = const Duration(
      milliseconds: GameTransitionRegistry.durationMs,
    ),
    super.key,
  });

  final Game game;
  final VoidCallback onCompleted;
  final Duration duration;

  @override
  State<GameTransitionOverlay> createState() => _GameTransitionOverlayState();
}

class _GameTransitionOverlayState extends State<GameTransitionOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _safetyTimer;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleStatus);
    _start();
  }

  void _start() {
    _completed = false;
    _controller.forward(from: 0);
    _safetyTimer?.cancel();
    _safetyTimer = Timer(
      widget.duration + const Duration(milliseconds: 350),
      () => _finish(fromStatus: false),
    );
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _finish(fromStatus: true);
    }
  }

  void _finish({required bool fromStatus}) {
    if (_completed) return;
    _completed = true;
    if (fromStatus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onCompleted();
      });
    } else if (mounted) {
      widget.onCompleted();
    }
  }

  @override
  void didUpdateWidget(GameTransitionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game != widget.game ||
        oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      _start();
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  static double _segment(double t, double start, double end) {
    if (end <= start) return t >= end ? 1.0 : 0.0;
    return ((t - start) / (end - start)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final spec = GameTransitionRegistry.specFor(widget.game);
    final reduced = DriveMotion.reducedMotion(context);
    return IgnorePointer(
      key: ValueKey<String>('game-transition-${widget.game.name}'),
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = reduced ? 1.0 : _controller.value;
            return _buildStage(spec, t);
          },
        ),
      ),
    );
  }

  Widget _buildStage(GameTransitionSpec spec, double t) {
    final exit = Curves.easeInCubic.transform(_segment(t, 0.72, 1.0));
    final content = switch (spec.style) {
      GameTransitionStyle.forzaSpeedWipe => _buildForza(spec, t),
      GameTransitionStyle.sekiroSlash => _buildSekiro(spec, t),
      GameTransitionStyle.generic => _buildGeneric(spec, t),
    };
    return Opacity(
      opacity: (1.0 - exit).clamp(0.0, 1.0),
      child: Transform.scale(scale: 1.0 + 0.045 * exit, child: content),
    );
  }

  Widget _buildForza(GameTransitionSpec spec, double t) {
    final enter = Curves.easeOutCubic.transform(_segment(t, 0.0, 0.22));
    final sweep = Curves.easeOutCubic.transform(_segment(t, 0.02, 0.42));
    final logoIn = Curves.easeOutCubic.transform(_segment(t, 0.18, 0.46));
    final logoScale =
        1.18 - 0.18 * DriveMotion.springOut.transform(_segment(t, 0.18, 0.58));
    final underline = Curves.easeOutCubic.transform(_segment(t, 0.3, 0.62));
    final speedOpacity =
        (1.0 - _segment(t, 0.5, 0.8)) *
        Curves.easeOut.transform(_segment(t, 0.0, 0.12));

    return Material(
      color: const Color(0xFF050505),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Diagonal racing stripe sweeping across the stage.
            Transform.translate(
              offset: Offset((0.5 - sweep) * 920, 0),
              child: Transform.rotate(
                angle: -0.3,
                child: Align(
                  alignment: const Alignment(-0.35, 0),
                  child: Container(
                    width: 230,
                    height: 900,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[
                          spec.accent.withValues(alpha: 0.0),
                          spec.accent.withValues(alpha: 0.55),
                          spec.secondary.withValues(alpha: 0.35),
                          spec.accent.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Horizontal speed lines streaking away as the wipe progresses.
            Opacity(
              opacity: speedOpacity.clamp(0.0, 1.0),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  for (var i = 0; i < 12; i++)
                    Align(
                      alignment: Alignment(
                        -1.0 + ((i * 37) % 100) / 50,
                        -0.95 + i * 0.17,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 0.18 + (i % 4) * 0.13,
                        child: Transform.translate(
                          offset: Offset(
                            (1.0 - t) * (i.isEven ? -420.0 : 420.0),
                            0,
                          ),
                          child: Container(
                            height: i % 3 == 0 ? 2.0 : 1.2,
                            color: (i % 3 == 0 ? spec.accent : Colors.white)
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Checkered motorsport strip wiping in from the left.
            Align(
              alignment: Alignment.bottomCenter,
              child: Transform.translate(
                offset: Offset(-160 * (1 - enter), 0),
                child: SizedBox(
                  height: 18,
                  child: Row(
                    children: <Widget>[
                      for (var i = 0; i < 28; i++)
                        Container(
                          width: 26,
                          height: 18,
                          color: i.isEven
                              ? DrivePalette.pitWhite
                              : const Color(0xFF1A1718),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                widthFactor: enter.clamp(0.0, 1.0),
                child: Container(height: 3, color: spec.accent),
              ),
            ),
            Center(
              child: Opacity(
                opacity: logoIn.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: logoScale.clamp(0.8, 1.4),
                  child: Transform.translate(
                    offset: Offset((1 - logoIn) * -40, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.skewX(-0.12),
                          child: Text(
                            spec.title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: DrivePalette.pitWhite,
                              fontSize: 44,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              letterSpacing: 1.6,
                              height: 1.0,
                              shadows: <Shadow>[
                                Shadow(
                                  color: spec.accent.withValues(alpha: 0.55),
                                  blurRadius: 26,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: 240 * underline,
                          height: 4,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: <Color>[spec.accent, spec.secondary],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          spec.subtitle,
                          style: TextStyle(
                            color: spec.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3.0,
                            fontFamily: 'Space Mono',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSekiro(GameTransitionSpec spec, double t) {
    final enter = Curves.easeOutCubic.transform(_segment(t, 0.0, 0.2));
    final slash = Curves.easeOutCubic.transform(_segment(t, 0.04, 0.32));
    final slashOpacity = 1.0 - _segment(t, 0.26, 0.44);
    final flash = math.sin(math.pi * _segment(t, 0.14, 0.36)).clamp(0.0, 1.0);
    final logoIn = Curves.easeOutCubic.transform(_segment(t, 0.26, 0.58));
    final logoScale =
        1.14 - 0.14 * DriveMotion.springOut.transform(_segment(t, 0.26, 0.66));
    final ruleWidth = Curves.easeOutCubic.transform(_segment(t, 0.34, 0.68));

    return Material(
      color: const Color(0xFF070607),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Blood-red moon rising behind the title.
            Center(
              child: Opacity(
                opacity: (0.85 * enter).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.72 + 0.28 * enter,
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          spec.accent.withValues(alpha: 0.95),
                          spec.accent.withValues(alpha: 0.35),
                          spec.accent.withValues(alpha: 0.0),
                        ],
                        stops: const <double>[0.0, 0.62, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Diagonal sword slash sweeping top-left -> bottom-right.
            Opacity(
              opacity: slashOpacity.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset((slash - 0.5) * 1100, (slash - 0.5) * 420),
                child: Center(
                  child: Transform.rotate(
                    angle: -0.38,
                    child: Container(
                      width: 1200,
                      height: 3,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: <Color>[
                            Colors.white.withValues(alpha: 0.0),
                            spec.secondary,
                            Colors.white,
                            spec.accent,
                            Colors.white.withValues(alpha: 0.0),
                          ],
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: spec.accent.withValues(alpha: 0.9),
                            blurRadius: 28,
                            spreadRadius: 6,
                          ),
                          BoxShadow(
                            color: Colors.white.withValues(alpha: 0.85),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ColoredBox(color: Colors.white.withValues(alpha: 0.32 * flash)),
            Center(
              child: Opacity(
                opacity: logoIn.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: logoScale.clamp(0.85, 1.3),
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - logoIn)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 44 * ruleWidth,
                          height: 2,
                          color: spec.accent,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          spec.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: spec.secondary,
                            fontSize: 58,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 10,
                            height: 1.0,
                            shadows: <Shadow>[
                              Shadow(
                                color: spec.accent.withValues(alpha: 0.75),
                                blurRadius: 24,
                              ),
                              const Shadow(
                                color: Colors.black,
                                blurRadius: 6,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 34 * ruleWidth,
                              height: 1,
                              color: spec.secondary.withValues(alpha: 0.55),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              spec.subtitle,
                              style: TextStyle(
                                color: spec.secondary.withValues(alpha: 0.88),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 4.2,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              width: 34 * ruleWidth,
                              height: 1,
                              color: spec.secondary.withValues(alpha: 0.55),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeneric(GameTransitionSpec spec, double t) {
    final logoIn = Curves.easeOutCubic.transform(_segment(t, 0.08, 0.42));
    return Material(
      color: const Color(0xFF050505),
      child: Center(
        child: Opacity(
          opacity: logoIn.clamp(0.0, 1.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.sports_esports, color: spec.accent, size: 42),
              const SizedBox(height: 14),
              Text(
                spec.title,
                style: const TextStyle(
                  color: DrivePalette.pitWhite,
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                spec.subtitle,
                style: TextStyle(
                  color: spec.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Brief "looking for a running game" veil shown after pairing connects and
/// before the bridge's first game_state arrives. It doubles as the fallback
/// timer: when [duration] elapses without a payload the manual picker opens.
final class GameDetectOverlay extends StatefulWidget {
  const GameDetectOverlay({
    required this.onTimeout,
    this.duration = const Duration(milliseconds: 1000),
    super.key,
  });

  final VoidCallback onTimeout;
  final Duration duration;

  @override
  State<GameDetectOverlay> createState() => _GameDetectOverlayState();
}

class _GameDetectOverlayState extends State<GameDetectOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _safetyTimer;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleStatus);
    _controller.forward();
    _armSafetyTimer();
  }

  void _armSafetyTimer() {
    _safetyTimer?.cancel();
    _safetyTimer = Timer(
      widget.duration + const Duration(milliseconds: 350),
      () => _fire(fromStatus: false),
    );
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _fire(fromStatus: true);
    }
  }

  void _fire({required bool fromStatus}) {
    if (_timedOut) return;
    _timedOut = true;
    if (fromStatus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onTimeout();
      });
    } else if (mounted) {
      widget.onTimeout();
    }
  }

  @override
  void didUpdateWidget(GameDetectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      _timedOut = false;
      _controller.forward(from: 0);
      _armSafetyTimer();
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xF2070708),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.sports_esports,
              color: DrivePalette.throttleGreen,
              size: 38,
            ),
            const SizedBox(height: 16),
            const Text(
              'DETECTING GAME',
              style: TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.4,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "Checking what's running on your PC",
              style: TextStyle(color: DrivePalette.slateMuted, fontSize: 12),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 190,
              height: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    const ColoredBox(color: DrivePalette.outlineVariant),
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final value = DriveMotion.reducedMotion(context)
                            ? 0.6
                            : 0.05 + 0.95 * _controller.value;
                        return FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: value.clamp(0.0, 1.0),
                          child: const ColoredBox(
                            color: DrivePalette.throttleGreen,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
