import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';

/// Group watching through Jellyfin's SyncPlay.
class SyncPlay {
  /// Name of the joined group, or null.
  static final group = ValueNotifier<String?>(null);
  static bool get active => group.value != null;

  /// Set by the player page while it is open.
  static Future<void> Function(String command, int ticks)? player;

  /// Set by the receiver connection: open the player on an item.
  static Future<void> Function(String itemId, int ticks)? open;

  static Session? _session;
  static String _entry = ''; // the group's current playlist entry
  static Duration _offset = Duration.zero; // server clock minus ours
  static Timer? _due;

  static void attach(Session? s) {
    _session = s;
    _reset();
  }

  static void _reset() {
    _due?.cancel();
    _entry = '';
    group.value = null;
  }

  static Dio _dio() {
    final s = _session!;
    return Dio(BaseOptions(
      baseUrl: s.baseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: {
        'Authorization': '${DeviceIdentity.authHeader}, Token="${s.token}"'
      },
    ));
  }

  static Future<void> _post(String path, [Map<String, dynamic>? body]) =>
      _dio().post('/SyncPlay/$path', data: body);

  static Future<List<Map<String, dynamic>>> groups() async =>
      ((await _dio().get('/SyncPlay/List')).data as List)
          .cast<Map<String, dynamic>>();

  static Future<void> create(String name) async {
    await _syncClock();
    await _post('New', {'GroupName': name});
  }

  static Future<void> join(String id) async {
    await _syncClock();
    await _post('Join', {'GroupId': id});
  }

  static Future<void> leave() async {
    _reset();
    try {
      await _post('Leave');
    } catch (_) {}
  }

  static Future<void> playItem(String itemId, int ticks) =>
      _post('SetNewQueue', {
        'PlayingQueue': [itemId],
        'PlayingItemPosition': 0,
        'StartPositionTicks': ticks,
      });

  // Requests: the server answers every member with a timed command.
  static Future<void> pause() => _quiet('Pause');
  static Future<void> unpause() => _quiet('Unpause');
  static Future<void> seek(int ticks) =>
      _quiet('Seek', {'PositionTicks': ticks});
  static Future<void> ready(int ticks, bool playing) =>
      _quiet('Ready', _state(ticks, playing));
  static Future<void> buffering(int ticks, bool playing) =>
      _quiet('Buffering', _state(ticks, playing));

  static Future<void> _quiet(String path, [Map<String, dynamic>? body]) async {
    if (!active) return;
    try {
      await _post(path, body);
    } catch (e) {
      debugPrint('SyncPlay $path failed: $e');
    }
  }

  static Map<String, dynamic> _state(int ticks, bool playing) => {
        'When': DateTime.now().toUtc().add(_offset).toIso8601String(),
        'PositionTicks': ticks,
        'IsPlaying': playing,
        'PlaylistItemId': _entry,
      };

  static Future<void> _syncClock() async {
    try {
      final t0 = DateTime.now().toUtc();
      final d = (await _dio().get('/GetUtcTime')).data;
      final t3 = DateTime.now().toUtc();
      final t1 = DateTime.parse(d['RequestReceptionTime'] as String);
      final t2 = DateTime.parse(d['ResponseTransmissionTime'] as String);
      _offset = Duration(
          microseconds: (t1.difference(t0).inMicroseconds +
                  t2.difference(t3).inMicroseconds) ~/
              2);
    } catch (_) {}
  }

  static Future<void> handle(String type, dynamic data) async {
    if (type == 'SyncPlayCommand') {
      _command(data);
    } else if (type == 'SyncPlayGroupUpdate') {
      final kind = data['Type'];
      final d = data['Data'];
      if (kind == 'GroupJoined') {
        group.value = d['GroupName'] as String;
      } else if (kind == 'GroupLeft' || kind == 'NotInGroup') {
        _reset();
      } else if (kind == 'PlayQueue') {
        final list = d['Playlist'] as List;
        final i = (d['PlayingItemIndex'] as num).toInt();
        if (i < 0 || i >= list.length) return;
        final entry = list[i]['PlaylistItemId'] as String;
        if (entry == _entry) return;
        _entry = entry;
        _due?.cancel();
        await open?.call(list[i]['ItemId'] as String,
            (d['StartPositionTicks'] as num?)?.toInt() ?? 0);
      }
    }
  }

  static void _command(dynamic c) {
    final name = c['Command'] as String;
    var ticks = (c['PositionTicks'] as num?)?.toInt() ?? 0;
    final at = DateTime.parse(c['When'] as String).subtract(_offset);
    var wait = at.difference(DateTime.now().toUtc());
    if (wait.isNegative) {
      if (name == 'Unpause') ticks -= wait.inMicroseconds * 10; // catch up
      wait = Duration.zero;
    }
    _due?.cancel();
    _due = Timer(wait, () => player?.call(name, ticks));
  }
}
