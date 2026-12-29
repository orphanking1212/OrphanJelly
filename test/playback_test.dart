import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/api/media_api.dart';
import 'package:orphanjelly/core/playback/auto_quality.dart';
import 'package:orphanjelly/core/playback/ending.dart';
import 'package:orphanjelly/core/playback/watch_state.dart';
import 'package:orphanjelly/core/providers/media_providers.dart';
import 'package:orphanjelly/core/shuffle.dart';
import 'package:shared_preferences/shared_preferences.dart';

Duration s(num n) => Duration(milliseconds: (n * 1000).round());

MediaItem ep(String id, int season, [int? number]) => MediaItem.fromJson({
      'Id': id,
      'Name': id,
      'Type': 'Episode',
      'SeriesId': 'show',
      'ParentIndexNumber': season,
      'IndexNumber': number,
    });

class _Api extends MediaApi {
  final List<String> saved = [];
  bool online = false;
  @override
  Future<bool> savePlace(Session s, String id, int ticks, DateTime when) async {
    if (!online) throw StateError('offline');
    saved.add('$id $ticks');
    return true;
  }
}

void main() {
  group('automatic quality', () {
    test('starts with what the line carries', () {
      expect(AutoQuality.startFor(8000000, 50000000), 0);
      expect(AutoQuality.startFor(30000000, 15000000), 10000000);
      expect(AutoQuality.startFor(30000000, 500000), 1000000);
      expect(AutoQuality.startFor(30000000, null), 0);
      expect(AutoQuality.startFor(0, 6000000), 4000000);
    });

    test('goes down when the picture stops twice, not after a jump', () {
      final a = AutoQuality(fileBitrate: 12000000, speed: 40000000);
      expect(a.bitrate, 0);
      QualityMove at(int t, bool waiting) =>
          a.sample(clock: s(t), waiting: waiting);
      a.jumped(s(10));
      expect(at(12, true), QualityMove.none);
      expect(at(14, true), QualityMove.none);
      expect(at(20, false), QualityMove.none);
      expect(at(22, true), QualityMove.none);
      expect(at(24, false), QualityMove.none);
      expect(at(26, true), QualityMove.lower);
      expect(a.bitrate, 8000000);
    });

    test('goes up again after a calm while, and only with room', () {
      final a = AutoQuality(fileBitrate: 12000000, speed: 6000000);
      expect(a.bitrate, 4000000);
      var asked = 0;
      for (var t = 10; t < 200; t += 2) {
        if (a.sample(clock: s(t), waiting: false, ahead: 40) ==
            QualityMove.tryHigher) {
          asked++;
          if (asked == 1) {
            expect(a.raise(s(t), 9000000), isFalse);
            expect(a.raise(s(t), 40000000), isTrue);
          }
        }
      }
      expect(asked, 1);
      expect(a.bitrate, 8000000);
    });

    test('a slow device loses the polish first', () {
      final a = AutoQuality(fileBitrate: 5000000, speed: 90000000);
      final moves = [
        for (var t = 10; t < 40; t += 2)
          a.sample(clock: s(t), waiting: false, ahead: 30, drops: t * 10),
      ].where((m) => m != QualityMove.none);
      expect(moves.first, QualityMove.polishOff);
      expect(moves.elementAt(1), QualityMove.lower);
    });

    test('a polish chosen by hand is never switched off', () {
      final a = AutoQuality(fileBitrate: 5000000, speed: 90000000);
      final moves = [
        for (var t = 10; t < 40; t += 2)
          a.sample(clock: s(t), waiting: false, ahead: 30, drops: t * 10, polishChosen: true),
      ].where((m) => m != QualityMove.none);
      expect(moves.first, QualityMove.lower);
      expect(moves, isNot(contains(QualityMove.polishOff)));
    });
  });

  test('a broken connection is not the end of the film', () {
    expect(reallyEnded(s(600), s(2700)), isFalse);
    expect(reallyEnded(s(2690), s(2700)), isTrue);
    expect(reallyEnded(s(5), s(30)), isFalse);
    expect(reallyEnded(s(29), s(30)), isTrue);
  });

  test('a chosen level is delivered, not only allowed', () {
    final u = Uri.parse(MediaApi.atBitrate(
        'http://x/videos/1/master.m3u8?VideoBitrate=9&videobitrate=8&a=1&AllowVideoStreamCopy=true',
        2000000));
    expect(u.queryParameters['VideoBitrate'], '1808000');
    expect(u.queryParameters['MaxHeight'], '480');
    expect(u.queryParameters['MaxWidth'], '853');
    expect(u.queryParameters['AllowVideoStreamCopy'], 'false');
    expect(u.queryParameters['a'], '1');
    expect(u.queryParameters.containsKey('videobitrate'), isFalse);
  });

  test('previous and next follow the order of the server', () {
    final all = [
      ep('sp1', 0, 1), ep('a', 1, 1), ep('b', 1), ep('b', 1), //
      ep('c', 1, 3), ep('sp2', 0, 2), ep('d', 2, 1),
    ];
    (String?, String?) around(MediaItem e) {
      final n = MediaApi.episodeNeighbours(all, e);
      return (n.previous?.id, n.next?.id);
    }

    expect(around(ep('a', 1, 1)), (null, 'b'));
    expect(around(ep('b', 1)), ('a', 'c'));
    expect(around(ep('c', 1, 3)), ('b', 'd'));
    expect(around(ep('d', 2, 1)), ('c', null));
    expect(around(ep('sp1', 0, 1)), (null, 'sp2'));
    expect(around(ep('gone', 1, 9)), (null, null));
  });

  test('titles move at every start, but not in between', () {
    final list = [for (var i = 0; i < 40; i++) 'id$i'];
    String id(String x) => x;
    final a = Shuffle.of(list, id);
    expect(Shuffle.of(list.reversed, id), a);
    expect(a.toSet(), list.toSet());
    Shuffle.seed ^= 12345;
    expect(Shuffle.of(list, id), isNot(a));
    for (final keep in ['ContinueWatching', 'NextUp', 'MyList', 'Favorites']) {
      expect(keepsOrder(keep), isTrue, reason: keep);
    }
    for (final mix in ['LatestMovies', 'BecauseYouWatched', 'Genre']) {
      expect(keepsOrder(mix), isFalse, reason: mix);
    }
  });

  test('a place the server missed is handed over later', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    const me = Session(baseUrl: 'x', token: 't', userId: 'u', userName: 'n');
    const other = Session(baseUrl: 'x', token: 't', userId: 'v', userName: 'n');
    final api = _Api();
    await WatchState.keep(me, 'a', 5);
    await WatchState.keep(me, 'b', 7);
    await WatchState.keep(me, 'a', 9);
    await WatchState.saved('b');
    expect(await WatchState.flush(me, api), isFalse);
    api.online = true;
    expect(await WatchState.flush(other, api), isFalse);
    expect(await WatchState.flush(me, api), isTrue);
    expect(api.saved, ['a 9']);
    expect(await WatchState.flush(me, api), isFalse);
    expect(jsonEncode((await SharedPreferences.getInstance()).getKeys().toList()), '[]');
  });
}
