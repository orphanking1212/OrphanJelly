import 'package:shared_preferences/shared_preferences.dart';
import '../kids.dart' show kKidsAges;
import 'app_settings.dart';

/// Persistence boundary for settings. Keeping this behind an interface makes
/// the controller easy to test and lets storage change without touching UI.
abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
  Future<void> reset();
}

/// SharedPreferences-backed repository. Keys from the previous settings
/// implementation are kept so existing users keep their choices.
class SharedPreferencesSettingsRepository implements SettingsRepository {
  static const localBitrateKey = 'bitrate_local';
  static const remoteBitrateKey = 'bitrate_remote';
  /// Missing in settings from before there was an automatic quality, where 0
  /// was simply what nobody had touched.
  static const knowsAutoKey = 'bitrate_knows_auto';
  static const videoEnhanceKey = 'video_enhance';
  static const voiceModeKey = 'voice_mode';
  static const evenVolumeKey = 'even_volume';
  static const hardwareDecodeKey = 'hardware_decode';
  static const seekStepKey = 'seek_step';
  static const autoplayNextKey = 'autoplay_next';
  static const resumePlaybackKey = 'resume_playback';
  static const startFullscreenKey = 'start_fullscreen';
  static const autoPipKey = 'auto_pip';
  static const subtitleSizeKey = 'subtitle_size';
  static const audioLanguageKey = 'audio_language';
  static const useServerThemeKey = 'use_server_theme';
  static const personalThemeKey = 'personal_theme';
  static const reduceMotionKey = 'reduce_motion';
  static const matrixColorsKey = 'matrix_colors';
  static const matrixRainKey = 'matrix_rain';
  static const accentColorKey = 'accent_color';
  static const homeLayoutKey = 'home_layout';
  static const savedLayoutsKey = 'saved_layouts';
  static const seerrUrlKey = 'seerr_url';
  static const seerrApiKeyKey = 'seerr_api_key';
  static const seerrSessionCookieKey = 'seerr_session_cookie';
  static const seerrUserNameKey = 'seerr_user_name';
  static const kidsOnKey = 'kids_on';
  static const kidsAgeKey = 'kids_age';
  static const kidsUnratedKey = 'kids_unrated';
  static const kidsPinKey = 'kids_pin';

  static const List<String> allKeys = [
    localBitrateKey,
    remoteBitrateKey,
    knowsAutoKey,
    videoEnhanceKey,
    voiceModeKey,
    evenVolumeKey,
    hardwareDecodeKey,
    seekStepKey,
    autoplayNextKey,
    resumePlaybackKey,
    startFullscreenKey,
    autoPipKey,
    subtitleSizeKey,
    audioLanguageKey,
    useServerThemeKey,
    personalThemeKey,
    reduceMotionKey,
    matrixColorsKey,
    matrixRainKey,
    accentColorKey,
    homeLayoutKey,
    savedLayoutsKey,
    seerrUrlKey,
    seerrApiKeyKey,
    seerrSessionCookieKey,
    seerrUserNameKey,
    kidsOnKey,
    kidsAgeKey,
    kidsUnratedKey,
    kidsPinKey,
  ];

  static T _read<T>(SharedPreferences prefs, String key, T fallback) {
    final value = prefs.get(key);
    return value is T ? value : fallback;
  }

  @override
  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    const d = AppSettings();

    final knowsAuto = _read<bool>(prefs, knowsAutoKey, false);
    int bitrate(String key) {
      final v = _read<int>(prefs, key, kAutoBitrate);
      return v == 0 && !knowsAuto ? kAutoBitrate : v;
    }

    final storedLocal = bitrate(localBitrateKey);
    final localBitrate = kBitrateOptions.any((o) => o.$1 == storedLocal)
        ? storedLocal
        : d.localBitrate;

    final storedRemote = bitrate(remoteBitrateKey);
    final remoteBitrate = kBitrateOptions.any((o) => o.$1 == storedRemote)
        ? storedRemote
        : d.remoteBitrate;

    final storedStep = _read<int>(prefs, seekStepKey, d.seekStep);
    final seekStep =
        kSeekStepOptions.contains(storedStep) ? storedStep : d.seekStep;

    final storedAudio = _read<String>(prefs, audioLanguageKey, d.audioLanguage);
    final audioLanguage = kAudioLanguageOptions.any((o) => o.$1 == storedAudio)
        ? storedAudio
        : d.audioLanguage;

