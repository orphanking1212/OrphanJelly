import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/core/api/active_cast.dart';
import 'package:orphanjelly/core/api/cast_api.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/api/media_api.dart';
import 'package:orphanjelly/core/api/waterframes_api.dart';
import 'package:orphanjelly/core/providers/app_providers.dart';
import 'package:orphanjelly/core/providers/waterframes_provider.dart';
import 'package:orphanjelly/ui/waterframes_button.dart';
import 'package:orphanjelly/ui/widgets.dart';

const _game = CastTarget('g', 'WaterFrames - Alex', 'WaterFrames');

/// A Jellyfin with one game, one film and one series of three episodes.
class _Server {
  late final HttpServer http;
  final plays = <Map<String, String>>[];
  String? playing;
  bool obeys = true;
  List<String> nextUp = ['e2'];

  Session get session => Session(
      baseUrl: 'http://127.0.0.1:${http.port}',
      token: 't',
      userId: 'u',
      userName: 'n');

  static Map<String, dynamic> _item(String id) => switch (id) {
        'film' => {
            'Id': 'film',
            'Name': 'Film',
            'Type': 'Movie',
            'UserData': {'PlaybackPositionTicks': 70},
          },
        'show' => {'Id': 'show', 'Name': 'Show', 'Type': 'Series'},
        'box' => {'Id': 'box', 'Name': 'Box', 'Type': 'BoxSet'},
        _ => {
            'Id': id,
            'Name': 'Part $id',
            'Type': 'Episode',
            'SeriesId': 'show',
            'SeriesName': 'Show',
            'ParentIndexNumber': id == 'e0' ? 0 : 1,
          },
      };

  Future<void> start() async {
    http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    http.listen((r) async {
      final path = r.uri.path;
      final q = r.uri.queryParameters;
      Object? body;
      if (path == '/Sessions') {
        body = [
          {
            'Id': 'g',
            'DeviceName': 'WaterFrames - Alex',
            'Client': 'WaterFrames',
            'SupportsRemoteControl': true,
            if (playing != null) 'NowPlayingItem': _item(playing!),
          },
          {
            'Id': 'tv',
            'DeviceName': 'TV',
            'Client': 'Jellyfin',
            'SupportsRemoteControl': true,
          },
        ];
      } else if (path == '/Sessions/g/Playing') {
        plays.add(q);
        if (obeys) playing = q['itemIds']!.split(',').first;
      } else if (path == '/Shows/NextUp') {
        body = {'Items': nextUp.map(_item).toList()};
      } else if (path == '/Shows/show/Episodes') {
        body = {
          'Items': ['e0', 'e1', 'e2', 'e3'].map(_item).toList()
        };
      } else if (path.startsWith('/Items/')) {
        body = _item(r.uri.pathSegments.last);
      }
      r.response.headers.contentType = ContentType.json;
      r.response.statusCode = body == null ? 204 : 200;
      if (body != null) r.response.write(jsonEncode(body));
      await r.response.close();
    });
    addTearDown(() => http.close(force: true));
  }
}

class _Session extends SessionNotifier {
  @override
  Session? build() => const Session(
      baseUrl: 'http://127.0.0.1:9', token: 't', userId: 'u', userName: 'n');
}

class _Api extends WaterFramesApi {
  List<CastTarget> found;
  final sent = <FrameQueue>[];
  bool starts;
  _Api(this.found, {this.starts = true});

  @override
  Future<List<CastTarget>> games(Session s) async => found;
  @override
  Future<FrameQueue> queue(Session s, String itemId, {int? startTicks}) async =>
      FrameQueue([itemId], 'Film', startTicks ?? 0);
  @override
  Future<bool> send(Session s, CastTarget game, FrameQueue q) async {
    sent.add(q);
    return starts;
  }
}

Widget _app(_Api api, Widget child) => ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Session.new),
        waterFramesApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    );

