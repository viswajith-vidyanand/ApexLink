import 'package:material_ui/material_ui.dart';

abstract final class DrivePalette {
  // Classic Motorsport Dark shared palette tokens (synced 1:1 with Windows Bridge)
  static const carbon = Color(0xFF111318);
  static const pitSlate = Color(0xFF181B22);
  static const pitElevated = Color(0xFF1F242E);
  static const trackWell = Color(0xFF0A0C10);
  static const gunmetal = Color(0xFF2B303C);
  static const racingBlue = Color(0xFF2E7CF6);
  static const racingBlueDeep = Color(0xFF102447);
  static const pitWhite = Color(0xFFF5F7FA);
  static const slateMuted = Color(0xFF949BA8);
  static const cautionAmber = Color(0xFFFFB800);
  static const racingCrimson = Color(0xFFE10600);
  static const racingCrimsonDeep = Color(0xFF4A1114);

  // Semantic aliases kept consistent across screens and sheets
  static const asphalt = carbon;
  static const asphaltRaised = pitSlate;
  static const asphaltSunken = trackWell;
  static const hairline = gunmetal;
  static const route = racingBlue;
  static const ink = pitWhite;
  static const mutedInk = slateMuted;
  static const amber = cautionAmber;
  static const critical = racingCrimson;
}

abstract final class DriveMotion {
  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeIn = Curves.easeInCubic;

  static Duration duration(BuildContext context, int milliseconds) {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      return Duration.zero;
    }
    return Duration(milliseconds: milliseconds);
  }
}

Future<T?> showMotorsportDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xB807080C),
    transitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, _, child) {
      if (reducedMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: DriveMotion.easeOut,
        reverseCurve: DriveMotion.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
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
