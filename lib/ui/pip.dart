import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show WindowManager, NativeSizeToSize, SizeToNative;
import '../core/platform.dart';

/// Picture in picture outside the app. Android uses the system window, with
/// its own rewind, play and forward buttons. Desktop shrinks the app window
/// and keeps it on top. The small player inside the app is PlayerHost's.
class Pip {
  static const _channel = MethodChannel('orphanjelly/pip');
  static final active = ValueNotifier<bool>(false);
  static bool supported = false;
  static Size? _size;

  static Future<void> init({
    required Future<void> Function() onClosed,
    required void Function(String action) onAction,
  }) async {
    if (Platform.isIOS || kIsWeb) return;
    if (!Platform.isAndroid) {
      supported = true;
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') active.value = call.arguments == true;
      if (call.method == 'closed') await onClosed();
      if (call.method == 'action') onAction('${call.arguments}');
    });
    try {
      supported = await _channel.invokeMethod<bool>('supported') ?? false;
    } catch (_) {}
  }

  /// Keeps the system window's play button right, and with [auto] opens the
  /// window by itself when the app is left while something is playing.
  static Future<void> update({required bool playing, required bool auto}) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('update', {'playing': playing, 'auto': auto});
    } catch (_) {}
  }

  static Future<void> enter() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('enter');
        return;
      }
      final window = WindowManager.instance.getCurrent();
      if (window == null) return;
      window.isFullScreen = false;
      _size = window.size.toSize();
      window.isAlwaysOnTop = true;
      window.setSize(const Size(480, 270).toNative(), false);
      active.value = true;
    } catch (e) {
      debugPrint('[JL] picture in picture: $e');
    }
  }

  static void exit() {
    if (Platform.isAndroid || Platform.isIOS || !active.value) return;
    final window = WindowManager.instance.getCurrent();
    window?.isAlwaysOnTop = false;
    final size = _size;
    if (size != null) window?.setSize(size.toNative(), false);
    active.value = false;
  }
}
