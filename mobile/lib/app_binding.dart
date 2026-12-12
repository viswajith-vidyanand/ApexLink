import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Custom [WidgetsFlutterBinding] ensuring in-app animations are governed by
/// [DriveMotion.motionEnabled] rather than OS transition-scale accessibility
/// flags (`transition_animation_scale = 0.0`), which otherwise cause Flutter's
/// [AnimationController] (`AnimationBehavior.normal`) to compress durations to
/// `0.05x` (`~17ms`).
final class ApexLinkWidgetsBinding extends WidgetsFlutterBinding {
  ApexLinkWidgetsBinding._();

  static bool _initialized = false;

  /// Initializes [ApexLinkWidgetsBinding] as the active [WidgetsBinding].
  static WidgetsBinding ensureInitialized() {
    if (!_initialized) {
      _initialized = true;
      ApexLinkWidgetsBinding._();
    }
    return WidgetsBinding.instance;
  }

  @override
  bool get disableAnimations {
    var value = !DriveMotion.motionEnabled;
    assert(() {
      if (debugSemanticsDisableAnimations != null) {
        value = debugSemanticsDisableAnimations!;
      }
      return true;
    }());
    return value;
  }
}
