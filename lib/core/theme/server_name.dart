import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_providers.dart';

/// The connected server's own name, cached for offline launches.
/// Null until a server has been chosen.
final serverNameProvider = FutureProvider<String?>((ref) async {
  final session = ref.watch(sessionProvider);
  final profile = ref.watch(selectedProfileProvider);
  final url = [session?.baseUrl, profile?.remoteUrl, profile?.localUrl]
      .map((u) => (u ?? '').trim().replaceAll(RegExp(r'/+$'), ''))
      .firstWhere((u) => u.isNotEmpty, orElse: () => '');
  if (url.isEmpty) return null;

  final prefs = await SharedPreferences.getInstance();
  final key = 'server_name_$url';
  try {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 6),
    ));
    final r = await dio.get('$url/System/Info/Public');
    final name = (r.data is Map ? r.data['ServerName'] : null) as String?;
    if (name != null && name.trim().isNotEmpty) {
      await prefs.setString(key, name.trim());
      return name.trim();
    }
  } catch (_) {}
  return prefs.getString(key);
});
