import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/server_profile.dart';

class StoredSession {
  final ServerProfile profile;
  final String token;
  final String userId;
  final String userName;
  const StoredSession({
    required this.profile,
    required this.token,
    required this.userId,
    required this.userName,
  });
}

/// Stores the login token in the system keyring (KDE Wallet / libsecret).
/// Every call is wrapped so a missing keyring never crashes the app.
/// Browsers have no keyring, and only offer encryption on https pages, so
/// there it is kept the way Jellyfin's own web page keeps it.
class SessionStorage {
  static const _key = 'orphanjelly_session';
  // The newer Mac keychain only opens for apps signed with a paid Apple account;
  // without this the sign-in would be forgotten at every start.
  final FlutterSecureStorage _store = FlutterSecureStorage(
      mOptions: const MacOsOptions(usesDataProtectionKeychain: false));

  Future<void> _write(String value) async => kIsWeb
      ? (await SharedPreferences.getInstance()).setString(_key, value)
      : _store.write(key: _key, value: value);

  Future<void> save(ServerProfile profile, String token, String userId,
      String userName) async {
    try {
      await _write(jsonEncode({
          'profile': profile.toJson(),
          'token': token,
          'userId': userId,
          'userName': userName,
        }));
    } catch (_) {}
  }

  Future<StoredSession?> load() async {
    try {
      final raw = kIsWeb
          ? (await SharedPreferences.getInstance()).getString(_key)
          : await _store.read(key: _key);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return StoredSession(
        profile: ServerProfile.fromJson(m['profile'] as Map<String, dynamic>),
        token: m['token'] as String,
        userId: m['userId'] as String,
        userName: m['userName'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      kIsWeb
          ? await (await SharedPreferences.getInstance()).remove(_key)
          : await _store.delete(key: _key);
    } catch (_) {}
  }
}
