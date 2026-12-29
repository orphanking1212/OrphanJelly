import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/jellyfin_api.dart';
import '../api/media_api.dart';

/// Where watching stopped, kept on this device until the server has confirmed
/// it. A lost connection or a closed app then costs nothing.
class WatchState {
  static const _key = 'unsaved_places';

  static Map<String, dynamic> _read(SharedPreferences prefs) {
    try {
      return jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> keep(Session s, String itemId, int ticks) async {
    final prefs = await SharedPreferences.getInstance();
    final all = _read(prefs);
    all[itemId] = {
      'user': s.userId,
      'ticks': ticks,
      'at': DateTime.now().toUtc().toIso8601String(),
    };
    await prefs.setString(_key, jsonEncode(all));
  }

  /// The server knows about [itemId] now.
  static Future<void> saved(String itemId) async {
    final prefs = await SharedPreferences.getInstance();
    final all = _read(prefs);
    if (all.remove(itemId) == null) return;
    all.isEmpty
        ? await prefs.remove(_key)
        : await prefs.setString(_key, jsonEncode(all));
  }

  /// Hands over what the server never heard of. True when something changed.
  static Future<bool> flush(Session s, MediaApi api) async {
    final all = _read(await SharedPreferences.getInstance());
    var changed = false;
    for (final e in all.entries) {
      try {
        final kept = e.value as Map;
        if (kept['user'] != s.userId) continue;
        if (await api.savePlace(s, e.key, (kept['ticks'] as num).toInt(),
            DateTime.parse('${kept['at']}'))) {
          changed = true;
        }
        await saved(e.key);
      } catch (_) {
        // Still no connection: next time.
      }
    }
    return changed;
  }
}
