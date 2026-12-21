import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'gamepad.dart';

/// Root navigation support for keyboards, TV remotes and game controllers.
///
/// Flutter already maps D-pad/left-stick directional events (arrow keys),
/// Enter/Select/Gamepad A to focus traversal and activation. This adds the
/// controller "back" buttons and keeps focus traversal in reading order.
class ControllerNavigation extends StatelessWidget {
  final Widget child;
  final VoidCallback? onBack;

  const ControllerNavigation({super.key, required this.child, this.onBack});

  void _handleBack() {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null) {
      final navigator = Navigator.maybeOf(focused);
      if (navigator != null && navigator.canPop()) {
        navigator.maybePop();
        return;
      }
    }
    onBack?.call();
  }

  @override
  Widget build(BuildContext context) {
    Gamepad.onBack = _handleBack;
    Gamepad.start();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.gameButtonB): _handleBack,
        const SingleActivator(LogicalKeyboardKey.goBack): _handleBack,
        const SingleActivator(LogicalKeyboardKey.browserBack): _handleBack,
        const SingleActivator(LogicalKeyboardKey.escape): _handleBack,
      },
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: child,
      ),
    );
  }
}
