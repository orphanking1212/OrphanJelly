import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import '../core/browser.dart';
import 'package:window_manager/window_manager.dart' show WindowManager;
import '../core/platform.dart';

final bool isMobile = Platform.isAndroid || Platform.isIOS;

bool _sideways = false;
Timer? _upright;

/// Phones: hide the system bars and turn sideways. Desktop: the window.
void setFullscreen(bool on) {
  if (isMobile) {
    SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    _upright?.cancel();
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final phone = view != null &&
        view.physicalSize.shortestSide / view.devicePixelRatio < 600;
    if (Platform.isIOS && phone && !on && _sideways) {
      // An iPhone stays on its side when it is merely allowed to turn back,
      // so it is told to, and may turn freely again once it stands.
      _sideways = false;
      SystemChrome.setPreferredOrientations(
          const [DeviceOrientation.portraitUp]);
      // Let go too early, halfway through the turn, it swings back on its side.
      var upright = 0, waited = 0;
      _upright = Timer.periodic(const Duration(milliseconds: 250), (timer) {
        upright = view.physicalSize.height > view.physicalSize.width
            ? upright + 1
            : 0;
        if (upright < 8 && ++waited < 60) return;
        timer.cancel();
        SystemChrome.setPreferredOrientations(const []);
      });
      return;
    }
    _sideways = on;
    SystemChrome.setPreferredOrientations(on
        ? const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : const []);
    return;
  }
  if (kIsWeb) return browserFullscreen(on);
  try {
    WindowManager.instance.getCurrent()?.isFullScreen = on;
  } catch (_) {}
}
