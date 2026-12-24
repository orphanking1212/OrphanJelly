import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/core/api/account_api.dart';
import 'package:orphanjelly/core/api/device_identity.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/core/api/media_api.dart';
import 'package:orphanjelly/core/models/server_profile.dart';
import 'package:orphanjelly/core/providers/account_providers.dart';
import 'package:orphanjelly/core/providers/app_providers.dart';
import 'package:orphanjelly/core/providers/media_providers.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/core/theme/server_name.dart';
import 'package:orphanjelly/core/theme/app_backdrop.dart';
import 'package:orphanjelly/core/theme/app_theme.dart';
import 'package:orphanjelly/core/theme/server_theme.dart';
import 'package:orphanjelly/ui/home_page.dart';
import 'package:orphanjelly/ui/layout_page.dart';
import 'package:orphanjelly/ui/login_page.dart';
import 'package:orphanjelly/ui/mobile_shell.dart';
import 'package:orphanjelly/ui/remote_text_fields.dart';
import 'package:orphanjelly/ui/request_account_page.dart';
import 'package:orphanjelly/ui/settings/account_settings_view.dart';
import 'package:orphanjelly/ui/settings/appearance_settings_view.dart';

/// Logical sizes of real devices, with the largest usual text size on phones.
const _devices = {
  'small phone': (Size(320, 568), 1.3),
  'Pixel': (Size(412, 915), 1.0),
  'Pixel, large text': (Size(412, 915), 2.0),
  'Pixel sideways': (Size(915, 412), 1.0),
  'foldable open': (Size(841, 701), 1.0),
  'tablet': (Size(1280, 800), 1.0),
  'Android TV 1080p': (Size(960, 540), 1.0),
  '4K desktop': (Size(3840, 2160), 1.0),
};

class _Repo implements SettingsRepository {
  AppSettings value;
  _Repo(this.value);
  @override
  Future<AppSettings> load() async => value;
  @override
  Future<void> save(AppSettings s) async => value = s;
  @override
  Future<void> reset() async => value = const AppSettings();
}

class _Session extends SessionNotifier {
  @override
  Session? build() => const Session(
      baseUrl: 'http://x', token: 't', userId: 'u', userName: 'Sam');
}

class _Connected extends ConnectionNotifier {
  @override
  ConnState build() => const ConnState(
      result: ConnectionResult(
          url: 'https://jellyfin.example.com',
          isLocal: false,
          serverName: 'A server with quite a long name',
          version: '10.11.5'));
}

class _Api extends JellyfinApi {
  @override
  Future<ConnectionResult> resolve(ServerProfile p, ConnMode mode) async =>
      ConnectionResult(
          url: p.remoteUrl,
          isLocal: false,
          serverName: 'Server',
          version: '10.11.5');
}

class _Account extends AccountApi {
  @override
  Future<bool> quickConnectEnabled(String baseUrl) async => true;
  @override
  Future<({String code, String secret})> quickConnectStart(String b) async =>
      (code: '482913', secret: 's');
  @override
  Future<Session?> quickConnectPoll(String b, String s) async => null;
  @override
  Future<SignUpInfo> signUpInfo(String b) async =>
      SignUpInfo.parse('Join at https://join.example.com');
}

List<MediaItem> _films(String tag) => [
      for (var i = 0; i < 8; i++)
        MediaItem.fromJson(
            {'Id': '$tag$i', 'Name': '$tag film $i', 'Type': 'Movie'}),
    ];

