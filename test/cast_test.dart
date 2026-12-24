import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/active_cast.dart';
import 'package:orphanjelly/core/api/cast_receivers.dart';
import 'package:orphanjelly/core/api/cast_urls.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/api/sync_play.dart';
import 'package:orphanjelly/core/downloads.dart';

const _session = Session(
    baseUrl: 'http://192.168.1.10:8096',
    token: 't',
    userId: 'u',
    userName: 'n');

const _installed = '<apps><app id="dev" version="0.6.3">OrphanJelly</app></apps>';

/// Answers like a Roku, and like our channel once it has been launched.
class _FakeRoku {
  late final HttpServer server;
  String apps = _installed;
  String power = 'PowerOn';
  List<Map<String, dynamic>> statuses = [];
  final launches = <Map<String, String>>[];
  final keys = <String>[];
  int failLaunches = 0;
  String player = 'close';
  bool hearsInput = true, hearsBridge = true;

  /// Roku's "Limited" control: only launches get through.
  bool limited = false;
  String? _control;
  final heard = <String>[];

  String get host => 'http://127.0.0.1:${server.port}';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final path = req.uri.path;
      var code = 200, body = '';
      if (limited &&
          !path.startsWith('/launch/') &&
          path != '/query/device-info' &&
          path != '/query/active-app') {
        req.response.statusCode = 403;
        await req.response.close();
        return;
      }
      if (path == '/query/apps') body = apps;
      if (path == '/query/device-info') {
        body = '<device-info><power-mode>$power</power-mode></device-info>';
      }
      if (path == '/query/media-player') {
        body = '<player state="$player"><position>${position * 1000} ms</position></player>';
      }
      if (path == '/input' && hearsInput) {
        obey('input', req.uri.queryParameters);
      }
      if (path.startsWith('/keypress/')) keys.add(path.split('/').last);
      if (path == '/launch/dev') {
        if (failLaunches-- > 0) {
          code = 503;
        } else {
          launches.add(req.uri.queryParameters);
          _control = req.uri.queryParameters['ojControl'];
          _report(_control);
        }
      }
      req.response.statusCode = code;
      req.response.write(body);
      await req.response.close();
    });
  }

  int position = 1;
  void obey(String way, Map<String, String> c) {
    heard.add('$way ${c['cmd']}${c['at'] == null ? '' : ' ${c['at']}'}');
    switch (c['cmd']) {
      case 'pause':
        player = 'pause';
      case 'resume':
        player = 'play';
      case 'seek':
        position = int.parse(c['at']!);
      default:
        player = 'close';
    }
  }

  /// One round of what the channel does every second or so.
  Future<void> collect() async {
    final c = HttpClient();
    try {
      final r = await c.get(
          '127.0.0.1', Uri.parse(_control!).port, '/poll?since=0');
      final text = await utf8.decoder.bind(await r.close()).join();
      for (final x in jsonDecode(text)['commands'] as List) {
        if (!hearsBridge) continue;
        obey('bridge', {for (final e in (x as Map).entries) '${e.key}': '${e.value}'});
      }
    } finally {
      c.close();
    }
  }

  Future<void> _report(String? control) async {
    if (control == null) return;
    final port = Uri.parse(control).port;
    for (final s in statuses) {
      final c = HttpClient();
      final r = await c.post('127.0.0.1', port, '/status');
      r.write(jsonEncode(s));
      await (await r.close()).drain<void>();
      c.close();
    }
  }
}

