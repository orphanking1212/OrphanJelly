import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'core/api/device_identity.dart';
import 'core/api/jellyfin_api.dart' show Session;
import 'core/api/media_api.dart';
import 'core/api/remote_control.dart';
import 'core/browser.dart';
import 'core/browser_setup.dart';
import 'core/api/retry.dart';
import 'core/playback/watch_state.dart';
import 'core/providers/app_providers.dart';
import 'core/providers/media_providers.dart';
import 'core/providers/settings_provider.dart';
import 'core/theme/app_backdrop.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/server_theme.dart';
import 'core/shuffle.dart';
import 'core/update_checker.dart';
import 'ui/remote_text_fields.dart';
import 'ui/boot_page.dart';
import 'ui/connect_page.dart';
import 'ui/controller_navigation.dart';
import 'ui/gamepad.dart';
import 'ui/home_page.dart';
import 'ui/item_page.dart';
import 'ui/kids_pin.dart';
import 'ui/library_page.dart';
import 'ui/login_page.dart';
import 'ui/mobile_shell.dart';
import 'ui/onboarding_page.dart';
import 'ui/play_page.dart';
import 'ui/player_host.dart';
import 'ui/cast_sheet.dart';
import 'core/api/active_cast.dart';
import 'ui/profiles_page.dart';
import 'ui/seerr_page.dart';
import 'ui/settings_page.dart';
import 'ui/stay_open.dart';
import 'ui/universe/universe_page.dart';
import 'ui/who_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await DeviceIdentity.init();
  if (DeviceIdentity.isTv) {
    // A remote always needs to see what is selected; Android starts out
    // assuming touch, which hides it on list rows.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
  }
  RemoteControl.open = (id, title, ticks) async {
    final args = PlayArgs(itemId: id, title: title, startTicks: ticks);
    final playing = RemoteControl.player;
    if (playing == null) {
      _router.push('/play', extra: args);
    } else {
      await playing('Replace', 0);
      PlayerHost.replace(args);
    }
  };
  PlayerHost.router = _router;
  final app = ProviderContainer();
  await browserSetup(app);
  RetryReads.otherAddress = (failed) => findServerAgain(app, failed);
  _watchBreaks(app);
  // A browser's Back (B on an Xbox controller) goes back inside the app.
  guardBack(() {
    if (!Gamepad.justWentBack) Gamepad.onBack?.call();
  });
  runApp(UncontrolledProviderScope(
      container: app, child: const OrphanJellyApp()));
  UpdateChecker.start(_router);
}

/// Coming back after a longer break is like a new start: other titles, and
/// what was watched elsewhere meanwhile.
void _watchBreaks(ProviderContainer app) {
  DateTime? left;
  AppLifecycleListener(
    onHide: () => left = DateTime.now(),
    onShow: () {
      final since = left;
      left = null;
      if (since == null) return;
      final s = app.read(sessionProvider);
      if (s != null) _handOver(app, s);
      if (DateTime.now().difference(since) < const Duration(minutes: 30)) {
        return;
      }
      Shuffle.again();
      app.invalidate(latestProvider);
      app.invalidate(recommendationsProvider);
      app.invalidate(similarProvider);
      app.invalidate(kidsTitlesProvider);
      refreshWatched(app.invalidate);
    },
  );
}

/// Places the server never heard of, from when there was no connection.
Future<void> _handOver(ProviderContainer app, Session s) async {
  if (await WatchState.flush(s, app.read(mediaApiProvider))) {
    refreshWatched(app.invalidate);
  }
}

final _router = GoRouter(
  initialLocation: '/boot',
  // Refreshing a browser page must load the sign-in first, too.
  overridePlatformDefaultLocation: kIsWeb,
  routes: [
    GoRoute(path: '/boot', builder: (context, state) => const BootPage()),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const KidsGate(child: OnboardingPage()),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) =>
          const StayOpen(child: KidsGate(child: ProfilesPage())),
    ),
    GoRoute(path: '/connect', builder: (context, state) => const StayOpen(parent: '/', child: ConnectPage())),
    GoRoute(path: '/login', builder: (context, state) => const StayOpen(parent: '/connect', child: LoginPage())),
    GoRoute(path: '/who', builder: (context, state) => const StayOpen(child: WhoPage())),
    GoRoute(path: '/home', builder: (context, state) => const HomePage()),
    GoRoute(path: '/universe', builder: (context, state) => const UniversePage()),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const KidsGate(child: SettingsPage()),
    ),
    GoRoute(
      path: '/requests',
      builder: (context, state) => const KidsGate(child: SeerrPage()),
    ),
    GoRoute(
      path: '/library/:id',
      builder: (context, state) => LibraryPage(
        libraryId: state.pathParameters['id']!,
        libraryName: (state.extra as String?) ?? 'Library',
      ),
    ),
    GoRoute(
      path: '/item/:id',
      builder: (context, state) =>
          ItemPage(itemId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/play',
      pageBuilder: (context, state) {
        final args = state.extra;
        return NoTransitionPage(
          key: state.pageKey,
          child: PlayerRoute(
              args: args is PlayArgs ? args : null, visit: state.pageKey),
        );
      },
    ),
  ],
);

final _scrollBehavior = const MaterialScrollBehavior().copyWith(
  dragDevices: {
    PointerDeviceKind.mouse,
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
  },
);

class OrphanJellyApp extends ConsumerWidget {
  const OrphanJellyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    ref.listen(sessionProvider, (_, s) {
      RemoteControl.attach(s);
      if (s != null) _handOver(ProviderScope.containerOf(context), s);
      if (s == null) {
        PlayerHost.close();
        ActiveCast.current.value?.release();
      }
    });
    final followsServer = AppThemeData.followsServerBranding(settings);
    final serverUrl = ref.watch(activeServerThemeUrlProvider);
    final serverTheme = followsServer
        ? ref
            .watch(serverThemeProvider(serverUrl))
            .maybeWhen(data: (t) => t, orElse: () => ServerTheme.none)
        : ServerTheme.none;

    final ThemeData lightTheme;
    final ThemeData darkTheme;
    if (followsServer) {
      final theme = AppThemeData.orphanStyleTheme(serverTheme);
      lightTheme = theme;
      darkTheme = theme;
    } else if (settings.personalTheme == PersonalThemePreset.systemPreference) {
      ThemeData build(Brightness b) => AppThemeData.buildTheme(
          settings: settings, serverTheme: serverTheme, platformBrightness: b);
      lightTheme = build(Brightness.light);
      darkTheme = build(Brightness.dark);
    } else {
      final theme = AppThemeData.buildTheme(
        settings: settings,
        serverTheme: serverTheme,
      );
      lightTheme = theme;
      darkTheme = theme;
    }

    return MaterialApp.router(
      title: 'OrphanJelly',
      routerConfig: _router,
      scrollBehavior: _scrollBehavior,
      // The themed backdrop sits behind every page, so pages must not paint a
      // solid fill.
      builder: (context, child) {
        final tokens = AppThemeTokens.of(context);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tokens.background),
            AppBackdrop(
              tokens: tokens,
              reduceMotion: settings.reduceMotion,
              matrixColors: settings.matrixColors,
              matrixRain: settings.matrixRain,
            ),
            if (child != null)
              ControllerNavigation(
                onBack: () {
                  if (_router.canPop()) _router.pop();
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileShell(
                      router: _router,
                      child: RemoteTextFields(child: child),
                    ),
                    CastBar(router: _router),
                    PlayerHostView(
                      builder: (now) =>
                          PlayPage(args: now.args, mini: now.mini),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ThemeMode.system,
    );
  }
}
