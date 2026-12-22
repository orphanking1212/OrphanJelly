import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show WindowManager, NativeSizeToSize, SizeToNative;

/// Android uses the system window. Desktop shrinks the app and keeps it on top.
class Pip {
  static const _channel = MethodChannel('orphanjelly/pip');
  static final active = ValueNotifier<bool>(false);
  static bool supported = false;
  static Size? _size;

  static Future<void> init({required Future<void> Function() onClosed}) async {
    if (Platform.isIOS) return;
    if (!Platform.isAndroid) {
      supported = true;
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') active.value = call.arguments == true;
      if (call.method == 'closed') await onClosed();
    });
    try {
      supported = await _channel.invokeMethod<bool>('supported') ?? false;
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
