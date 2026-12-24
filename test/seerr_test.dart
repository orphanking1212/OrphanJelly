import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/seerr_api.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/providers/app_providers.dart';
import 'package:orphanjelly/core/providers/media_providers.dart';
import 'package:orphanjelly/core/providers/seerr_providers.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/ui/home_page.dart';
import 'package:orphanjelly/ui/seerr_page.dart';
import 'package:material_ui/material_ui.dart';

class _MemorySettingsRepository implements SettingsRepository {
  AppSettings value;

  _MemorySettingsRepository([this.value = const AppSettings()]);

  @override
  Future<AppSettings> load() async => value;

  @override
  Future<void> save(AppSettings settings) async {
    value = settings;
  }

  @override
  Future<void> reset() async {
    value = const AppSettings();
  }
}

class _TestSessionNotifier extends SessionNotifier {
  @override
  Session? build() => const Session(
        baseUrl: 'https://jelly.example.com',
        token: 'token',
        userId: 'user',
        userName: 'Tester',
      );
}

class _FakeSeerrApi implements SeerrApiClient {
  int statusCalls = 0;
  int discoverCalls = 0;
  int requestCalls = 0;
  int loginCalls = 0;
  SeerrLoginMethod? lastLoginMethod;
  String? lastLoginIdentifier;
  final List<SeerrMedia> requested = [];
  List<SeerrMedia> discoverItems;

  _FakeSeerrApi({
    this.discoverItems = const [
      SeerrMedia(
        tmdbId: 10,
        mediaType: 'movie',
        title: 'Trending Movie',
        overview: 'A test movie overview.',
        releaseDate: '2024-01-02',
        voteAverage: 7.8,
      ),
      SeerrMedia(
        tmdbId: 11,
        mediaType: 'movie',
        title: 'Available Movie',
        overview: 'Already on the server.',
        releaseDate: '2023-04-05',
        mediaStatus: 5,
      ),
    ],
  });

  @override
  Future<SeerrStatus> status(SeerrConfig config) async {
    statusCalls++;
    return const SeerrStatus(version: '2.1.0', appTitle: 'Seerr');
  }

  @override
  Future<SeerrLoginResult> login(
    SeerrConfig config, {
    required SeerrLoginMethod method,
    required String identifier,
    required String password,
  }) async {
    loginCalls++;
    lastLoginMethod = method;
    lastLoginIdentifier = identifier;
    return const SeerrLoginResult(
      sessionCookie: 'connect.sid=test-session',
      displayName: 'Alex',
      email: 'alex@example.com',
    );
  }

  @override
  Future<List<SeerrMedia>> discover(
    SeerrConfig config,
    SeerrDiscover kind, {
    int page = 1,
  }) async {
    discoverCalls++;
    return discoverItems;
  }

  @override
  Future<List<SeerrMedia>> search(
    SeerrConfig config,
    String query, {
    int page = 1,
  }) async {
    return const [];
  }

  @override
  Future<List<SeerrRequest>> requests(
    SeerrConfig config, {
    int take = 20,
  }) async {
    return [
      SeerrRequest(
        id: 7,
        tmdbId: 99,
        status: 1,
        mediaType: 'tv',
        title: 'Requested Show',
        requestedBy: 'Alex',
        createdAt: DateTime(2024, 5, 6),
        seasonsLabel: 'Seasons 1, 2',
      ),
    ];
  }

  @override
  Future<void> createRequest(SeerrConfig config, SeerrMedia media) async {
    requestCalls++;
    requested.add(media);
  }
}

