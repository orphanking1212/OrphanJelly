import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show WindowManager, NativeSizeToSize, SizeToNative;
import '../core/browser.dart';
import '../core/platform.dart';
import 'fullscreen.dart' show isMobile;

/// Picture in picture outside the app. Android uses the system window, with
/// its own rewind, play and forward buttons. Desktop shrinks the app window
/// and keeps it on top. iPhones and iPads hand the video to the system's own
/// player for as long as the window is open. The small player inside the app
/// is PlayerHost's.
class Pip {
  static const _channel = MethodChannel('orphanjelly/pip');
  static final active = ValueNotifier<bool>(false);
  static bool supported = false;
  static Size? _size;

  /// iPhone and iPad: the video is in the system's window, not in the app.
  static final away = ValueNotifier<bool>(false);
  static bool awayPaused = false;

  static Future<void> init({
    required Future<void> Function() onClosed,
    required void Function(String action) onAction,
    void Function(Duration at)? onAway,
    void Function(Duration at, bool play)? onBack,
  }) async {
    if (kIsWeb) {
      supported = browserHasPip;
      return;
    }
    if (!isMobile) {
      supported = true;
      return;
    }
    // Not offered on iPhone and iPad yet: in Apple's simulator the window never opened.
    if (Platform.isIOS) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') active.value = call.arguments == true;
      if (call.method == 'closed') await onClosed();
      if (call.method == 'action') onAction('${call.arguments}');
      if (call.method == 'away') {
        final m = call.arguments as Map;
        away.value = true;
        awayPaused = m['paused'] == true;
        onAway?.call(_time(m['at']));
      }
      if (call.method == 'back') {
        final m = call.arguments as Map;
        if (!away.value) return;
        away.value = false;
        onBack?.call(_time(m['at']), m['play'] == true);
      }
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

  static Duration _time(Object? seconds) =>
      Duration(milliseconds: ((seconds as num? ?? 0) * 1000).round());

  /// Play, pause and jumps from a phone or the server while [away].
  static Future<void> command(String name, Duration to) async {
    await _channel.invokeMethod(
        'command', {'name': name, 'at': to.inMilliseconds / 1000});
  }

  static Future<void> enter({String? url, Duration at = Duration.zero}) async {
    if (Platform.isIOS) {
      await _channel.invokeMethod(
          'enter', {'url': url, 'at': at.inMilliseconds / 1000});
      return;
    }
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
    if (Platform.isIOS && away.value) {
      away.value = false;
      _channel.invokeMethod('exit').catchError((_) => null);
    }
    if (isMobile || !active.value) return;
    final window = WindowManager.instance.getCurrent();
    window?.isAlwaysOnTop = false;
    final size = _size;
    if (size != null) window?.setSize(size.toNative(), false);
    active.value = false;
  }
}
