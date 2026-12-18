import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Simple splash screen with logo that transitions to the main app.
/// Shows the ApexLink logo with a subtle scale/fade animation before
/// navigating to the game selection screen.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.onComplete,
    super.key,
  });

  /// Called when the splash animation completes.
  final VoidCallback onComplete;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );

    // Start the animation and navigate when complete
    _controller.forward().then((_) {
      if (mounted) {
        // Small delay at the end before transitioning
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            widget.onComplete();
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: DrivePalette.amoledBlack,
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Opacity(
              opacity: _fadeAnimation.value,
              child: Transform.scale(
                scale: _scaleAnimation.value,
                child: child,
              ),
            );
          },
          child: const ApexLinkLogo(),
        ),
      ),
    );
  }
}

/// ApexLink logo - represents multi-game controller connectivity.
/// The design uses interlocking shapes representing:
/// - A racing wheel (outer arc)
/// - Connection/link (center link icon)
/// - Multi-game support (abstract game controller silhouette)
class ApexLinkLogo extends StatelessWidget {
  const ApexLinkLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Logo icon
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                DrivePalette.throttleGreen,
                DrivePalette.accentAmber,
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: DrivePalette.throttleGreen.withValues(alpha: 0.4),
                blurRadius: 32,
                spreadRadius: 4,
              ),
            ],
          ),
          child: const Icon(
            Icons.sports_esports,
            size: 56,
            color: DrivePalette.onThrottle,
          ),
        ),
        const SizedBox(height: 24),
        // App name
        const Text(
          'APEXLINK',
          style: TextStyle(
            color: DrivePalette.pitWhite,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: 4,
            fontFamily: 'Space Grotesk',
          ),
        ),
        const SizedBox(height: 8),
        // Tagline
        Text(
          'MULTI-GAME CONTROLLER',
          style: TextStyle(
            color: DrivePalette.slateMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 2,
            fontFamily: 'Space Mono',
          ),
        ),
      ],
    );
  }
}
