import 'package:dio/dio.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';

class CastTarget {
  final String sessionId;
  final String deviceName;
  final String client;
  const CastTarget(this.sessionId, this.deviceName, this.client);
}

class CastState {
  final bool hasItem;
  final bool paused;
  final int positionTicks;
  final String nowPlaying;
  final String itemId;
  const CastState(this.hasItem, this.paused, this.positionTicks, this.nowPlaying,
      [this.itemId = '']);
}

/// Plays on, and controls, other signed-in Jellyfin apps through the server.
class CastApi {
  Dio _dio(Session s) => Dio(BaseOptions(
        baseUrl: s.baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
        headers: {
          'Authorization':
              '${DeviceIdentity.authHeader}, Token="${s.token}"'
        },
      ));

  Future<List<Map<String, dynamic>>> _sessions(Session s) async {
    final r = await _dio(s)
        .get('/Sessions', queryParameters: {'controllableByUserId': s.userId});
    return (r.data as List).cast<Map<String, dynamic>>();
  }

  Future<List<CastTarget>> targets(Session s) async {
    final out = <CastTarget>[];
    for (final e in await _sessions(s)) {
      if (e['SupportsRemoteControl'] != true) continue;
      if (e['DeviceId'] == DeviceIdentity.id) continue;
      out.add(CastTarget(
        e['Id'] as String,
        (e['DeviceName'] ?? 'Unknown device') as String,
        (e['Client'] ?? '') as String,
      ));
    }
    return out;
  }

  Future<void> play(Session s, String sessionId, String itemId, int startTicks) =>
      _dio(s).post('/Sessions/$sessionId/Playing', queryParameters: {
        'playCommand': 'PlayNow',
        'itemIds': itemId,
        'startPositionTicks': startTicks,
      });

  Future<void> command(Session s, String sessionId, String name) =>
      _dio(s).post('/Sessions/$sessionId/Playing/$name');

  Future<void> seek(Session s, String sessionId, int ticks) =>
      _dio(s).post('/Sessions/$sessionId/Playing/Seek',
          queryParameters: {'seekPositionTicks': ticks < 0 ? 0 : ticks});

  Future<CastState?> state(Session s, String sessionId) async {
    for (final e in await _sessions(s)) {
      if (e['Id'] != sessionId) continue;
      final item = e['NowPlayingItem'] as Map<String, dynamic>?;
      final play = (e['PlayState'] as Map<String, dynamic>?) ?? const {};
      return CastState(
        item != null,
        play['IsPaused'] == true,
        (play['PositionTicks'] as num?)?.toInt() ?? 0,
        (item?['Name'] ?? '') as String,
        (item?['Id'] ?? '') as String,
      );
    }
    return null;
  }
}