void main() {
  group('sending', () {
    late _Server server;
    final api = WaterFramesApi(wait: const Duration(milliseconds: 1));
    setUp(() async {
      // The widget tests below switch real connections off for the whole file.
      HttpOverrides.global = null;
      server = _Server();
      await server.start();
    });

    test('finds only games', () async {
      final games = await api.games(server.session);
      expect(games.single.sessionId, 'g');
    });

    test('a film starts at its saved place, or where it is told', () async {
      final s = server.session;
      expect(await api.send(s, _game, await api.queue(s, 'film')), isTrue);
      expect(server.plays.single['itemIds'], 'film');
      expect(server.plays.single['startPositionTicks'], '70');
      expect((await api.queue(s, 'film', startTicks: 0)).startTicks, 0);
    });

    test('an episode brings the ones after it', () async {
      final s = server.session;
      final q = await api.queue(s, 'e2');
      expect(q.ids, ['e2', 'e3']);
      expect(q.title, 'Show · Part e2');
      await api.send(s, _game, q);
      expect(server.plays.single['itemIds'], 'e2,e3');
    });

    test('a series plays its next episode, or its first real one', () async {
      final s = server.session;
      expect((await api.queue(s, 'show')).ids, ['e2', 'e3']);
      server.nextUp = [];
      expect((await api.queue(s, 'show')).ids, ['e1', 'e2', 'e3']);
      await expectLater(api.queue(s, 'box'), throwsA(isA<String>()));
    });

    test('an older video still playing is not mistaken for success', () async {
      server
        ..obeys = false
        ..playing = 'e1';
      final s = server.session;
      expect(await api.send(s, _game, await api.queue(s, 'film')), isFalse);
    });

    test('the cast bar follows to the next episode', () async {
      server.playing = 'e2';
      final cast = ActiveCast(
          session: server.session,
          itemId: 'e1',
          title: 'x',
          positionTicks: 0,
          tx: _game,
          every: const Duration(days: 1));
      addTearDown(cast.release);
      while (cast.itemId == 'e1') {
        await Future.delayed(const Duration(milliseconds: 10));
      }
      expect(cast.title, 'Part e2');
    });
  });

  const film = MediaItem(id: 'film', name: 'Film', type: 'Movie');

  testWidgets('cards get the button once a game connects, and lose it',
      (tester) async {
    final api = _Api([]);
    var opened = 0;
    await tester.pumpWidget(_app(
        api,
        PosterCard(
            item: film,
            session: _Session().build()!,
            width: 140,
            onTap: () => opened++)));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byIcon(waterFramesIcon), findsNothing);

    api.found = [_game];
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    await tester.tap(find.byIcon(waterFramesIcon));
    await tester.pump();
    expect(api.sent.single.ids, ['film']);
    expect(opened, 0, reason: 'the card itself was not opened');
    expect(ActiveCast.current.value?.tx, _game);
    ActiveCast.current.value?.release();

    api.found = [];
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.byIcon(waterFramesIcon), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says what to do when no frame starts', (tester) async {
    final api = _Api([_game], starts: false);
    var closed = false;
    await tester.pumpWidget(_app(
        api,
        WaterFramesButton(
            itemId: 'film',
            startTicks: () => 42,
            onStarted: () => closed = true)));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(find.byIcon(waterFramesIcon));
    await tester.pumpAndSettle();
    expect(api.sent.single.startTicks, 42);
    expect(find.textContaining('Link a frame'), findsOneWidget);
    expect(closed, isFalse);
    expect(ActiveCast.current.value, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('asks which game when there are several', (tester) async {
    final api = _Api([_game, const CastTarget('h', 'Other', 'WaterFrames')]);
    await tester.pumpWidget(_app(api, const WaterFramesButton(itemId: 'film')));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(find.byIcon(waterFramesIcon));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    await tester.pump();
    await tester.pump();
    expect(ActiveCast.current.value?.tx?.sessionId, 'h');
    ActiveCast.current.value?.release();
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpWidget(const SizedBox());
  });
}
