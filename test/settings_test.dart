import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/settings/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySettingsRepository implements SettingsRepository {
  AppSettings value;
  int saves = 0;
  int resets = 0;
  bool failSaves = false;

  _MemorySettingsRepository([this.value = const AppSettings()]);

  @override
  Future<AppSettings> load() async => value;

  @override
  Future<void> save(AppSettings settings) async {
    if (failSaves) throw StateError('disk full');
    saves++;
    value = settings;
  }

  @override
  Future<void> reset() async {
    resets++;
    value = const AppSettings();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSettings', () {
    test('has sensible defaults', () {
      const s = AppSettings();
      expect(s.localBitrate, kAutoBitrate);
      expect(s.remoteBitrate, kAutoBitrate);
      expect(s.videoEnhance, 2);
      expect(s.voiceMode, 0);
      expect(s.hardwareDecode, HardwareDecodeMode.vaapiCopy);
      expect(s.seekStep, 10);
      expect(s.autoplayNext, isTrue);
      expect(s.resumePlayback, isTrue);
      expect(s.startFullscreen, isFalse);
      expect(s.autoPip, isTrue);
      expect(s.subtitleSize, 1);
      expect(s.audioLanguage, '');
      expect(s.useServerTheme, isTrue);
      expect(s.personalTheme, PersonalThemePreset.systemPreference);
      expect(s.reduceMotion, isFalse);
      expect(s.seerrUrl, '');
      expect(s.seerrApiKey, '');
      expect(s.hasSeerrConnection, isFalse);
      expect(PersonalThemePreset.values, hasLength(15));
      expect(
        PersonalThemePreset.fromStored('theme3'),
        PersonalThemePreset.mockflix,
      );
      expect(
        PersonalThemePreset.fromStored('uwuJapanese'),
        PersonalThemePreset.uwuJapanese,
      );
      expect(
        PersonalThemePreset.fromStored('bogus'),
        PersonalThemePreset.systemPreference,
      );
      expect(PersonalThemePreset.systemPreference.label, 'System Preference');
      expect(PersonalThemePreset.uwuJapanese.label, 'UwU Japanese Theme');
      expect(PersonalThemePreset.mockflix.label, 'Mockflix');
      expect(PersonalThemePreset.orphanStyle.label, 'OrphanStyle');
    });

    test('copyWith changes only the requested field and compares by value', () {
      const base = AppSettings();
      final changed = base.copyWith(
          localBitrate: 4000000,
          seekStep: 30,
          seerrUrl: 'https://requests.example.com',
          seerrApiKey: 'secret');
      expect(changed.localBitrate, 4000000);
      expect(changed.seekStep, 30);
      expect(changed.remoteBitrate, base.remoteBitrate);
      expect(changed.videoEnhance, base.videoEnhance);
      expect(changed.hasSeerrConnection, isTrue);
      expect(changed, isNot(base));
      expect(
          changed,
          equals(base.copyWith(
              localBitrate: 4000000,
              seekStep: 30,
              seerrUrl: 'https://requests.example.com',
              seerrApiKey: 'secret')));
      expect(
          changed.hashCode,
          base
              .copyWith(
                  localBitrate: 4000000,
                  seekStep: 30,
                  seerrUrl: 'https://requests.example.com',
                  seerrApiKey: 'secret')
              .hashCode);
    });

    test('derived player properties follow settings', () {
      expect(HardwareDecodeMode.auto.mpvValue, 'auto-safe');
      expect(HardwareDecodeMode.vaapiCopy.mpvValue, 'vaapi-copy');
      expect(HardwareDecodeMode.off.mpvValue, 'no');
      expect(HardwareDecodeMode.fromStored('off'), HardwareDecodeMode.off);
      expect(HardwareDecodeMode.fromStored('unknown'),
          HardwareDecodeMode.vaapiCopy);

      expect(subtitleProps(0)['sub-font-size'], '34');
      expect(subtitleProps(3)['sub-font-size'], '70');
      expect(subtitleProps(99)['sub-font-size'], '70');

      expect(videoProps(0)['vf'], '');
      expect(videoProps(1)['deband'], 'yes');
      expect(videoProps(3)['vf'], contains('deblock'));
      expect(audioProps(0)['af'], '');
      expect(audioProps(2)['af'], contains('acompressor'));
      expect(audioProps(0, even: true)['af'], 'lavfi=[$evenLoudness]');
      expect(audioProps(2, even: true)['af'], endsWith(',$evenLoudness]'));
      expect(audioProps(1)['af'], isNot(contains('format=')));
      expect(audioProps(1, downmix: true)['af'], startsWith('format=channels=stereo,'));
    });
  });

  group('SharedPreferencesSettingsRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('round-trips every setting', () async {
      final repo = SharedPreferencesSettingsRepository();
      const expected = AppSettings(
        localBitrate: 4000000,
        remoteBitrate: 2000000,
        videoEnhance: 3,
        voiceMode: 2,
        hardwareDecode: HardwareDecodeMode.off,
        seekStep: 30,
        autoplayNext: false,
        resumePlayback: false,
        startFullscreen: true,
        autoPip: false,
        subtitleSize: 3,
        audioLanguage: 'jpn',
        useServerTheme: false,
        personalTheme: PersonalThemePreset.orphanStyle,
        reduceMotion: true,
        seerrUrl: 'https://requests.example.com',
        seerrApiKey: 'seerr-key',
        seerrSessionCookie: 'connect.sid=session',
        seerrUserName: 'Alex',
      );

      await repo.save(expected);
      expect(await repo.load(), expected);

      await repo.reset();
      expect(await repo.load(), const AppSettings());
    });

    test('keeps choices saved with the original preference keys', () async {
      SharedPreferences.setMockInitialValues({
        'bitrate_local': 8000000,
        'bitrate_remote': 2000000,
        'video_enhance': 1,
        'voice_mode': 1,
      });

      final loaded = await SharedPreferencesSettingsRepository().load();
      expect(loaded.localBitrate, 8000000);
      expect(loaded.remoteBitrate, 2000000);
      expect(loaded.videoEnhance, 1);
      expect(loaded.voiceMode, 1);
      expect(loaded.hardwareDecode, HardwareDecodeMode.vaapiCopy);
      expect(loaded.autoplayNext, isTrue);
    });

    test('ignores corrupt or out-of-range stored values', () async {
      SharedPreferences.setMockInitialValues({
        'bitrate_local': 'not-an-int',
        'bitrate_remote': 123,
        'video_enhance': 99,
        'voice_mode': -4,
        'hardware_decode': 'nonsense',
        'seek_step': 7,
        'autoplay_next': 'yes',
        'subtitle_size': 10,
        'audio_language': 'xx',
        'personal_theme': 'not-a-theme',
        'seerr_url': 123,
        'seerr_api_key': false,
        'seerr_session_cookie': false,
        'seerr_user_name': 42,
      });

      final loaded = await SharedPreferencesSettingsRepository().load();
      const defaults = AppSettings();
      expect(loaded.localBitrate, defaults.localBitrate);
      expect(loaded.remoteBitrate, defaults.remoteBitrate);
      expect(loaded.videoEnhance, kVideoLevelLabels.length - 1);
      expect(loaded.voiceMode, 0);
      expect(loaded.hardwareDecode, HardwareDecodeMode.vaapiCopy);
      expect(loaded.seekStep, defaults.seekStep);
      expect(loaded.autoplayNext, defaults.autoplayNext);
      expect(loaded.subtitleSize, kSubtitleSizeLabels.length - 1);
      expect(loaded.audioLanguage, defaults.audioLanguage);
      expect(loaded.personalTheme, defaults.personalTheme);
      expect(loaded.seerrUrl, '');
      expect(loaded.seerrApiKey, '');
      expect(loaded.seerrSessionCookie, '');
      expect(loaded.seerrUserName, '');
    });
  });

  group('SettingsNotifier', () {
    test('loads, updates optimistically and persists each setter', () async {
      final repo = _MemorySettingsRepository(
        const AppSettings(localBitrate: 1000000),
      );
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final loaded = await container.read(settingsProvider.future);
      expect(loaded.localBitrate, 1000000);

      final notifier = container.read(settingsProvider.notifier);
      await notifier.setLocal(4000000);
      await notifier.setRemote(2000000);
      await notifier.setVideoEnhance(0);
      await notifier.setVoiceMode(2);
      await notifier.setHardwareDecode(HardwareDecodeMode.auto);
      await notifier.setSeekStep(15);
      await notifier.setAutoplayNext(false);
      await notifier.setResumePlayback(false);
      await notifier.setStartFullscreen(true);
      await notifier.setSubtitleSize(2);
      await notifier.setAudioLanguage('spa');
      await notifier.setUseServerTheme(false);
      await notifier.setPersonalTheme(PersonalThemePreset.uwuJapanese);
      await notifier.setReduceMotion(true);

      final state = container.read(settingsProvider).value!;
      expect(state.localBitrate, 4000000);
      expect(state.remoteBitrate, 2000000);
      expect(state.videoEnhance, 0);
      expect(state.voiceMode, 2);
      expect(state.hardwareDecode, HardwareDecodeMode.auto);
      expect(state.seekStep, 15);
      expect(state.autoplayNext, isFalse);
      expect(state.resumePlayback, isFalse);
      expect(state.startFullscreen, isTrue);
      expect(state.subtitleSize, 2);
      expect(state.audioLanguage, 'spa');
      expect(state.useServerTheme, isFalse);
      expect(state.personalTheme, PersonalThemePreset.uwuJapanese);
      expect(state.reduceMotion, isTrue);
      expect(repo.value, state);
      expect(repo.saves, 14);
    });

    test('saves a native Seerr connection', () async {
      final repo = _MemorySettingsRepository();
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      await container.read(settingsProvider.notifier).setSeerrConnection(
            url: '  https://requests.example.com/  ',
            apiKey: '  secret-key  ',
          );

      final state = container.read(settingsProvider).value!;
      expect(state.seerrUrl, 'https://requests.example.com/');
      expect(state.seerrApiKey, 'secret-key');
      expect(state.hasSeerrConnection, isTrue);
      expect(repo.value, state);
    });

    test('URL alone connects and a session can be saved or cleared', () async {
      final repo = _MemorySettingsRepository();
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      final notifier = container.read(settingsProvider.notifier);
      await notifier.setSeerrConnection(url: 'https://requests.example.com');

      var state = container.read(settingsProvider).value!;
      expect(state.seerrUrl, 'https://requests.example.com');
      expect(state.seerrApiKey, '');
      expect(state.hasSeerrConnection, isTrue);
      expect(state.hasSeerrAuth, isFalse);

      await notifier.setSeerrSession(
        sessionCookie: '  connect.sid=abc  ',
        userName: '  Alex  ',
      );
      state = container.read(settingsProvider).value!;
      expect(state.seerrSessionCookie, 'connect.sid=abc');
      expect(state.seerrUserName, 'Alex');
      expect(state.hasSeerrAuth, isTrue);

      // Changing the server address drops the old server's session.
      await notifier.setSeerrConnection(url: 'https://other.example.com');
      state = container.read(settingsProvider).value!;
      expect(state.seerrSessionCookie, '');
      expect(state.seerrUserName, '');

      await notifier.setSeerrSession(
        sessionCookie: 'connect.sid=abc',
        userName: 'Alex',
      );
      await notifier.clearSeerrSession();
      state = container.read(settingsProvider).value!;
      expect(state.seerrSessionCookie, '');
      expect(state.seerrUserName, '');
      expect(state.hasSeerrAuth, isFalse);
      expect(repo.value, state);
    });

    test('applySetup saves onboarding choices in one write', () async {
      final repo = _MemorySettingsRepository();
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      await container.read(settingsProvider.notifier).applySetup(
            useServerTheme: false,
            personalTheme: PersonalThemePreset.mockflix,
            hardwareDecode: HardwareDecodeMode.auto,
            videoEnhance: 1,
          );

      final state = container.read(settingsProvider).value!;
      expect(state.useServerTheme, isFalse);
      expect(state.personalTheme, PersonalThemePreset.mockflix);
      expect(state.hardwareDecode, HardwareDecodeMode.auto);
      expect(state.videoEnhance, 1);
      expect(repo.value, state);
      expect(repo.saves, 1);
    });

    test('rolls back the state when persisting fails', () async {
      final repo = _MemorySettingsRepository(
        const AppSettings(localBitrate: 1000000),
      );
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      repo.failSaves = true;

      await expectLater(
        container.read(settingsProvider.notifier).setLocal(8000000),
        throwsStateError,
      );
      expect(container.read(settingsProvider).value!.localBitrate, 1000000);
    });

    test('reset restores defaults and clears the repository', () async {
      final repo = _MemorySettingsRepository(
        const AppSettings(localBitrate: 4000000, reduceMotion: true),
      );
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      await container.read(settingsProvider.notifier).reset();

      expect(container.read(settingsProvider).value, const AppSettings());
      expect(repo.value, const AppSettings());
      expect(repo.resets, 1);
    });
  });
}
