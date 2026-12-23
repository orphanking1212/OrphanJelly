import 'package:dio/dio.dart';
import 'cast_api.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';
import 'sync_play.dart';

/// What to play on a frame: the chosen video and, for an episode, the ones
/// after it.
class FrameQueue {
  final List<String> ids;
  final String title;
  final int startTicks;
  const FrameQueue(this.ids, this.title, this.startTicks);
}

/// Sends videos to Minecraft games running the WaterFrames add-on. To the
/// Jellyfin server such a game is one more device to play on.
class WaterFramesApi {
  /// The client name the add-on signs in with.
  static const client = 'WaterFrames';

  static const playable = {'Movie', 'Episode', 'Video', 'MusicVideo'};

  /// Things a frame can show. A series becomes its next episode.
  static bool canSend(String type) => playable.contains(type) || type == 'Series';

  final CastApi cast;
  final Duration wait;
  WaterFramesApi({CastApi? cast, this.wait = const Duration(seconds: 1)})
      : cast = cast ?? CastApi();

  Dio _dio(Session s) => Dio(BaseOptions(
        baseUrl: s.baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
        headers: {
          'Authorization': '${DeviceIdentity.authHeader}, Token="${s.token}"'
        },
      ));

  Future<List<CastTarget>> games(Session s) async => [
        for (final t in await cast.targets(s))
          if (t.client == client) t
      ];

  /// Looks up what [itemId] means for a frame. Without [startTicks] the saved
  /// place counts. Throws a [String] when there is nothing to play.
  Future<FrameQueue> queue(Session s, String itemId, {int? startTicks}) async {
    final dio = _dio(s);
    final user = {'userId': s.userId};
    var item = (await dio.get('/Items/$itemId', queryParameters: user)).data
        as Map<String, dynamic>;
    List<Map<String, dynamic>>? episodes;

    Future<List<Map<String, dynamic>>> items(
            String path, Map<String, dynamic> query) async =>
        ((await dio.get(path, queryParameters: {...user, ...query}))
                .data['Items'] as List)
            .cast<Map<String, dynamic>>();

    if (item['Type'] == 'Series') {
      episodes =
          await items('/Shows/$itemId/Episodes', {'isMissing': false});
      final next =
          await items('/Shows/NextUp', {'seriesId': itemId, 'limit': 1});
      final first = next.isNotEmpty
          ? next.first
          : episodes
              .where((e) => e['ParentIndexNumber'] != 0)
              .followedBy(episodes)
              .firstOrNull;
      if (first == null) throw 'This series has no episodes to play';
      item = first;
    } else if (!playable.contains(item['Type'])) {
      throw 'Choose a movie or an episode';
    }

    final id = item['Id'] as String;
    var ids = [id];
    final series = item['SeriesId'];
    if (item['Type'] == 'Episode' && series != null) {
      try {
        episodes ??= await items('/Shows/$series/Episodes', {'isMissing': false});
        ids = SyncPlay.episodesFrom(id, episodes);
      } catch (_) {
        // The chosen episode still plays without the ones after it.
      }
    }
    final name = '${item['Name'] ?? 'Video'}';
    final saved = (item['UserData']?['PlaybackPositionTicks'] as num?)?.toInt();
    return FrameQueue(
      ids,
      item['SeriesName'] == null ? name : '${item['SeriesName']} · $name',
      startTicks ?? saved ?? 0,
    );
  }

  /// Sends [q] and waits until the frame plays it. False when the game got
  /// the request but no frame started.
  Future<bool> send(Session s, CastTarget game, FrameQueue q) async {
    await cast.play(s, game.sessionId, q.ids.join(','), q.startTicks);
    for (var i = 0; i < 20; i++) {
      await Future.delayed(wait);
      try {
        final now = await cast.state(s, game.sessionId);
        // Something else may still be playing there from before.
        if (now != null && now.hasItem && sameItem(now.itemId, q.ids.first)) {
          return true;
        }
      } on DioException {
        // One missed answer says nothing about the frame.
      }
    }
    return false;
  }

  static bool sameItem(String a, String b) => _plain(a) == _plain(b);
  static String _plain(String id) => id.replaceAll('-', '').toLowerCase();
}
