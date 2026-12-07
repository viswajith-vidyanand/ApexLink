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
    barrierColor: const Color(0xCC000000),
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
