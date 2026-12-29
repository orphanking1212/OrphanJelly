import 'package:flutter/widgets.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

/// Brightness and volume of the phone itself. What is chosen stays for the
/// whole app, through every episode, until the app is closed.
class DeviceLevels with WidgetsBindingObserver {
  static final _watch = DeviceLevels._();
  DeviceLevels._();

  static bool _started = false;

  /// Null: the phone decides.
  static double? _brightness;

  static void start() {
    if (_started) return;
    _started = true;
    VolumeController.instance.showSystemUI = false;
    WidgetsBinding.instance.addObserver(_watch);
  }

  static Future<double> brightness() async {
    try {
      return _brightness ?? await ScreenBrightness.instance.application;
    } catch (_) {
      return _brightness ?? .5;
    }
  }

  static Future<double> volume() async {
    try {
      return await VolumeController.instance.getVolume();
    } catch (_) {
      return .5;
    }
  }

  static void setBrightness(double v) {
    _brightness = v;
    ScreenBrightness.instance
        .setApplicationScreenBrightness(v)
        .catchError((_) {});
  }

  /// Back to the phone's own brightness.
  static void freeBrightness() {
    _brightness = null;
    ScreenBrightness.instance
        .resetApplicationScreenBrightness()
        .catchError((_) {});
  }

  static void setVolume(double v) =>
      VolumeController.instance.setVolume(v).catchError((_) {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Some phones forget it while another app is in front.
    final b = _brightness;
    if (state == AppLifecycleState.resumed && b != null) setBrightness(b);
  }
}