Widget _app(_Repo repo, Widget home, {double text = 1, String? server}) => ProviderScope(
      overrides: [
        if (server != null) serverNameProvider.overrideWith((ref) async => server),
        settingsRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(_Session.new),
        connectionProvider.overrideWith(_Connected.new),
        apiProvider.overrideWithValue(_Api()),
        accountApiProvider.overrideWithValue(_Account()),
        currentUserProvider.overrideWith((ref) async => const JellyfinUser(
            id: 'u',
            name: 'Sam',
            isAdmin: true,
            configuration: {'AudioLanguagePreference': 'xyz'})),
        librariesProvider.overrideWith((ref) async => [
              {'Id': 'L1', 'Name': 'Movies', 'CollectionType': 'movies'},
              {'Id': 'L2', 'Name': 'Shows', 'CollectionType': 'tvshows'},
            ]),
        homeSectionsProvider.overrideWith((ref) async => []),
        resumeProvider.overrideWith((ref) async => _films('Resume')),
        nextUpProvider.overrideWith((ref) async => _films('Next')),
        latestProvider.overrideWith((ref, id) async => _films('Latest$id')),
      ],
      child: Consumer(builder: (context, ref, _) {
        final settings = ref.watch(settingsProvider).value ?? repo.value;
        final theme = AppThemeData.buildTheme(
            settings: settings, serverTheme: ServerTheme.none);
        return MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: Stack(children: [
              Positioned.fill(
                child: AppBackdrop(
                  tokens: theme.extension<AppThemeTokens>()!,
                  matrixColors: settings.matrixColors,
                  matrixRain: settings.matrixRain,
                ),
              ),
              child!,
            ]),
          ),
          home: home,
        );
      }),
    );

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void _size(WidgetTester t, Size s) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  setUp(() => homeTab.value = 0);

  const rain = AppSettings(
      useServerTheme: false,
      personalTheme: PersonalThemePreset.digitalRain,
      matrixColors: 4,
      matrixRain: 3);

  final screens = <String, Widget Function()>{
    'home': () => const HomePage(),
    'layout': () => const LayoutPage(),
    'login': () => const LoginPage(),
    'request account': () =>
        const RequestAccountPage(server: 'https://jellyfin.example.com'),
    'account settings': () => const Scaffold(body: AccountSettingsView()),
    'appearance settings': () => const Scaffold(body: AppearanceSettingsView()),
  };
  for (final d in _devices.entries) {
    testWidgets('every screen fits a ${d.key}', (t) async {
      _size(t, d.value.$1);
      for (final s in screens.entries) {
        await t.pumpWidget(_app(_Repo(rain), s.value(), text: d.value.$2));
        await _settle(t);
        // Build everything further down the page as well.
        final lists = find.byType(Scrollable);
        for (var i = 0; i < 6 && lists.evaluate().isNotEmpty; i++) {
          await t.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(t.takeException(), isNull, reason: '${s.key} on ${d.key}');
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a long server name leaves room for the tabs', (t) async {
    for (final width in [700.0, 744.0, 834.0, 1280.0]) {
      _size(t, Size(width, 1000));
      await t.pumpWidget(_app(_Repo(const AppSettings()), const HomePage(),
          server: 'sjc22-bt123-0a1b2c3d-4e5f-6071-8293.local'));
      await _settle(t);
      expect(t.takeException(), isNull, reason: 'at $width');
      expect(find.text('Stream').hitTestable(), findsOneWidget, reason: 'at $width');
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(_app(_Repo(const AppSettings()), const LayoutPage(),
          server: 'sjc22-bt123-0a1b2c3d-4e5f-6071-8293.local'));
      await _settle(t);
      expect(t.takeException(), isNull, reason: 'inner page at $width');
      expect(find.text('Layout').hitTestable(), findsOneWidget, reason: 'inner page at $width');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('every theme draws, still and moving', (t) async {
    _size(t, const Size(960, 540));
    for (final p in PersonalThemePreset.values) {
      for (final accent in [0, 0xFFFFC53D]) {
        await t.pumpWidget(_app(
            _Repo(AppSettings(
                useServerTheme: false, personalTheme: p, accentColor: accent)),
            const HomePage()));
        await _settle(t);
        expect(t.takeException(), isNull, reason: p.label);
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a layout is tried, undone, tried again and kept', (t) async {
    _size(t, const Size(1280, 1000));
    final repo = _Repo(const AppSettings());
    await t.pumpWidget(_app(repo, const HomePage()));
    await _settle(t);
    expect(find.text('Multiverse'), findsOneWidget);
    expect(find.text('Next Up'), findsOneWidget);

    final c = ProviderScope.containerOf(t.element(find.byType(HomePage)));
    const draft = HomeLayout(
      tabs: ['orphanage', 'stream', 'multiverse'],
      hiddenTabs: {'multiverse', 'stream'},
      rows: ['latest:L2', 'libraries'],
      hiddenRows: {'nextup'},
      posterScale: 1.4,
    );
    c.read(layoutTrialProvider.notifier).start(draft);
    await _settle(t);
    expect(find.text('Multiverse'), findsNothing);
    expect(find.text('Stream'), findsOneWidget, reason: 'cannot be hidden');
    expect(find.text('Next Up'), findsNothing);
    expect(t.getTopLeft(find.text('Latest in Shows')).dy,
        lessThan(t.getTopLeft(find.text('Continue Watching')).dy));
    expect(repo.value.homeLayout, const HomeLayout(), reason: 'only a trial');

    await t.tap(find.byKey(const Key('trial-undo')));
    await _settle(t);
    expect(find.text('Multiverse'), findsOneWidget);

    c.read(layoutTrialProvider.notifier).start(draft);
    await _settle(t);
    await t.tap(find.byKey(const Key('trial-keep')));
    await _settle(t);
    expect(repo.value.homeLayout, draft);
    expect(find.byKey(const Key('trial-keep')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the layout editor hides, moves and resets', (t) async {
    _size(t, const Size(1000, 2600));
    final repo = _Repo(const AppSettings());
    await t.pumpWidget(_app(repo, const LayoutPage()));
    await _settle(t);
    await t.tap(find.byKey(const Key('layout-toggle-nextup')));
    await t.tap(find.byTooltip('Move down').first);
    await t.pump();
    await t.tap(find.byKey(const Key('layout-save')));
    await _settle(t);
    expect(repo.value.homeLayout.hiddenRows, {'nextup'});
    expect(repo.value.homeLayout.tabs, ['kids', 'stream', 'orphanage', 'multiverse']);
  });

  testWidgets('a TV remote can leave text fields', (t) async {
    _size(t, const Size(960, 540));
    DeviceIdentity.isTv = true;
    addTearDown(() => DeviceIdentity.isTv = false);
    await t.pumpWidget(_app(_Repo(const AppSettings()),
        const RemoteTextFields(child: LoginPage())));
    await _settle(t);
    bool on(Finder f) => Focus.of(t.element(f)).hasFocus;
    expect(on(find.text('Use Quick Connect')), isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    final fields = find.byType(EditableText);
    expect(t.widget<EditableText>(fields.first).focusNode.hasFocus, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(t.widget<EditableText>(fields.last).focusNode.hasFocus, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(on(find.text('Log in')), isTrue);
  });

  testWidgets('a TV remote reaches every layout control', (t) async {
    _size(t, const Size(960, 540));
    DeviceIdentity.isTv = true;
    addTearDown(() => DeviceIdentity.isTv = false);
    await t.pumpWidget(_app(_Repo(const AppSettings()),
        const RemoteTextFields(child: LayoutPage())));
    await _settle(t);
    bool on(String key) {
      final f = find.byKey(Key(key));
      final node = FocusManager.instance.primaryFocus?.context;
      if (node == null || f.evaluate().isEmpty) return false;
      var inside = false;
      node.visitAncestorElements((e) {
        inside = e == f.evaluate().first;
        return !inside;
      });
      return inside;
    }

    final want = [
      'layout-item-stream',
      'layout-item-multiverse',
      'layout-item-nextup',
      'layout-scale',
      'layout-save',
    ];
    final met = <String>{};
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await _settle(t);
    for (var i = 0; i < 25; i++) {
      met.addAll(want.where(on));
      if (on('layout-item-nextup')) {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await _settle(t);
        expect(
            find.descendant(
                of: find.byKey(const Key('layout-toggle-nextup')),
                matching: find.byIcon(Icons.visibility_off)),
            findsOneWidget);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pump();
        expect(on('layout-toggle-nextup'), isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.pump();
      }
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _settle(t);
    }
    for (var i = 0; i < 3; i++) {
      met.addAll(want.where(on));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(t);
    }
    met.addAll(want.where(on));
    expect(met, want.toSet());
  });

  testWidgets('a TV search box opens only with OK', (t) async {
    _size(t, const Size(960, 540));
    DeviceIdentity.isTv = true;
    addTearDown(() => DeviceIdentity.isTv = false);
    await t.pumpWidget(_app(
        _Repo(const AppSettings()), const RemoteTextFields(child: HomePage())));
    await _settle(t);
    final field = t
        .widget<EditableText>(find.descendant(
            of: find.byKey(const Key('stream-search-field')),
            matching: find.byType(EditableText)))
        .focusNode;
    final gate = Focus.of(t.element(find
        .descendant(
            of: find.byKey(const Key('remote-search-gate')).first,
            matching: find.byType(IgnorePointer))
        .first));
    gate.requestFocus();
    await t.pump();
    expect(gate.hasPrimaryFocus, isTrue);
    expect(field.hasFocus, isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(t);
    expect(field.hasFocus, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settle(t);
    expect(field.hasFocus, isFalse);
  });

  testWidgets('login shows a quick connect code', (t) async {
    _size(t, const Size(960, 540));
    await t.pumpWidget(_app(_Repo(const AppSettings()), const LoginPage()));
    await _settle(t);
    await t.ensureVisible(find.byKey(const Key('quick-connect')));
    await t.tap(find.byKey(const Key('quick-connect')));
    await _settle(t);
    expect(find.text('482913'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  test('software decoding is honoured everywhere', () {
    expect(HardwareDecodeMode.off.platformValue, 'no');
  });

  test('layouts survive saving, and damage', () {
    const l =
        HomeLayout(name: 'A', rows: ['x'], hiddenRows: {'y'}, rowSpacing: 2);
    expect(HomeLayout.decode(l.encode()), l);
    expect(HomeLayout.decodeList(HomeLayout.encodeList([l])), [l]);
    expect(HomeLayout.decode('nonsense'), const HomeLayout());
    expect(HomeLayout.decode('{"tabs":["bogus","multiverse"]}').tabs,
        ['multiverse', 'stream', 'kids', 'orphanage']);
    expect(l.arrange(['a', 'x', 'b']), ['x', 'a', 'b']);
  });
}
