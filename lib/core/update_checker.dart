import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'browser.dart' show inShell;
import 'platform.dart';
import 'api/remote_control.dart';
import 'theme/orphan_config.dart';

/// Checks GitHub for a newer full release and offers the download.
class UpdateChecker {
  static const _latest =
      'https://api.github.com/repos/orphanking1212/OrphanJelly/releases/latest';
  static const _key = 'update_interval_hours';
  static int hours = 2; // 0 = automatic checks off
  static Timer? _timer;

  static void _schedule() {
    _timer?.cancel();
    _timer = hours == 0
        ? null
        : Timer.periodic(Duration(hours: hours), (_) => check());
  }

  static Future<void> setHours(int value) async {
    hours = value;
    _schedule();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, value);
  }
  static GoRouter? _router;
  static DateTime _last = DateTime(2000);
  static String? _offered;
  static AppLifecycleListener? _life;

  static void start(GoRouter router) {
    _router = router;
    Timer(const Duration(seconds: 10), () async {
      final prefs = await SharedPreferences.getInstance();
      hours = prefs.getInt(_key) ?? 2;
      _schedule();
      if (hours > 0) await check();
    });
    // Phones pause timers in the background.
    _life ??= AppLifecycleListener(onResume: () {
      if (hours > 0 &&
          DateTime.now().difference(_last) >= Duration(hours: hours)) {
        check();
      }
    });
  }

  static bool newer(String tag, String current) {
    List<int> parts(String v) => v
        .replaceFirst('v', '')
        .split(RegExp(r'[+-]'))
        .first
        .split('.')
        .map((x) => int.tryParse(x) ?? 0)
        .toList();
    final a = parts(tag), b = parts(current);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Returns a status line for the Settings button.
  static Future<String> check({bool manual = false}) async {
    // The page is whatever its owner put on their server.
    if (inShell) return 'Updates come from where you got the app';
    if (kIsWeb) return 'This page is updated by whoever runs your server';
    if (manual) _offered = null;
    // Never interrupt playback; the next check will catch it.
    if (RemoteControl.player != null) return 'Busy playing';
    try {
      final r = await Dio().get(_latest);
      _last = DateTime.now();
      final tag = '${r.data['tag_name']}';
      if (!newer(tag, kAppVersion)) return 'You are up to date';
      if (tag == _offered) return '$tag is available';

      final want = Platform.isAndroid
          ? 'Android'
          : Platform.isLinux
              // Its file must not say Linux: older apps on PCs would take it.
              ? (Abi.current() == Abi.linuxArm64 ? 'ARM64' : 'Linux')
              : Platform.isWindows
                  ? 'Windows'
                  : Platform.isMacOS
                      ? 'Mac'
                      : null;
      var url = '${r.data['html_url']}';
      for (final a in r.data['assets'] as List) {
        if (want != null && '${a['name']}'.contains(want)) {
          url = '${a['browser_download_url']}';
        }
      }

      final context = _router?.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return '$tag is available';
      _offered = tag;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('OrphanJelly $tag is available'),
          content: SelectableText(url),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Later'),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () {
                Navigator.pop(c);
                launchUrl(Uri.parse(url),
                    mode: LaunchMode.externalApplication);
              },
              child: const Text('Download'),
            ),
          ],
        ),
      );
      return '$tag is available';
    } catch (e) {
      debugPrint('[JL] update check failed: $e');
      return 'Could not check for updates';
    }
  }
}