    return AppSettings(
      localBitrate: localBitrate,
      remoteBitrate: remoteBitrate,
      videoEnhance: _read<int>(prefs, videoEnhanceKey, d.videoEnhance)
          .clamp(0, kVideoLevelLabels.length - 1)
          .toInt(),
      voiceMode: _read<int>(prefs, voiceModeKey, d.voiceMode)
          .clamp(0, kVoiceLabels.length - 1)
          .toInt(),
      hardwareDecode: HardwareDecodeMode.fromStored(
        prefs.get(hardwareDecodeKey),
      ),
      seekStep: seekStep,
      autoplayNext: _read<bool>(prefs, autoplayNextKey, d.autoplayNext),
      resumePlayback: _read<bool>(prefs, resumePlaybackKey, d.resumePlayback),
      startFullscreen:
          _read<bool>(prefs, startFullscreenKey, d.startFullscreen),
      autoPip: _read<bool>(prefs, autoPipKey, d.autoPip),
      evenVolume: _read<bool>(prefs, evenVolumeKey, d.evenVolume),
      subtitleSize: _read<int>(prefs, subtitleSizeKey, d.subtitleSize)
          .clamp(0, kSubtitleSizeLabels.length - 1)
          .toInt(),
      audioLanguage: audioLanguage,
      useServerTheme: _read<bool>(prefs, useServerThemeKey, d.useServerTheme),
      personalTheme: PersonalThemePreset.fromStored(
        prefs.get(personalThemeKey),
      ),
      reduceMotion: _read<bool>(prefs, reduceMotionKey, d.reduceMotion),
      matrixColors: _read<int>(prefs, matrixColorsKey, d.matrixColors)
          .clamp(0, kMatrixColorLabels.length - 1)
          .toInt(),
      matrixRain: _read<int>(prefs, matrixRainKey, d.matrixRain)
          .clamp(0, kMatrixRainLabels.length - 1)
          .toInt(),
      accentColor: kAccentOptions
              .any((o) => o.$1 == _read<int>(prefs, accentColorKey, 0))
          ? _read<int>(prefs, accentColorKey, 0)
          : 0,
      homeLayout: HomeLayout.decode(_read<String>(prefs, homeLayoutKey, '')),
      savedLayouts:
          HomeLayout.decodeList(_read<String>(prefs, savedLayoutsKey, '')),
      seerrUrl: _read<String>(prefs, seerrUrlKey, d.seerrUrl).trim(),
      seerrApiKey: _read<String>(prefs, seerrApiKeyKey, d.seerrApiKey).trim(),
      seerrSessionCookie:
          _read<String>(prefs, seerrSessionCookieKey, d.seerrSessionCookie)
              .trim(),
      seerrUserName:
          _read<String>(prefs, seerrUserNameKey, d.seerrUserName).trim(),
      kidsOn: _read<bool>(prefs, kidsOnKey, d.kidsOn),
      kidsAge: kKidsAges.any((a) => a.$1 == _read<int>(prefs, kidsAgeKey, d.kidsAge))
          ? _read<int>(prefs, kidsAgeKey, d.kidsAge)
          : d.kidsAge,
      kidsUnrated: _read<bool>(prefs, kidsUnratedKey, d.kidsUnrated),
      kidsPin: _read<String>(prefs, kidsPinKey, d.kidsPin),
    );
  }

  @override
  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setInt(localBitrateKey, settings.localBitrate),
      prefs.setInt(remoteBitrateKey, settings.remoteBitrate),
      prefs.setBool(knowsAutoKey, true),
      prefs.setInt(videoEnhanceKey, settings.videoEnhance),
      prefs.setInt(voiceModeKey, settings.voiceMode),
      prefs.setString(hardwareDecodeKey, settings.hardwareDecode.name),
      prefs.setInt(seekStepKey, settings.seekStep),
      prefs.setBool(autoplayNextKey, settings.autoplayNext),
      prefs.setBool(resumePlaybackKey, settings.resumePlayback),
      prefs.setBool(startFullscreenKey, settings.startFullscreen),
      prefs.setBool(autoPipKey, settings.autoPip),
      prefs.setBool(evenVolumeKey, settings.evenVolume),
      prefs.setInt(subtitleSizeKey, settings.subtitleSize),
      prefs.setString(audioLanguageKey, settings.audioLanguage),
      prefs.setBool(useServerThemeKey, settings.useServerTheme),
      prefs.setString(personalThemeKey, settings.personalTheme.name),
      prefs.setBool(reduceMotionKey, settings.reduceMotion),
      prefs.setInt(matrixColorsKey, settings.matrixColors),
      prefs.setInt(matrixRainKey, settings.matrixRain),
      prefs.setInt(accentColorKey, settings.accentColor),
      prefs.setString(homeLayoutKey, settings.homeLayout.encode()),
      prefs.setString(
          savedLayoutsKey, HomeLayout.encodeList(settings.savedLayouts)),
      prefs.setString(seerrUrlKey, settings.seerrUrl),
      prefs.setString(seerrApiKeyKey, settings.seerrApiKey),
      prefs.setString(seerrSessionCookieKey, settings.seerrSessionCookie),
      prefs.setString(seerrUserNameKey, settings.seerrUserName),
      prefs.setBool(kidsOnKey, settings.kidsOn),
      prefs.setInt(kidsAgeKey, settings.kidsAge),
      prefs.setBool(kidsUnratedKey, settings.kidsUnrated),
      prefs.setString(kidsPinKey, settings.kidsPin),
    ]);
  }

  @override
  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in allKeys) {
      await prefs.remove(key);
    }
  }
}
