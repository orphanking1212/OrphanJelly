import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/core/startup/startup_repository.dart';
import 'package:orphanjelly/core/startup/system_requirements.dart';
import 'package:orphanjelly/ui/boot_page.dart';
import 'package:orphanjelly/ui/onboarding_page.dart';
import 'package:material_ui/material_ui.dart';

class _MemorySettingsRepository implements SettingsRepository {
  AppSettings value = const AppSettings();
  int saves = 0;

  @override
  Future<AppSettings> load() async => value;

  @override
  Future<void> save(AppSettings settings) async {
    saves++;
    value = settings;
  }

  @override
  Future<void> reset() async {
    value = const AppSettings();
  }
}

class _FakeStartupRepository implements StartupRepository {
  bool complete;
  _FakeStartupRepository({this.complete = false});

  @override
  Future<bool> isOnboardingComplete() async => complete;

  @override
  Future<void> markOnboardingComplete() async {
    complete = true;
  }

  @override
  Future<void> resetOnboarding() async {
    complete = false;
  }
}

SystemReport _report({
  bool renderNode = true,
  int cores = 8,
}) =>
    SystemReport.fromFacts(SystemFacts(
      os: 'linux',
      architecture: 'linux_x64',
      cpuCores: cores,
      memoryMb: 8192,
      hasRenderNode: renderNode,
      hasDisplaySession: true,
      storageWritable: true,
      hasNetwork: true,
    ));

Widget _onboardingApp({
  required _MemorySettingsRepository settings,
  required _FakeStartupRepository startup,
  required SystemReport report,
}) {
  final router = GoRouter(
    initialLocation: '/onboarding',
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (_, __) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/boot',
        builder: (_, __) => const Scaffold(body: Text('boot-route')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
      startupRepositoryProvider.overrideWithValue(startup),
      systemRequirementsProvider.overrideWith((ref) async => report),
    ],
    child: MaterialApp.router(
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
      ),
      routerConfig: router,
    ),
  );
}

void main() {
  testWidgets('first-run flow chooses a personal theme and saves setup',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = _MemorySettingsRepository();
    final startup = _FakeStartupRepository();
    await tester.pumpWidget(_onboardingApp(
      settings: settings,
      startup: startup,
      report: _report(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to OrphanJelly'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();

    expect(find.text('How should OrphanJelly look?'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-branding-server')), findsOneWidget);
    expect(
        find.byKey(const Key('onboarding-branding-personal')), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-branding-personal')));
    await tester.pumpAndSettle();
    for (final name in [
      'systemPreference',
      'uwuJapanese',
      'mockflix',
      'orphanStyle',
    ]) {
      expect(find.byKey(Key('onboarding-theme-$name')), findsOneWidget);
    }
    expect(find.text('System Preference'), findsOneWidget);
    expect(find.text('UwU Japanese Theme'), findsOneWidget);
    expect(find.text('Mockflix'), findsOneWidget);
    expect(find.text('OrphanStyle'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-theme-uwuJapanese')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('System check'), findsOneWidget);
    expect(find.text('Operating system'), findsOneWidget);
    expect(find.text('Graphics & hardware decoding'), findsOneWidget);
    expect(
        find.byKey(const Key('onboarding-apply-recommended')), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Skip for now'), findsOneWidget); // Seerr
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Ready to go'), findsOneWidget);
    expect(
      find.text('Personal choice · UwU Japanese Theme'),
      findsOneWidget,
    );
    expect(find.text('VAAPI copy (recommended)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('boot-route'), findsOneWidget);
    expect(startup.complete, isTrue);
    expect(settings.value.useServerTheme, isFalse);
    expect(settings.value.personalTheme, PersonalThemePreset.uwuJapanese);
    expect(settings.value.hardwareDecode, HardwareDecodeMode.vaapiCopy);
    expect(settings.value.videoEnhance, 2);
  });

  testWidgets('server branding path can skip recommended playback defaults',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = _MemorySettingsRepository();
    final startup = _FakeStartupRepository();
    await tester.pumpWidget(_onboardingApp(
      settings: settings,
      startup: startup,
      report: _report(renderNode: false, cores: 1),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    // Leave the server branding choice selected.
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('onboarding-apply-recommended')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-apply-recommended')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Skip for now'), findsOneWidget); // Seerr
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();

    expect(find.text('Server branding'), findsOneWidget);
    expect(find.text('Keep current setting'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('boot-route'), findsOneWidget);
    expect(startup.complete, isTrue);
    expect(settings.value.useServerTheme, isTrue);
    expect(settings.value.hardwareDecode, HardwareDecodeMode.vaapiCopy);
    expect(settings.value.videoEnhance, 2);
  });

  testWidgets('mobile-sized layout completes onboarding without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = _MemorySettingsRepository();
    final startup = _FakeStartupRepository();
    await tester.pumpWidget(_onboardingApp(
      settings: settings,
      startup: startup,
      report: _report(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-branding-personal')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const Key('onboarding-theme-orphanStyle')), findsOneWidget);

    // The system check is below the fold on a phone; reveal the footer button
    // by scrolling the content, then continue.
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('System check'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('boot-route'), findsOneWidget);
  });

  testWidgets('first boot redirects to onboarding before loading a session',
      (tester) async {
    final startup = _FakeStartupRepository(complete: false);
    final router = GoRouter(
      initialLocation: '/boot',
      routes: [
        GoRoute(path: '/boot', builder: (_, __) => const BootPage()),
        GoRoute(
          path: '/onboarding',
          builder: (_, __) => const Scaffold(body: Text('onboarding-route')),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [startupRepositoryProvider.overrideWithValue(startup)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(find.text('onboarding-route'), findsOneWidget);
  });
}
