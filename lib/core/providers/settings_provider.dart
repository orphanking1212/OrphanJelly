import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../kids.dart';
import '../settings/app_settings.dart';
import '../settings/settings_repository.dart';

export '../settings/app_settings.dart';

/// Storage implementation used by [SettingsNotifier]. Override in tests or
/// swap for a different backend without changing any settings UI.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SharedPreferencesSettingsRepository(),
);

/// Changes whenever kids mode shows other titles than before; lists watch it.
final kidsRulesProvider = Provider<(bool, int, bool)>((ref) => ref.watch(settingsProvider.select((s) =>
    (s.value?.kidsOn ?? false, s.value?.kidsAge ?? 0, s.value?.kidsUnrated ?? false))));

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);

  @override
  Future<AppSettings> build() async => _kids(await _repository.load());

  /// Tells the filter in front of the server's answers what is allowed.
  static AppSettings _kids(AppSettings s) {
    Kids.on = s.kidsOn;
    Kids.age = s.kidsAge;
    Kids.unrated = s.kidsUnrated;
    return s;
  }

  AppSettings get _current => state.value ?? const AppSettings();

  /// Applies a change optimistically so controls feel instant, then persists
  /// it. If writing fails the previous value is restored and the error bubbles
  /// up so the UI can report it.
  Future<void> _update(AppSettings next) async {
    final previous = state.value;
    state = AsyncData(_kids(next));
    try {
      await _repository.save(next);
    } catch (error, stackTrace) {
      if (previous != null) state = AsyncData(_kids(previous));
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> setKids({bool? on, int? age, bool? unrated, String? pin}) =>
      _update(_current.copyWith(kidsOn: on, kidsAge: age, kidsUnrated: unrated, kidsPin: pin));

  Future<void> setLocal(int v) => _update(_current.copyWith(localBitrate: v));
  Future<void> setRemote(int v) => _update(_current.copyWith(remoteBitrate: v));
  Future<void> setVideoEnhance(int v) =>
      _update(_current.copyWith(videoEnhance: v));
  Future<void> setVoiceMode(int v) => _update(_current.copyWith(voiceMode: v));
  Future<void> setHardwareDecode(HardwareDecodeMode v) =>
      _update(_current.copyWith(hardwareDecode: v));
  Future<void> setSeekStep(int v) => _update(_current.copyWith(seekStep: v));
  Future<void> setAutoplayNext(bool v) =>
      _update(_current.copyWith(autoplayNext: v));
  Future<void> setResumePlayback(bool v) =>
      _update(_current.copyWith(resumePlayback: v));
  Future<void> setStartFullscreen(bool v) =>
      _update(_current.copyWith(startFullscreen: v));
  Future<void> setEvenVolume(bool v) =>
      _update(_current.copyWith(evenVolume: v));
  Future<void> setAutoPip(bool v) => _update(_current.copyWith(autoPip: v));
  Future<void> setSubtitleSize(int v) =>
      _update(_current.copyWith(subtitleSize: v));
  Future<void> setAudioLanguage(String v) =>
      _update(_current.copyWith(audioLanguage: v));
  Future<void> setUseServerTheme(bool v) =>
      _update(_current.copyWith(useServerTheme: v));
  Future<void> setPersonalTheme(PersonalThemePreset v) =>
      _update(_current.copyWith(personalTheme: v));
  Future<void> setReduceMotion(bool v) =>
      _update(_current.copyWith(reduceMotion: v));

  /// Picks a personal look, which also turns server branding off.
  Future<void> chooseTheme(PersonalThemePreset v) =>
      _update(_current.copyWith(personalTheme: v, useServerTheme: false));
  Future<void> setMatrixColors(int v) =>
      _update(_current.copyWith(matrixColors: v));
  Future<void> setMatrixRain(int v) =>
      _update(_current.copyWith(matrixRain: v));
  Future<void> setAccentColor(int v) =>
      _update(_current.copyWith(accentColor: v));
  Future<void> setHomeLayout(HomeLayout v) =>
      _update(_current.copyWith(homeLayout: v));

  /// Adds a named layout, replacing one with the same name.
  Future<void> saveLayoutAs(HomeLayout v) => _update(_current.copyWith(
        savedLayouts: [
          for (final l in _current.savedLayouts)
            if (l.name != v.name) l,
          v,
        ],
      ));
  Future<void> deleteLayout(String name) => _update(_current.copyWith(
        savedLayouts: [
          for (final l in _current.savedLayouts)
            if (l.name != name) l,
        ],
      ));

  static String _trimUrl(String value) =>
      value.trim().replaceAll(RegExp(r'/+$'), '');

  Future<void> setSeerrConnection({
    required String url,
    String apiKey = '',
  }) {
    final current = _current;
    final urlChanged =
        _trimUrl(current.seerrUrl) != _trimUrl(url);
    return _update(current.copyWith(
      seerrUrl: url.trim(),
      seerrApiKey: apiKey.trim(),
      // A session cookie belongs to the previous server address.
      seerrSessionCookie: urlChanged ? '' : current.seerrSessionCookie,
      seerrUserName: urlChanged ? '' : current.seerrUserName,
    ));
  }

  Future<void> setSeerrSession({
    required String sessionCookie,
    String? userName,
  }) =>
      _update(_current.copyWith(
        seerrSessionCookie: sessionCookie.trim(),
        seerrUserName: (userName ?? '').trim(),
      ));

  Future<void> clearSeerrSession() =>
      _update(_current.copyWith(
        seerrSessionCookie: '',
        seerrUserName: '',
      ));

  /// Saves the choices made in first-run setup in one write. Recommended
  /// playback values are optional so setup can keep existing defaults when
  /// system checks are unavailable.
  Future<void> applySetup({
    required bool useServerTheme,
    required PersonalThemePreset personalTheme,
    HardwareDecodeMode? hardwareDecode,
    int? videoEnhance,
  }) =>
      _update(_current.copyWith(
        useServerTheme: useServerTheme,
        personalTheme: personalTheme,
        hardwareDecode: hardwareDecode,
        videoEnhance: videoEnhance,
      ));

  /// Restores every setting to its default and removes stored overrides.
  Future<void> reset() async {
    final previous = state.value;
    state = const AsyncData(AppSettings());
    try {
      await _repository.reset();
    } catch (error, stackTrace) {
      if (previous != null) state = AsyncData(_kids(previous));
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// A layout being tried out on the real home screen, not saved yet.
class LayoutTrialNotifier extends Notifier<HomeLayout?> {
  @override
  HomeLayout? build() => null;
  void start(HomeLayout v) => state = v;
  void end() => state = null;
}

final layoutTrialProvider =
    NotifierProvider<LayoutTrialNotifier, HomeLayout?>(LayoutTrialNotifier.new);

/// The layout the home screen should show right now.
final activeLayoutProvider = Provider<HomeLayout>((ref) =>
    ref.watch(layoutTrialProvider) ??
    ref.watch(settingsProvider.select((s) => s.value?.homeLayout)) ??
    const HomeLayout());
