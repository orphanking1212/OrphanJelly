import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api/remote_control.dart';
import 'theme/orphan_config.dart';

/// Checks GitHub for a newer full release and offers the download.
class UpdateChecker {
  static const _latest =
      'https://api.github.com/repos/orphanking1212/OrphanJelly/releases/latest';
  static const _every = Duration(hours: 2);
  static GoRouter? _router;
  static DateTime _last = DateTime(2000);
  static String? _offered;
  static AppLifecycleListener? _life;

  static void start(GoRouter router) {
    _router = router;
    Timer(const Duration(seconds: 10), check);
    Timer.periodic(_every, (_) => check());
    // Phones pause timers in the background.
    _life ??= AppLifecycleListener(onResume: () {
      if (DateTime.now().difference(_last) >= _every) check();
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

  static Future<void> check() async {
    // Never interrupt playback; the next check will catch it.
    if (RemoteControl.player != null) return;
    try {
      final r = await Dio().get(_latest);
      _last = DateTime.now();
      final tag = '${r.data['tag_name']}';
      if (tag == _offered || !newer(tag, kAppVersion)) return;

      final want = Platform.isAndroid
          ? 'Android'
          : Platform.isLinux
              ? 'Linux'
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
      if (context == null || !context.mounted) return;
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
    } catch (e) {
      debugPrint('[JL] update check failed: $e');
    }
  }
}
