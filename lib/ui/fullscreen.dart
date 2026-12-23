import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import '../core/browser.dart';
import 'package:window_manager/window_manager.dart' show WindowManager;
import '../core/platform.dart';

final bool isMobile = Platform.isAndroid || Platform.isIOS;

/// Phones: hide the system bars and turn sideways. Desktop: the window.
void setFullscreen(bool on) {
  if (isMobile) {
    SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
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