Future<void> _pumpFor(WidgetTester tester, {int frames = 6}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _testApp({
  required SettingsRepository repo,
  required SeerrApiClient api,
}) =>
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
        seerrApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        home: const SeerrPage(),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Seerr API models', () {
    test('normalizes server URLs', () {
      expect(normalizeSeerrUrl(''), '');
      expect(normalizeSeerrUrl('requests.example.com/'),
          'http://requests.example.com');
      expect(normalizeSeerrUrl('https://requests.example.com///'),
          'https://requests.example.com');
    });

    test('parses discover media from snake and camel case fields', () {
      final movie = SeerrMedia.fromJson({
        'id': 42,
        'media_type': 'movie',
        'title': 'Example Movie',
        'poster_path': '/poster.jpg',
        'release_date': '2024-03-01',
        'vote_average': 8.1,
        'mediaInfo': {'status': 5},
      });
      expect(movie.tmdbId, 42);
      expect(movie.mediaType, 'movie');
      expect(movie.typeLabel, 'Movie');
      expect(movie.year, '2024');
      expect(movie.mediaStatus, 5);
      expect(movie.canRequest, isFalse);
      expect(movie.requestStatusLabel, 'Available');
      expect(seerrImageUrl(movie.posterPath), contains('/poster.jpg'));

      final show = SeerrMedia.fromJson({
        'id': 7,
        'mediaType': 'tv',
        'name': 'Example Show',
        'firstAirDate': '2021-09-10',
        'mediaInfo': {'status': 2},
      });
      expect(show.isTv, isTrue);
      expect(show.title, 'Example Show');
      expect(show.year, '2021');
      expect(show.canRequest, isFalse);
      expect(show.requestStatusLabel, 'Requested');
    });

    test('extracts connect.sid from login response headers', () {
      expect(
        extractSeerrSessionCookie({
          'set-cookie': [
            'other=1; Path=/',
            'connect.sid=s%3Aabc.def; Path=/; HttpOnly; SameSite=Lax',
          ],
        }),
        'connect.sid=s%3Aabc.def',
      );
      expect(extractSeerrSessionCookie({'content-type': ['application/json']}),
          isNull);
    });

    test('config is usable without an API key and auth is optional', () {
      const config = SeerrConfig(baseUrl: 'https://seerr.example.com');
      expect(config.isAuthenticated, isFalse);
      expect(config.hasApiKey, isFalse);
      expect(
        const SeerrConfig(
          baseUrl: 'https://seerr.example.com',
          sessionCookie: 'connect.sid=abc',
        ).isAuthenticated,
        isTrue,
      );
    });

    test('request status labels match Seerr status codes', () {
      for (final (status, label) in [
        (1, 'Pending'),
        (2, 'Approved'),
        (3, 'Declined'),
        (4, 'Failed'),
        (5, 'Completed'),
      ]) {
        final request = SeerrRequest(
          id: 1,
          status: status,
          mediaType: 'movie',
          title: 'Test',
          requestedBy: 'Someone',
        );
        expect(request.statusLabel, label);
      }
    });
  });

  group('Top navigation', () {
    Widget homeApp({
      required SettingsRepository repo,
      required SeerrApiClient api,
    }) =>
        ProviderScope(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(repo),
            seerrApiProvider.overrideWithValue(api),
            sessionProvider.overrideWith(_TestSessionNotifier.new),
            librariesProvider
                .overrideWith((ref) async => <Map<String, dynamic>>[]),
            homeSectionsProvider
                .overrideWith((ref) async => <Map<String, dynamic>>[]),
          ],
          child: const MaterialApp(home: HomePage()),
        );

    testWidgets('main page gets top tabs without the Requests pill',
        (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          useServerTheme: false,
          personalTheme: PersonalThemePreset.mockflix,
          seerrUrl: 'https://seerr.example.com',
          seerrApiKey: 'key',
        ),
      );
      final api = _FakeSeerrApi();
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(homeApp(repo: repo, api: api));
      await _pumpFor(tester);

      expect(find.text('Stream'), findsOneWidget);
      expect(find.text('Movie Orphanage'), findsOneWidget);
      expect(find.text('Multiverse'), findsOneWidget);
      expect(find.text('REQUESTS'), findsNothing);

      await tester.tap(find.text('Movie Orphanage'));
      await _pumpFor(tester);

      expect(find.text('Discover'), findsOneWidget);
      expect(api.discoverCalls, greaterThan(0));
      expect(find.text('Trending Movie'), findsOneWidget);
    });

    testWidgets('home gets Movie Orphanage only while Seerr is connected',
        (tester) async {
      final repo = _MemorySettingsRepository();
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(homeApp(repo: repo, api: _FakeSeerrApi()));
      await _pumpFor(tester);
      expect(find.text('Movie Orphanage'), findsNothing);
      expect(find.text('Multiverse'), findsOneWidget);

      final settings = ProviderScope.containerOf(
              tester.element(find.byType(HomePage)))
          .read(settingsProvider.notifier);
      await settings.setSeerrConnection(url: 'https://s.example', apiKey: '');
      await _pumpFor(tester);
      expect(find.text('Movie Orphanage'), findsNothing); // not signed in yet
      await settings.setSeerrSession(sessionCookie: 'c=1', userName: 'Alex');
      await _pumpFor(tester);
      expect(find.text('Movie Orphanage'), findsOneWidget);
      await settings.setSeerrConnection(url: '', apiKey: '');
      await _pumpFor(tester);
      expect(find.text('Movie Orphanage'), findsNothing);
    });

    testWidgets('main header hides on scroll down and returns on scroll up',
        (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          useServerTheme: false,
          personalTheme: PersonalThemePreset.mockflix,
          seerrUrl: 'https://seerr.example.com',
          seerrApiKey: 'key',
        ),
      );
      final api = _FakeSeerrApi(
        discoverItems: [
          for (var i = 0; i < 24; i++)
            SeerrMedia(
              tmdbId: i + 1,
              mediaType: 'movie',
              title: 'Movie $i',
            ),
        ],
      );
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(homeApp(repo: repo, api: api));
      await _pumpFor(tester);
      await tester.tap(find.text('Movie Orphanage'));
      await _pumpFor(tester);

      AnimatedSlide slide() => tester.widget<AnimatedSlide>(
            find.byKey(const Key('home-header-slide')),
          );
      expect(slide().offset, Offset.zero);

      await tester.drag(find.byType(GridView), const Offset(0, -400));
      await _pumpFor(tester);
      expect(slide().offset.dy, lessThan(0));

      await tester.drag(find.byType(GridView), const Offset(0, 1400));
      await _pumpFor(tester);
      expect(slide().offset, Offset.zero);
    });

  });

  group('Discover & Requests page', () {
    testWidgets('asks for a Seerr connection when none is configured',
        (tester) async {
      final repo = _MemorySettingsRepository();
      final api = _FakeSeerrApi();
      await tester.pumpWidget(_testApp(repo: repo, api: api));
      await _pumpFor(tester);

      expect(find.text('Connect your Seerr server'), findsOneWidget);
      expect(find.byKey(const Key('seerr-url-field')), findsOneWidget);
      expect(find.byKey(const Key('seerr-api-key-field')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('seerr-url-field')),
        'https://requests.example.com/',
      );
      await tester.enterText(
        find.byKey(const Key('seerr-api-key-field')),
        'my-api-key',
      );
      await tester.tap(find.byKey(const Key('seerr-save-test')));
      await _pumpFor(tester);

      expect(repo.value.seerrUrl, 'https://requests.example.com');
      expect(repo.value.seerrApiKey, 'my-api-key');
      expect(api.statusCalls, 1);
      expect(find.text('Connected to Seerr v2.1.0'), findsOneWidget);
      expect(find.text('Trending Movie'), findsOneWidget);
    });

    testWidgets('connects with URL only and signs in with a Jellyfin account',
        (tester) async {
      final repo = _MemorySettingsRepository();
      final api = _FakeSeerrApi();
      await tester.pumpWidget(_testApp(repo: repo, api: api));
      await _pumpFor(tester);

      await tester.enterText(
        find.byKey(const Key('seerr-url-field')),
        'https://requests.example.com/',
      );
      await tester.tap(find.byKey(const Key('seerr-save-test')));
      await _pumpFor(tester);

      expect(repo.value.seerrUrl, 'https://requests.example.com');
      expect(repo.value.seerrApiKey, '');
      expect(repo.value.hasSeerrConnection, isTrue);
      expect(repo.value.hasSeerrAuth, isFalse);
      expect(api.statusCalls, 1);
      expect(api.discoverCalls, 0);
      expect(find.text('Sign in to Seerr'), findsOneWidget);
      expect(find.byKey(const Key('seerr-login-identifier')), findsOneWidget);
      expect(find.byKey(const Key('seerr-login-password')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('seerr-login-identifier')),
        'alex',
      );
      await tester.enterText(
        find.byKey(const Key('seerr-login-password')),
        'secret',
      );
      // Let the connection SnackBar dismiss so it does not cover the button.
      await tester.pump(const Duration(seconds: 5));
      await _pumpFor(tester);
      await tester.ensureVisible(find.byKey(const Key('seerr-login-submit')));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -160),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('seerr-login-submit')));
      await _pumpFor(tester);

      expect(api.loginCalls, 1);
      expect(api.lastLoginMethod, SeerrLoginMethod.jellyfin);
      expect(api.lastLoginIdentifier, 'alex');
      expect(repo.value.seerrSessionCookie, 'connect.sid=test-session');
      expect(repo.value.seerrUserName, 'Alex');
      expect(repo.value.hasSeerrAuth, isTrue);
      expect(api.discoverCalls, greaterThan(0));
      expect(find.text('Trending Movie'), findsOneWidget);
    });

    testWidgets('discovers, requests and lists requests from a Seerr server',
        (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          seerrUrl: 'https://seerr.example.com',
          seerrApiKey: 'key',
        ),
      );
      final api = _FakeSeerrApi();
      await tester.pumpWidget(_testApp(repo: repo, api: api));
      await _pumpFor(tester);

      expect(find.text('Trending Movie'), findsOneWidget);
      expect(find.byKey(const Key('seerr-request-movie:10')), findsNothing);
      expect(find.byKey(const Key('seerr-available-movie:10')), findsNothing);
      expect(find.byKey(const Key('seerr-available-movie:11')), findsOneWidget);

      // Available titles show info only, without a request button.
      await tester.tap(find.byKey(const Key('seerr-media-movie:11')));
      await _pumpFor(tester);
      expect(find.text('Already on the server.'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(
        find.byKey(const Key('seerr-dialog-request-movie:11')),
        findsNothing,
      );
      await tester.tap(find.text('Close'));
      await _pumpFor(tester);

      await tester.tap(find.byKey(const Key('seerr-media-movie:10')));
      await _pumpFor(tester);
      expect(find.text('A test movie overview.'), findsOneWidget);

      final requestButton =
          find.byKey(const Key('seerr-dialog-request-movie:10'));
      expect(requestButton, findsOneWidget);
      await tester.tap(requestButton);
      await _pumpFor(tester);

      expect(api.requestCalls, 1);
      expect(api.requested.single.tmdbId, 10);
      expect(api.requested.single.mediaType, 'movie');

      await tester.tap(find.text('Requests'));
      await _pumpFor(tester);

      expect(find.text('Requested Show'), findsOneWidget);
      expect(find.textContaining('Requested by Alex'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.byKey(const Key('seerr-request-status-7')), findsOneWidget);
    });
  });
}
