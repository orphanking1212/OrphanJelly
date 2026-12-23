import 'dart:math';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../browser.dart';
import '../platform.dart';
import '../theme/orphan_config.dart';

/// Who this install is, as the Jellyfin server sees it. One shared id for
/// every device would make phone, PC and TV look like a single client.
class DeviceIdentity {
  static String id = 'orphanjelly-unknown';
  static String name = 'OrphanJelly';

  /// Android TV and Fire TV, which are driven by a remote.
  static bool isTv = false;

  static String get authHeader =>
      'MediaBrowser Client="OrphanJelly", Device="$name", DeviceId="$id", Version="$kAppVersion"';

  static String _clean(String s) =>
      s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').replaceAll(RegExp(r'["\\,]'), '').trim();

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var saved = prefs.getString('device_id');
      if (saved == null || saved.isEmpty) {
        final r = Random.secure();
        saved = 'orphanjelly-' +
            List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
        await prefs.setString('device_id', saved);
      }
      id = saved;
    } catch (_) {}
    try {
      final info = DeviceInfoPlugin();
      String n = '';
      if (kIsWeb) {
        n = browserName;
      } else if (Platform.isAndroid) {
        final android = await info.androidInfo;
        n = android.model;
        isTv = android.systemFeatures.any((f) =>
            f == 'android.software.leanback' || f == 'amazon.hardware.fire_tv');
      } else if (Platform.isIOS) {
        n = (await info.iosInfo).name;
      } else if (Platform.isWindows) {
        n = (await info.windowsInfo).computerName;
      } else if (Platform.isMacOS) {
        n = (await info.macOsInfo).computerName;
      } else if (Platform.isLinux) {
        n = (await info.linuxInfo).prettyName;
      }
      n = _clean(n);
      if (n.isNotEmpty) name = n;
    } catch (_) {}
  }
}
