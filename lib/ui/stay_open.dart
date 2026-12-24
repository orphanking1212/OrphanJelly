import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/device_identity.dart';
import '../core/platform.dart';

/// On phones and tablets, the system's Back button never closes the app. With
/// nothing left to go back to it opens [parent], or says how to leave.
class StayOpen extends StatelessWidget {
  final String? parent;

  /// Tried first; true when it found something to go back to.
  final bool Function()? onBack;
  final Widget child;
  const StayOpen({super.key, this.parent, this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    // On a TV, Back on the first page leaves the app, as in every TV app.
    if (!Platform.isAndroid || (DeviceIdentity.isTv && parent == null)) {
      return child;
    }
    return PopScope(
      canPop: ModalRoute.of(context)?.isFirst == false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || (onBack?.call() ?? false)) return;
        if (parent != null) return context.go(parent!);
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
              duration: Duration(seconds: 2),
              content: Text('Use your Home button to leave OrphanJelly.')));
      },
      child: child,
    );
  }
}
