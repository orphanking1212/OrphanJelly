import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/jellyfin_api.dart';
import '../models/server_profile.dart';
import '../storage/session_storage.dart';

final apiProvider = Provider<JellyfinApi>((ref) => JellyfinApi());
final sessionStorageProvider =
    Provider<SessionStorage>((ref) => SessionStorage());

// ---- saved server profiles ----
class ProfilesNotifier extends AsyncNotifier<List<ServerProfile>> {
  static const _key = 'server_profiles';

  @override
  Future<List<ServerProfile>> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    return raw
        .map((e) =>
            ServerProfile.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _save(List<ServerProfile> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _key, list.map((p) => jsonEncode(p.toJson())).toList());
    state = AsyncData(list);
  }

  Future<void> add(ServerProfile p) => _save([...(state.value ?? []), p]);
  Future<void> remove(String id) =>
      _save((state.value ?? []).where((p) => p.id != id).toList());
}

final profilesProvider =
    AsyncNotifierProvider<ProfilesNotifier, List<ServerProfile>>(
        ProfilesNotifier.new);

// ---- currently selected profile ----
class SelectedProfileNotifier extends Notifier<ServerProfile?> {
  @override
  ServerProfile? build() => null;
  void select(ServerProfile? p) => state = p;
}

final selectedProfileProvider =
    NotifierProvider<SelectedProfileNotifier, ServerProfile?>(
        SelectedProfileNotifier.new);

// ---- connection result ----
class ConnState {
  final bool loading;
  final ConnectionResult? result;
  final String? error;
  const ConnState({this.loading = false, this.result, this.error});
}

class ConnectionNotifier extends Notifier<ConnState> {
  @override
  ConnState build() => const ConnState();

  Future<void> connect(ServerProfile p, ConnMode mode) async {
    state = const ConnState(loading: true);
    try {
      final r = await ref.read(apiProvider).resolve(p, mode);
      state = ConnState(result: r);
    } catch (e) {
      state = ConnState(error: e.toString());
    }
  }

  void reset() => state = const ConnState();
}

final connectionProvider =
    NotifierProvider<ConnectionNotifier, ConnState>(ConnectionNotifier.new);

// ---- logged-in session (persisted in the system keyring) ----
class SessionNotifier extends Notifier<Session?> {
  @override
  Session? build() => null;

  void set(Session? s) {
    state = s;
    final storage = ref.read(sessionStorageProvider);
    if (s == null) {
      storage.clear();
      return;
    }
    final p = ref.read(selectedProfileProvider);
    if (p != null) storage.save(p, s.token, s.userId, s.userName);
  }
}

final sessionProvider =
    NotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

/// Looks for the server at its other address when [failed] stopped answering,
/// and moves the whole app there.
Future<String?> findServerAgain(ProviderContainer app, String failed) {
  final s = app.read(sessionProvider);
  final p = app.read(selectedProfileProvider);
  if (s == null || p == null) return Future.value();
  // Another request already found it.
  if (s.baseUrl != failed) return Future.value(s.baseUrl);
  return _looking ??= () async {
    try {
      final r = await app.read(apiProvider).resolve(p, ConnMode.auto);
      if (r.url == failed) return r.url;
      final now = app.read(sessionProvider);
      if (now == null || now.token != s.token) return null;
      app.read(sessionProvider.notifier).set(Session(
            baseUrl: r.url,
            token: s.token,
            userId: s.userId,
            userName: s.userName,
          ));
      return r.url;
    } catch (_) {
      return null;
    } finally {
      _looking = null;
    }
  }();
}

Future<String?>? _looking;

// ---- libraries for home screen ----
final librariesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return [];
  return ref.read(apiProvider).libraries(s);
});
