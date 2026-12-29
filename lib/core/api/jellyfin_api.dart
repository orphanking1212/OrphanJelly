import 'package:dio/dio.dart';
import 'device_identity.dart';
import '../models/server_profile.dart';
import 'retry.dart';

String get _client => DeviceIdentity.authHeader;

String normalizeUrl(String input) {
  var u = input.trim();
  if (u.isEmpty) return u;
  if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'http://$u';
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  return u;
}

enum ConnMode { auto, local, remote }

class ConnectionResult {
  final String url;
  final bool isLocal;
  final String serverName;
  final String version;
  const ConnectionResult({
    required this.url,
    required this.isLocal,
    required this.serverName,
    required this.version,
  });
}

class Session {
  final String baseUrl;
  final String token;
  final String userId;
  final String userName;
  const Session({
    required this.baseUrl,
    required this.token,
    required this.userId,
    required this.userName,
  });
}

class JellyfinApi {
  Dio _dio(Duration t) =>
      Dio(BaseOptions(connectTimeout: t, receiveTimeout: t));

  Future<ConnectionResult> _ping(
      String rawUrl, bool isLocal, Duration t) async {
    final base = normalizeUrl(rawUrl);
    final r = await _dio(t).get('$base/System/Info/Public');
    final d = r.data as Map<String, dynamic>;
    return ConnectionResult(
      url: base,
      isLocal: isLocal,
      serverName: (d['ServerName'] ?? 'Unknown') as String,
      version: (d['Version'] ?? '?') as String,
    );
  }

  Future<ConnectionResult> resolve(ServerProfile p, ConnMode mode) async {
    switch (mode) {
      case ConnMode.local:
        return _ping(p.localUrl, true, const Duration(seconds: 4));
      case ConnMode.remote:
        return _ping(p.remoteUrl, false, const Duration(seconds: 8));
      case ConnMode.auto:
        try {
          return await _ping(p.localUrl, true, const Duration(seconds: 2));
        } catch (_) {
          return _ping(p.remoteUrl, false, const Duration(seconds: 8));
        }
    }
  }

  Future<Session> login(String baseUrl, String user, String pw) async {
    final r = await _dio(const Duration(seconds: 10)).post(
      '$baseUrl/Users/AuthenticateByName',
      data: {'Username': user, 'Pw': pw},
      options: Options(headers: {'Authorization': _client}),
    );
    final d = r.data as Map<String, dynamic>;
    final u = d['User'] as Map<String, dynamic>;
    return Session(
      baseUrl: baseUrl,
      token: d['AccessToken'] as String,
      userId: u['Id'] as String,
      userName: u['Name'] as String,
    );
  }

  /// Whether [pw] is the password of the signed-in user. Asked as another
  /// device, because a second sign-in ends the first one of the same device.
  Future<bool> passwordIs(Session s, String pw) async {
    try {
      final asker = _client.replaceFirst('DeviceId="', 'DeviceId="pin-');
      final r = await _dio(const Duration(seconds: 10)).post(
        '${s.baseUrl}/Users/AuthenticateByName',
        data: {'Username': s.userName, 'Pw': pw},
        options: Options(headers: {'Authorization': asker}),
      );
      _dio(const Duration(seconds: 10))
          .post('${s.baseUrl}/Sessions/Logout',
              options: Options(headers: {'Authorization': '$asker, Token="${r.data['AccessToken']}"'}))
          .ignore();
      return r.data['User']['Id'] == s.userId;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> libraries(Session s) async {
    final dio = _dio(const Duration(seconds: 10))
      ..options.baseUrl = s.baseUrl;
    dio.interceptors.add(RetryReads(dio));
    final r = await dio.get(
      '/UserViews',
      queryParameters: {'userId': s.userId},
      options: Options(
        headers: {'Authorization': '$_client, Token="${s.token}"'},
      ),
    );
    final items = (r.data as Map<String, dynamic>)['Items'] as List;
    return items.cast<Map<String, dynamic>>();
  }
}