class _FakeReceiver extends CastReceiver {
  RemoteStatus? next = const RemoteStatus(false, 50);
  int starts = 0;
  @override
  String get name => 'TV';
  @override
  String get kind => 'Fake';
  @override
  String get address => '';
  @override
  Future<void> start(Session s, String i, String t, int ticks) async =>
      starts++;
  @override
  Future<void> togglePause(bool p) async => asked.add(p ? 'play' : 'pause');
  @override
  Future<void> skip(int s, int t) async {
    asked.add('at ${t ~/ 10000000 + s}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  final asked = <String>[];
  @override
  Future<void> stop() async {}
  @override
  Future<RemoteStatus?> status() async => next;
}

void main() {
  group('Roku cast', () {
    late _FakeRoku roku;
    late RokuReceiver rx;
    setUp(() async {
      roku = _FakeRoku();
      await roku.start();
      rx = RokuReceiver(roku.host, 'Den', '127.0.0.1');
    });
    tearDown(() async {
      await rx.close();
      await roku.server.close(force: true);
    });

    test('starts with the chosen tracks and reads the position', () async {
      roku.statuses = [
        {'state': 'play', 'position': 12.5, 'paused': false}
      ];
      rx.audioIndex = 2;
      rx.subtitleIndex = 5;
      await rx.start(_session, 'item', 'Film', 0);
      final url = Uri.parse(roku.launches.single['url']!);
      expect(url.queryParameters['AudioStreamIndex'], '2');
      expect(url.queryParameters['SubtitleStreamIndex'], '5');
      expect(roku.launches.single['ojUser'], 'u');
      expect((await rx.status())!.positionTicks, 125000000);
    });

    test('a failed launch is tried again', () async {
      roku.failLaunches = 1;
      roku.statuses = [
        {'state': 'play', 'position': 1}
      ];
      await rx.start(_session, 'item', 'Film', 0);
      expect(roku.launches, hasLength(1));
    });

    test('says when the channel is missing, without launching', () async {
      roku.apps = '<apps><app id="12">Netflix</app></apps>';
      await expectLater(rx.start(_session, 'i', 'F', 0),
          throwsA(contains('not installed')));
      expect(roku.launches, isEmpty);
    });

    test('passes on the reason when the TV gives up', () async {
      roku.statuses = [
        {'state': 'error', 'error': 'codec trouble'}
      ];
      await expectLater(
          rx.start(_session, 'i', 'F', 0), throwsA(contains('codec trouble')));
    });

    group('stop', () {
      setUp(() async {
        roku.apps = _installed.replaceFirst('0.6.3', '1.0.1');
        roku.statuses = [
          {'state': 'play', 'position': 1}
        ];
        await rx.start(_session, 'i', 'F', 0);
        roku.player = 'play';
        rx.directWait = const Duration(milliseconds: 700);
        rx.bridgeWait = const Duration(milliseconds: 1500);
      });

      test('ends the video directly, and keeps the channel open', () async {
        await rx.stop();
        await roku.collect();
        expect(roku.heard, ['input stop']);
        expect(roku.keys, isEmpty);
      });

      test('uses the bridge when the Roku ignores direct requests', () async {
        roku.hearsInput = false;
        final stopping = rx.stop();
        await Future<void>.delayed(const Duration(milliseconds: 1300));
        await roku.collect();
        await stopping;
        expect(roku.heard, ['bridge stop']);
        expect(roku.keys, isEmpty);
      });

      test('leaves the channel when nothing else works', () async {
        roku.hearsInput = roku.hearsBridge = false;
        await rx.stop();
        expect(roku.keys, ['Home']);
      });
    });

    group('buttons', () {
      Future<void> begin() async {
        roku.statuses = [
          {'state': 'play', 'position': 1}
        ];
        await rx.start(_session, 'i', 'F', 0);
        roku.player = 'play';
        rx.directWait = const Duration(milliseconds: 600);
        rx.bridgeWait = const Duration(milliseconds: 1500);
      }

      test('go to the TV directly', () async {
        await begin();
        await rx.togglePause(false);
        expect(roku.player, 'pause');
        await rx.togglePause(true);
        await rx.skip(10, 200000000);
        expect(roku.heard, ['input pause', 'input resume', 'input seek 30']);
        await roku.collect();
        expect(roku.heard, hasLength(3));
        expect(rx.notice, contains('older'));
      });

      test('use the bridge when the Roku ignores direct requests', () async {
        roku.apps = _installed.replaceFirst('0.6.3', '1.0.3');
        await begin();
        expect(rx.notice, isNull);
        roku.hearsInput = false;
        final pausing = rx.togglePause(false);
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await roku.collect();
        await pausing;
        expect(roku.heard, ['bridge pause']);
        expect(roku.keys, isEmpty);
      });

      test('never use the bridge of a channel that would freeze', () async {
        await begin();
        roku.hearsInput = false;
        await rx.togglePause(false);
        await roku.collect();
        expect(roku.heard, isEmpty);
        expect(roku.keys, ['Play']);
      });

      test('knows old channels by their version', () {
        expect(rokuChannelVersion(_installed), '0.6.3');
        expect(rokuChannelVersion('<apps><app id="12" version="9"/></apps>'), '');
        expect(olderThan('1.0.0', '1.0.1'), isTrue);
        expect(olderThan('1.0.10', '1.0.3'), isFalse);
        expect(olderThan('', '1.0.1'), isFalse);
      });
    });

    test('plays and obeys on a Roku with limited control', () async {
      roku.limited = true;
      roku.statuses = [
        {'state': 'play', 'position': 1}
      ];
      await rx.start(_session, 'i', 'F', 0);
      expect(roku.launches, hasLength(1));
      expect(rx.notice, contains('Control by mobile apps'));
      rx.bridgeWait = const Duration(milliseconds: 600);
      final pausing = rx.togglePause(false).catchError((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await roku.collect();
      await pausing;
      expect(roku.heard, ['bridge pause']);
    });

    test('wakes a TV in standby', () async {
      roku.power = 'DisplayOff';
      roku.statuses = [
        {'state': 'play', 'position': 1}
      ];
      await rx.start(_session, 'i', 'F', 0);
      expect(roku.keys, contains('PowerOn'));
    });
  });

  test('localhost servers are given to the TV by network address', () {
    expect(lanBaseUrl('http://localhost:8096', '192.168.1.5'),
        'http://192.168.1.5:8096');
    expect(lanBaseUrl('http://127.0.0.1:8096/jf', '192.168.1.5'),
        'http://192.168.1.5:8096/jf');
    expect(lanBaseUrl('https://jf.example', '192.168.1.5'),
        'https://jf.example');
    expect(castHlsUrl(_session, 'x'), isNot(contains('SubtitleStreamIndex')));
  });

  group('ActiveCast', () {
    ActiveCast make(_FakeReceiver rx) => ActiveCast(
        session: _session,
        itemId: 'i',
        title: 'T',
        positionTicks: 10,
        rx: rx,
        every: const Duration(days: 1));
    tearDown(() => ActiveCast.current.value?.release());

    test('keeps the last position when the TV stops answering', () async {
      final rx = _FakeReceiver();
      final cast = make(rx);
      await pumpEventQueue();
      rx.next = null;
      for (var i = 0; i < 5; i++) {
        await cast.refresh();
      }
      expect(cast.lost, isTrue);
      expect(cast.canRestart, isTrue);
      expect(cast.positionTicks, 50);
      rx.next = const RemoteStatus(true, 70);
      await cast.restart();
      await cast.refresh();
      expect(rx.starts, 1);
      expect(cast.lost, isFalse);
      expect(cast.positionTicks, 70);
    });

    test('buttons answer at once, and quick skips become one jump', () async {
      final rx = _FakeReceiver()..next = const RemoteStatus(false, 1000000000);
      final cast = make(rx);
      await pumpEventQueue();
      final all = [cast.skip(10), cast.skip(10), cast.skip(10)];
      expect(cast.positionTicks, 1300000000);
      all.add(cast.toggle());
      expect(cast.paused, isTrue);
      await Future.wait(all);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(rx.asked, ['at 110', 'at 130', 'pause']);
      // What the TV said before the taps does not move the display back.
      await cast.refresh();
      expect(cast.paused, isTrue);
      expect(cast.positionTicks, 1300000000);
      cast.settle = Duration.zero;
      await cast.refresh();
      expect(cast.paused, isFalse);
    });

    test('ends by itself only after the video has really finished', () async {
      final rx = _FakeReceiver();
      final cast = make(rx);
      await pumpEventQueue();
      rx.next = const RemoteStatus(false, 0, ended: true);
      await cast.refresh();
      await cast.refresh();
      expect(ActiveCast.current.value, cast);
      await cast.refresh();
      expect(ActiveCast.current.value, isNull);
    });
  });

  test('a group episode brings the following episodes', () {
    final eps = [
      for (final id in ['1', '2', '3']) {'Id': id}
    ];
    expect(SyncPlay.episodesFrom('2', eps), ['2', '3']);
    expect(SyncPlay.episodesFrom('9', eps), ['9']);
  });

  test('downloads keep position and subtitles, and read the old index', () {
    final old = Download.fromJson({'id': 'a', 'title': 'A'});
    expect(old.positionMs, 0);
    old.positionMs = 9000;
    old.subtitles = [('a.3.srt', 'English')];
    final back =
        Download.fromJson(jsonDecode(jsonEncode(old)) as Map<String, dynamic>);
    expect(back.positionMs, 9000);
    expect(back.subtitles, [('a.3.srt', 'English')]);
  });
}
