import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
class SessionStorage {
  static const _key = 'jellylinux_session';
  final FlutterSecureStorage _store = FlutterSecureStorage();

  Future<void> save(
      ServerProfile profile, String token, String userId, String userName) async {
    try {
      await _store.write(
        key: _key,
        value: jsonEncode({
          'profile': profile.toJson(),
          'token': token,
          'userId': userId,
          'userName': userName,
        }),
      );
    } catch (_) {}
  }

  Future<StoredSession?> load() async {
    try {
      final raw = await _store.read(key: _key);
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
      await _store.delete(key: _key);
    } catch (_) {}
  }
}
