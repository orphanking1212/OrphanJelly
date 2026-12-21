import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';
import 'sync_play.dart';

/// Makes this install a cast target: stays connected to the server and obeys
/// play, pause, seek and stop sent from another device.
class RemoteControl {
  /// Set by the player page while it is open.
  static Future<void> Function(String command, int ticks)? player;

  /// Set by the app: open the player on an item.
  static void Function(String itemId, String title, int ticks)? open;

  static WebSocket? _socket;
  static Timer? _alive;
  static int _generation = 0;

  static void attach(Session? s) {
    final g = ++_generation;
    SyncPlay.attach(s);
    SyncPlay.open = (id, ticks) async {
      if (s != null) await _play(s, id, ticks);
    };
    _alive?.cancel();
    _socket?.close();
    _socket = null;
    if (s != null) _run(s, g);
  }

  static Dio _dio(Session s) => Dio(BaseOptions(
        baseUrl: s.baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
        headers: {
          'Authorization': '${DeviceIdentity.authHeader}, Token="${s.token}"'
        },
      ));

  /// Connects, and reconnects for as long as this sign-in is current.
  static Future<void> _run(Session s, int g) async {
    while (g == _generation) {
      try {
        final url = '${s.baseUrl.replaceFirst('http', 'ws')}/socket'
            '?deviceId=${DeviceIdentity.id}';
        final ws = await WebSocket.connect(url, headers: {
          'Authorization': '${DeviceIdentity.authHeader}, Token="${s.token}"'
        }).timeout(const Duration(seconds: 10));
        if (g != _generation) {
          ws.close();
          return;
        }
        _socket = ws;
        await _dio(s).post('/Sessions/Capabilities/Full', data: {
          'PlayableMediaTypes': ['Video'],
          'SupportedCommands': ['PlayState'],
          'SupportsMediaControl': true,
        });
        _alive?.cancel();
        _alive = Timer.periodic(const Duration(seconds: 25), (_) {
          try {
            ws.add(jsonEncode({'MessageType': 'KeepAlive'}));
          } catch (_) {}
        });
        await for (final raw in ws) {
          if (g != _generation) break;
          try {
            await _handle(s, jsonDecode(raw as String));
          } catch (_) {}
        }
      } catch (_) {}
      if (g != _generation) return;
      _alive?.cancel();
      await Future.delayed(const Duration(seconds: 5));
    }
  }

  static Future<void> _play(Session s, String id, int ticks) async {
      var title = 'Casting';
      try {
        final r = await _dio(s)
            .get('/Items/$id', queryParameters: {'userId': s.userId});
        title = r.data['Name'] as String;
      } catch (_) {}
      open?.call(
          id, title, ticks);
  }

  static Future<void> _handle(Session s, dynamic m) async {
    final data = m['Data'];
    if ('${m['MessageType']}'.startsWith('SyncPlay')) {
      await SyncPlay.handle(m['MessageType'] as String, data);
    } else if (m['MessageType'] == 'Play') {
      final ids = data['ItemIds'] as List;
      final id = ids[(data['StartIndex'] as num?)?.toInt() ?? 0] as String;
      await _play(
          s, id, (data['StartPositionTicks'] as num?)?.toInt() ?? 0);
    } else if (m['MessageType'] == 'Playstate') {
      await player?.call(data['Command'] as String,
          (data['SeekPositionTicks'] as num?)?.toInt() ?? 0);
    }
  }
}
