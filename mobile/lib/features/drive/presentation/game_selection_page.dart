import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/lan_discovery.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/pairing_page.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

/// Game selection screen shown before the pairing page.
/// Allows the user to select which game they want to control.
final class GameSelectionPage extends StatefulWidget {
  const GameSelectionPage({
    required this.initialGame,
    required this.onGameSelected,
    this.onOpenSettings,
    this.onCheckUpdates,
    super.key,
  });

  final Game initialGame;
  final ValueChanged<Game> onGameSelected;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onCheckUpdates;

  @override
  State<GameSelectionPage> createState() => _GameSelectionPageState();
}

class _GameSelectionPageState extends State<GameSelectionPage>
    with TickerProviderStateMixin {
  late Game _selectedGame;
  late final AnimationController _staggerController;
  late final AnimationController _breatheController;
  late final List<_GameCardData> _gameCards;

  @override
  void initState() {
    super.initState();
    _selectedGame = widget.initialGame;

    _gameCards = [
      _GameCardData(
        game: Game.fh6,
        config: const Fh6TelemetryConfig(),
        index: 0,
      ),
      _GameCardData(
        game: Game.sekiro,
        config: const SekiroTelemetryConfig(),
        index: 1,
      ),
    ];

    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat(reverse: true);

    _staggerController.forward();
  }

  @override
  void dispose() {
    _staggerController.dispose();
    _breatheController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reducedMotion = DriveMotion.reducedMotion(context);

    return Scaffold(
      backgroundColor: DrivePalette.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              _buildHeader(context),
              const SizedBox(height: 24),
              // Game cards - scrollable to handle overflow on small screens
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < _gameCards.length; i++) ...[
                            _StaggeredGameCard(
                              card: _gameCards[i],
                              staggerController: _staggerController,
                              staggerIndex: _gameCards[i].index,
                              isSelected: _selectedGame == _gameCards[i].game,
                              onTap: () => _onGameSelected(_gameCards[i].game),
                              breatheController: _breatheController,
                            ),
                            if (i < _gameCards.length - 1) const SizedBox(height: 16),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Footer actions
              _buildFooterActions(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SELECT GAME',
          style: TextStyle(
            color: DrivePalette.accentAmber,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            fontFamily: 'Space Mono',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'CHOOSE YOUR GAME',
          style: TextStyle(
            color: DrivePalette.pitWhite,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Select the game you want to control from your phone',
          style: TextStyle(
            color: DrivePalette.slateMuted,
            fontSize: 14,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildFooterActions(BuildContext context) {
    return Row(
      children: [
        if (widget.onCheckUpdates != null)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: widget.onCheckUpdates,
              icon: const Icon(Icons.system_update, size: 18),
              label: const Text('CHECK UPDATES'),
              style: OutlinedButton.styleFrom(
                foregroundColor: DrivePalette.pitWhite,
                side: const BorderSide(color: DrivePalette.gunmetal),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: () => widget.onGameSelected(_selectedGame),
            icon: const Icon(Icons.arrow_forward, size: 20),
            label: const Text('CONTINUE'),
            style: FilledButton.styleFrom(
              backgroundColor: DrivePalette.throttleGreen,
              foregroundColor: DrivePalette.onThrottle,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _onGameSelected(Game game) {
    setState(() {
      _selectedGame = game;
    });
    HapticFeedback.lightImpact();
    // Small delay for haptic feedback feel, then navigate
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) {
        widget.onGameSelected(game);
      }
    });
  }
}

/// Data class for game card display information.
class _GameCardData {
  const _GameCardData({
    required this.game,
    required this.config,
    required this.index,
  });

  final Game game;
  final GameTelemetryConfig config;
  final int index;
}

/// Individual game card widget with staggered entrance animation.
class _StaggeredGameCard extends StatefulWidget {
  const _StaggeredGameCard({
    required this.card,
    required this.staggerController,
    required this.staggerIndex,
    required this.isSelected,
    required this.onTap,
    required this.breatheController,
    super.key,
  });

  final _GameCardData card;
  final AnimationController staggerController;
  final int staggerIndex;
  final bool isSelected;
  final VoidCallback onTap;
  final AnimationController breatheController;

  @override
  State<_StaggeredGameCard> createState() => _StaggeredGameCardState();
}

class _StaggeredGameCardState extends State<_StaggeredGameCard>
    with SingleTickerProviderStateMixin {
  late final Animation<double> _staggerAnimation;
  late final Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    final delay = widget.staggerIndex * 150;
    final duration = 600;
    _staggerAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: widget.staggerController,
        curve: Interval(
          delay / 800,
          (delay + 600) / 800,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(
        parent: widget.staggerController,
        curve: Interval(
          widget.staggerIndex * 150 / 800,
          (widget.staggerIndex * 150 + 600) / 800,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }

  static double _breatheValue(AnimationController controller) {
    if (!controller.isAnimating) return 0.0;
    return (math.sin(controller.value * 2 * math.pi) + 1) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final config = card.config;
    final isSelected = widget.isSelected;

    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.staggerController,
        widget.breatheController,
      ]),
      builder: (context, child) {
        final staggerValue = _staggerAnimation.value;
        final scaleValue = _scaleAnimation.value;
        final breatheValue = _breatheValue(widget.breatheController);

        // Scale down slightly when pressed
        final pressScale = _isPressed ? 0.98 : 1.0;

        if (staggerValue == 0) {
          return const SizedBox.shrink();
        }

        return Transform.scale(
          scale: staggerValue * scaleValue,
          child: Opacity(
            opacity: staggerValue,
            child: Transform.translate(
              offset: Offset(0, 30 * (1 - staggerValue)),
              child: child,
            ),
          ),
        );
      },
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          transform: Matrix4.identity()..scale(_isPressed ? 0.98 : 1.0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isSelected
                  ? DrivePalette.throttleContainer.withValues(alpha: 0.5)
                  : DrivePalette.pitSlate,
              border: Border.all(
                color: isSelected
                    ? DrivePalette.throttleGreen
                    : DrivePalette.gunmetal,
                width: isSelected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: DrivePalette.throttleGreen.withValues(alpha: 0.25),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Game header with icon and title
                Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: _getGameColor(card.game)
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _getGameColor(card.game),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        _getGameIcon(card.game),
                        color: _getGameColor(card.game),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            config.displayName,
                            style: const TextStyle(
                              color: DrivePalette.pitWhite,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            config.shortCode,
                            style: TextStyle(
                              color: DrivePalette.slateMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.2,
                              fontFamily: 'Space Mono',
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      AnimatedScale(
                        scale: _isPressed ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutBack,
                        child: const Icon(
                          Icons.check_circle,
                          color: DrivePalette.throttleGreen,
                          size: 24,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                // Description
                Text(
                  config.displayName == 'Forza Horizon 6'
                      ? 'Native UDP telemetry. RPM, gear, speed, slip, and mini-map.'
                      : 'Requires external telemetry mod. Health, posture, stamina, enemy info.',
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                // Feature badges
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FeatureBadge(
                      icon: Icons.wifi,
                      label: config.hasNativeUdpTelemetry
                          ? 'Native UDP'
                          : 'External Mod',
                      color: config.hasNativeUdpTelemetry
                          ? DrivePalette.throttleGreen
                          : DrivePalette.accentAmber,
                    ),
                    if (config.supportsMapCapture)
                      _FeatureBadge(
                        icon: Icons.map,
                        label: 'Mini-map',
                        color: DrivePalette.throttleGreen,
                      ),
                    if (config.supportsRumble)
                      _FeatureBadge(
                        icon: Icons.vibration,
                        label: 'Rumble',
                        color: DrivePalette.accentAmber,
                      ),
                    _FeatureBadge(
                      icon: Icons.usb,
                      label: 'Port ${config.defaultTelemetryPort}',
                      color: DrivePalette.slateMuted,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    }

    Color _getGameColor(Game game) {
      switch (game) {
        case Game.fh6:
          return DrivePalette.throttleGreen;
        case Game.sekiro:
          return DrivePalette.brakeRedBright;
      }
    }

    IconData _getGameIcon(Game game) {
      switch (game) {
        case Game.fh6:
          return Icons.sports_motorsports;
        case Game.sekiro:
          return Icons.games;
      }
    }
}

class _FeatureBadge extends StatelessWidget {
  const _FeatureBadge({
    required this.icon,
    required this.label,
    required this.color,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color, width: 1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              fontFamily: 'Space Mono',
            ),
          ),
        ],
      ),
    );
  }
}