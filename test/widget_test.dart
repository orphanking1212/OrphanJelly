import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:orphanjelly/ui/settings_page.dart';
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

Widget _app(_MemorySettingsRepository repo) {
  return ProviderScope(
    overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
      ),
      home: const SettingsPage(),
    ),
  );
}

/// The app's RequestsPill animates forever, so pumpAndSettle would time out.
Future<void> _pumpRoute(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void _useWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('wide settings shell switches categories and saves changes',
      (tester) async {
    _useWindow(tester, const Size(1280, 900));
    final repo = _MemorySettingsRepository();
    await tester.pumpWidget(_app(repo));
    await _pumpRoute(tester);

    expect(find.text('Streaming quality'), findsOneWidget);
    expect(find.text('Look & feel'), findsNothing);

    final localDropdown = find.descendant(
      of: find.byKey(const Key('setting-local-bitrate')),
      matching: find.byType(DropdownButton<int>),
    );
    expect(localDropdown, findsOneWidget);
    await tester.tap(localDropdown);
    await _pumpRoute(tester);
    await tester.tap(find.text('4 Mbps (720p)').last);
    await _pumpRoute(tester);
    expect(repo.value.localBitrate, 4000000);

    await tester.tap(find.byKey(const Key('settings-nav-appearance')));
    await _pumpRoute(tester);
    expect(find.text('Look & feel'), findsOneWidget);
    expect(find.text('Streaming quality'), findsNothing);

    await tester.tap(find.byKey(const Key('setting-reduce-motion')));
    await tester.pump();
    expect(repo.value.reduceMotion, isTrue);
  });

  testWidgets('narrow settings uses a pushed category stack with back',
      (tester) async {
    _useWindow(tester, const Size(600, 900));
    final repo = _MemorySettingsRepository();
    await tester.pumpWidget(_app(repo));
    await _pumpRoute(tester);

    expect(find.byKey(const Key('settings-category-playback')), findsOneWidget);
    expect(find.text('Streaming quality'), findsNothing);

    await tester.tap(find.byKey(const Key('settings-category-playback')));
    await _pumpRoute(tester);
    expect(find.text('Streaming quality'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await _pumpRoute(tester);
    expect(find.byKey(const Key('settings-category-playback')), findsOneWidget);
  });

  testWidgets('reset action restores defaults after confirmation',
      (tester) async {
    _useWindow(tester, const Size(1280, 900));
    final repo = _MemorySettingsRepository(
      const AppSettings(localBitrate: 4000000, reduceMotion: true),
    );
    await tester.pumpWidget(_app(repo));
    await _pumpRoute(tester);

    await tester.tap(find.byKey(const Key('settings-nav-about')));
    await _pumpRoute(tester);
    await tester.tap(find.byKey(const Key('setting-reset')));
    await _pumpRoute(tester);
    expect(find.text('Reset settings?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await _pumpRoute(tester);
    expect(repo.value, const AppSettings());
  });
}
