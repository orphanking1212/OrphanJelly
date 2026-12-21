import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/seerr_api.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/providers/app_providers.dart';
import 'package:orphanjelly/core/providers/media_providers.dart';
import 'package:orphanjelly/core/providers/seerr_providers.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/core/theme/orphan_widgets.dart';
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

    testWidgets('main page gets Stream and Ask top tabs', (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          useServerTheme: false,
          personalTheme: PersonalThemePreset.mockflix,
          seerrUrl: 'https://seerr.example.com',
          seerrApiKey: 'key',
        ),
      );
      final api = _FakeSeerrApi();
      await tester.pumpWidget(homeApp(repo: repo, api: api));
      await _pumpFor(tester);

      expect(find.text('Stream'), findsOneWidget);
      expect(find.text('Ask'), findsOneWidget);
      expect(find.byKey(const Key('requests-pill')), findsNothing);
      expect(find.text('REQUESTS'), findsNothing);

      await tester.tap(find.text('Ask'));
      await _pumpFor(tester);

      expect(find.text('Discover'), findsOneWidget);
      expect(api.discoverCalls, greaterThan(0));
      expect(find.text('Trending Movie'), findsOneWidget);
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
      await tester.pumpWidget(homeApp(repo: repo, api: api));
      await _pumpFor(tester);
      await tester.tap(find.text('Ask'));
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

    testWidgets('OrphanStyle keeps the server-branded Requests pill',
        (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          useServerTheme: true,
          personalTheme: PersonalThemePreset.orphanStyle,
          seerrUrl: 'https://seerr.example.com',
          seerrApiKey: 'key',
        ),
      );
      final api = _FakeSeerrApi();
      await tester.pumpWidget(homeApp(repo: repo, api: api));
      await _pumpFor(tester);

      expect(find.byKey(const Key('requests-pill')), findsOneWidget);
      expect(find.text('REQUESTS'), findsOneWidget);
      expect(find.text('Stream'), findsOneWidget);
      expect(find.text('Ask'), findsOneWidget);

      await tester.tap(find.text('Ask'));
      await _pumpFor(tester);

      expect(find.text('Discover'), findsOneWidget);
      expect(find.text('Trending Movie'), findsOneWidget);
    });

    testWidgets('RequestsPill hides itself when server branding is off',
        (tester) async {
      final repo = _MemorySettingsRepository(
        const AppSettings(
          useServerTheme: false,
          personalTheme: PersonalThemePreset.systemPreference,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(actions: const [RequestsPill()]),
            ),
          ),
        ),
      );
      await _pumpFor(tester, frames: 3);

      expect(find.byKey(const Key('requests-pill')), findsNothing);
      expect(find.text('REQUESTS'), findsNothing);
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
