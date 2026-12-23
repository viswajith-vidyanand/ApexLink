import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Shows the game picker after the phone has connected to the Windows bridge.
/// The user must choose a game before the controller HUD opens.
Future<Game?> showGameSelectionDialog(
  BuildContext context, {
  required Game initialGame,
}) {
  return showDialog<Game>(
    context: context,
    barrierDismissible: false,
    builder: (context) => GameSelectionDialog(initialGame: initialGame),
  );
}

/// Compact post-connection game picker.
final class GameSelectionDialog extends StatelessWidget {
  const GameSelectionDialog({required this.initialGame, super.key});

  final Game initialGame;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: DrivePalette.pitSlate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Choose your game',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: DrivePalette.pitWhite,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connected. Select a game to launch its controller HUD.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final choices = [
                      _GameChoice(
                        key: const ValueKey<String>('game-option-fh6'),
                        game: Game.fh6,
                        selected: initialGame == Game.fh6,
                      ),
                      _GameChoice(
                        key: const ValueKey<String>('game-option-sekiro'),
                        game: Game.sekiro,
                        selected: initialGame == Game.sekiro,
                      ),
                    ];
                    if (constraints.maxWidth < 440) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          choices[0],
                          const SizedBox(height: 12),
                          choices[1],
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: choices[0]),
                        const SizedBox(width: 12),
                        Expanded(child: choices[1]),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _GameChoice extends StatelessWidget {
  const _GameChoice({required this.game, required this.selected, super.key});

  final Game game;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final isFh6 = game == Game.fh6;
    final accent = isFh6
        ? DrivePalette.throttleGreen
        : DrivePalette.brakeRedBright;
    final config = isFh6
        ? const Fh6TelemetryConfig()
        : const SekiroTelemetryConfig();
    return Semantics(
      button: true,
      selected: selected,
      label: 'Launch ${config.displayName} controller HUD',
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.12)
            : DrivePalette.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? accent : DrivePalette.gunmetal,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: () => Navigator.of(context).pop(game),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isFh6 ? Icons.sports_motorsports : Icons.sports_esports,
                  size: 44,
                  color: accent,
                ),
                const SizedBox(height: 12),
                Text(
                  config.displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: DrivePalette.pitWhite,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isFh6 ? 'NATIVE UDP' : 'EXTERNAL MOD',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
