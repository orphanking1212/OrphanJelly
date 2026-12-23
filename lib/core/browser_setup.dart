import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/server_profile.dart';
import 'providers/app_providers.dart';

/// Where the helper offers Seerr, filled in for people but never forced.
String helperSeerr = '';

/// The browser version is served by a Jellyfin server or by the helper, so it
/// can fill in the addresses that people have to type elsewhere.
Future<void> browserSetup(ProviderContainer app) async {
  if (!kIsWeb) return;
  try {
    final page = Uri.base.removeFragment().toString();
    var jellyfin = page.contains('/web/')
        ? page.substring(0, page.lastIndexOf('/web/'))
        : '';
    var seerr = false;
    try {
      final r = await Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4)))
          .get('${Uri.base.resolve('../helper.json')}');
      if (r.data is Map) {
        final given = '${r.data['jellyfin'] ?? ''}';
        if (given.isNotEmpty) jellyfin = given;
        seerr = r.data['seerr'] == true;
      }
    } catch (_) {}

    if (jellyfin.isNotEmpty &&
        (await app.read(profilesProvider.future)).isEmpty) {
      await app.read(profilesProvider.notifier).add(ServerProfile(
          id: 'here', name: 'Jellyfin', localUrl: jellyfin, remoteUrl: ''));
    }
    if (seerr) helperSeerr = '${Uri.base.resolve('../seerr')}';
  } catch (e) {
    debugPrint('browser setup: $e');
  }
}
