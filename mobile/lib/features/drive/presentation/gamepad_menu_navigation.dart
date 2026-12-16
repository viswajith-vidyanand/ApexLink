import 'dart:async';
import 'package:flutter/services.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';

/// Service that handles gamepad D-pad/XYAB button navigation for menus.
///
/// When enabled, this service listens for hardware keyboard/gamepad events
/// and translates them into menu navigation actions:
/// - D-pad Up/Down: Navigate up/down
/// - D-pad Left/Right: Navigate left/right
/// - A button: Select/Confirm
/// - B button: Back/Cancel
/// - Start/Menu button: Open/Close menu
///
/// Only active when:
/// - gamepadMenuNavigation setting is enabled
/// - A menu is currently open (pairing, settings, etc.)
class GamepadMenuNavigation {
  GamepadMenuNavigation._();

  static final GamepadMenuNavigation _instance = GamepadMenuNavigation._();

  static GamepadMenuNavigation get instance => _instance;

  final StreamController<MenuAction> _menuActionController = StreamController<MenuAction>.broadcast();
  Stream<MenuAction> get onMenuAction => _menuActionController.stream;

  bool _enabled = false;
  bool _menuOpen = false;
  StreamSubscription<void>? _keyboardSubscription;

  /// Whether the service is currently enabled and a menu is open.
  bool get isActive => _enabled && _menuOpen;

  /// Initialize the service with the current settings.
  void initialize(DriveSettings settings) {
    _enabled = settings.gamepadMenuNavigation;
    if (_enabled) {
      _startListening();
    } else {
      _stopListening();
    }
  }

  /// Update the enabled state based on settings.
  void updateSettings(DriveSettings settings) {
    final wasEnabled = _enabled;
    _enabled = settings.gamepadMenuNavigation;
    if (_enabled && !wasEnabled) {
      _startListening();
    } else if (!_enabled && wasEnabled) {
      _stopListening();
    }
  }

  /// Notify that a menu has opened.
  void onMenuOpened() {
    _menuOpen = true;
  }

  /// Notify that a menu has closed.
  void onMenuClosed() {
    _menuOpen = false;
  }

  void _startListening() {
    if (_keyboardSubscription != null) return;
    
    HardwareKeyboard.instance.addHandler(_handleKeyEventRaw);
    // Use a dummy subscription to keep the pattern consistent
    _keyboardSubscription = StreamController<void>.broadcast().stream.listen((_) {});
  }

  void _stopListening() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEventRaw);
    _keyboardSubscription?.cancel();
    _keyboardSubscription = null;
  }

  bool _handleKeyEventRaw(KeyEvent event) {
    if (!_menuOpen || !_enabled) return false;
    
    // Only handle key down events
    if (event is! KeyDownEvent) return false;
    
    _handleKeyEvent(event);
    return true;
  }

  void _handleKeyEvent(KeyDownEvent event) {
    final logicalKey = event.logicalKey;
    
    // D-pad navigation
    if (logicalKey == LogicalKeyboardKey.arrowUp) {
      _emitAction(MenuAction.navigateUp);
    } else if (logicalKey == LogicalKeyboardKey.arrowDown) {
      _emitAction(MenuAction.navigateDown);
    } else if (logicalKey == LogicalKeyboardKey.arrowLeft) {
      _emitAction(MenuAction.navigateLeft);
    } else if (logicalKey == LogicalKeyboardKey.arrowRight) {
      _emitAction(MenuAction.navigateRight);
    }
    // A button - Select/Confirm (Enter/Space/Gamepad A)
    else if (logicalKey == LogicalKeyboardKey.enter ||
             logicalKey == LogicalKeyboardKey.space ||
             logicalKey == LogicalKeyboardKey.gameButtonA) {
      _emitAction(MenuAction.select);
    }
    // B button - Back/Cancel (Escape/Backspace/Gamepad B)
    else if (logicalKey == LogicalKeyboardKey.escape ||
             logicalKey == LogicalKeyboardKey.backspace ||
             logicalKey == LogicalKeyboardKey.gameButtonB) {
      _emitAction(MenuAction.back);
    }
    // Start/Menu button - Toggle menu
    else if (logicalKey == LogicalKeyboardKey.gameButtonStart ||
             logicalKey == LogicalKeyboardKey.gameButtonSelect) {
      _emitAction(MenuAction.toggleMenu);
    }
  }

  void _emitAction(MenuAction action) {
    _menuActionController.add(action);
  }

  void dispose() {
    _stopListening();
    _menuActionController.close();
  }
}

/// Actions that can be triggered by gamepad menu navigation.
enum MenuAction {
  navigateUp,
  navigateDown,
  navigateLeft,
  navigateRight,
  select,
  back,
  toggleMenu,
}

/// Direction for focus navigation.
enum FocusNavigationDirection {
  up,
  down,
  left,
  right,
}