import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/api/media_api.dart';
import 'package:orphanjelly/core/kids.dart';
import 'package:orphanjelly/core/providers/app_providers.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/search_rank.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/ui/kids_pin.dart';
import 'package:orphanjelly/ui/who_page.dart';

Map<String, dynamic> _item(String id, String type, [String? rating, String? series]) =>
    {'Id': id, 'Name': id, 'Type': type, if (rating != null) 'OfficialRating': rating, if (series != null) 'SeriesId': series};

final _all = [
  _item('film-g', 'Movie', 'G'), _item('film-r', 'Movie', 'R'), _item('film-none', 'Movie'),
  _item('show-7', 'Series', 'TV-Y7'), _item('show-ma', 'Series', 'TV-MA'),
  _item('ep-7', 'Episode', null, 'show-7'), _item('ep-ma', 'Episode', null, 'show-ma'),
  // Its own rating is mild, its show's is not.
  _item('ep-mild', 'Episode', 'TV-G', 'show-ma'),
];

Future<(HttpServer, Session)> _server(List<Uri> asked) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((r) async {
    asked.add(r.uri);
    final ids = r.uri.queryParameters['ids']?.split(',');
    final items = [for (final i in _all) if (ids == null || ids.contains(i['Id'])) i];
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(r.uri.path == '/Items/Latest' ? items : {'Items': items, 'TotalRecordCount': items.length}));
    await r.response.close();
  });
  return (server, Session(baseUrl: 'http://127.0.0.1:${server.port}', token: 't', userId: 'u', userName: 'Sam'));
}

class _Repo implements SettingsRepository {
  AppSettings value;
  _Repo(this.value);
  @override
  Future<AppSettings> load() async => value;
  @override
  Future<void> save(AppSettings s) async => value = s;
  @override
  Future<void> reset() async {}
}

class _Session extends SessionNotifier {
  @override
  Session? build() => const Session(baseUrl: 'http://x', token: 't', userId: 'u', userName: 'Sam');
}

Future<void> _type(WidgetTester t, String pin) async {
  for (final c in pin.split('')) {
    await t.tap(find.byKey(Key('pin-$c')));
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    Kids.on = false;
    Kids.age = 10;
    Kids.unrated = false;
  });
  tearDown(() => Kids.on = false);

  test('ages of ratings', () {
    final all = jsonDecode(File('test/ratings.json').readAsStringSync()) as Map;
    all.forEach((r, age) => expect(ratingAge(r as String), age, reason: r));
  });

  test('mistakes, short forms and half words find the title', () {
    final d = jsonDecode(File('test/search.json').readAsStringSync()) as Map;
    final titles = (d['titles'] as List).cast<String>();
    List<String> find(String q) => rankByRelevance<String>(q, titles, (t) => t, preferShorter: true, onlyMatches: true);
    (d['first'] as Map).forEach((q, t) => expect(find(q as String).firstOrNull, t, reason: q));
    for (final q in d['none'] as List) {
      expect(find(q as String), isEmpty, reason: q);
    }
  });

  test('lists, single titles and short rows only hold what kids may see', () async {
    HttpOverrides.global = null;
    final asked = <Uri>[];
    final (server, s) = await _server(asked);
    addTearDown(() => server.close(force: true));
    List<String> ids(List<MediaItem> l) => [for (final i in l) i.id];
    final api = MediaApi();
    expect(ids(await api.favorites(s)), hasLength(8));
    Kids.on = true;
    expect(ids(await api.favorites(s)), ['film-g', 'show-7', 'ep-7']);
    asked.clear();
    expect(ids(await api.latest(s, 'L')), unorderedEquals(['film-g', 'show-7', 'ep-7']));
    expect(int.parse(asked.first.queryParameters['limit']!), greaterThan(60), reason: 'asks for more, to fill the row');
    expect((await api.item(s, 'film-g')).id, 'film-g');
    await expectLater(api.item(s, 'film-r'), throwsA(isA<KidsBlocked>()));
    await expectLater(api.item(s, 'ep-ma'), throwsA(isA<KidsBlocked>()));
    final page = await api.libraryItems(s, 'L');
    expect((page.items.length, page.sent, page.total), (3, 8, 8));
    Kids.unrated = true;
    expect(ids(await api.favorites(s)), contains('film-none'));
    Kids.age = 17;
    expect(ids(await api.favorites(s)), hasLength(8));
  });

  testWidgets('going to Kids is free after the first PIN, leaving asks for it', (t) async {
    final repo = _Repo(const AppSettings());
    final router = GoRouter(initialLocation: '/who', routes: [
      GoRoute(path: '/who', builder: (_, __) => const WhoPage()),
      GoRoute(path: '/home', builder: (c, __) => Scaffold(body: TextButton(onPressed: () => c.push('/who'), child: const Text('home')))),
      GoRoute(path: '/settings', builder: (_, __) => const KidsGate(child: Scaffold(body: Text('settings')))),
    ]);
    await t.pumpWidget(ProviderScope(
      overrides: [settingsRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_Session.new)],
      child: Consumer(builder: (_, ref, __) {
        ref.watch(settingsProvider);
        return MaterialApp.router(routerConfig: router);
      }),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Sam'));
    await t.pumpAndSettle();
    expect(find.text('home'), findsOneWidget, reason: 'the own profile needs no PIN');
    await t.tap(find.text('home'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('who-kids')));
    await t.pumpAndSettle();
    await _type(t, '1234');
    await _type(t, '1235');
    expect(find.text('That is a different PIN.'), findsOneWidget);
    await _type(t, '1234');
    expect((repo.value.kidsOn, repo.value.kidsPin, Kids.on), (true, '1234', true));
    expect(find.text('home'), findsOneWidget);
    router.go('/settings');
    await t.pumpAndSettle();
    expect(find.text('settings'), findsNothing);
    router.go('/who');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('who-me')));
    await t.pumpAndSettle();
    await _type(t, '9999');
    expect(find.text('Wrong PIN.'), findsOneWidget);
    expect(repo.value.kidsOn, true);
    await _type(t, '1234');
    expect((repo.value.kidsOn, Kids.on), (false, false));
    expect(find.text('home'), findsOneWidget);
    router.go('/who');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('who-kids')));
    await t.pumpAndSettle();
    expect(repo.value.kidsOn, true, reason: 'no PIN on the way in');
  });
}
