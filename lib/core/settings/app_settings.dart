import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/foundation.dart' show listEquals;
import '../platform.dart';
import 'home_layout.dart';

export 'home_layout.dart';

/// The app picks the bitrate and changes it while playing.
const int kAutoBitrate = -1;

/// (bitrate in bits per second, label). 0 = original quality / direct play.
/// Everything but automatic is kept to exactly.
const List<(int, String)> kBitrateOptions = [
  (kAutoBitrate, 'Automatic (recommended)'),
  (0, 'Original quality (direct play)'),
  (20000000, '20 Mbps (1080p high)'),
  (10000000, '10 Mbps (1080p)'),
  (8000000, '8 Mbps (1080p)'),
  (4000000, '4 Mbps (720p)'),
  (2000000, '2 Mbps (480p)'),
  (1000000, '1 Mbps (360p)'),
];

const List<String> kVideoLevelLabels = ['Off', 'Light', 'Medium', 'Strong'];
const List<String> kVoiceLabels = [
  'Off',
  'Voice boost',
  'Voice boost + night mode',
];

const List<int> kSeekStepOptions = [5, 10, 15, 30];

const List<String> kSubtitleSizeLabels = [
  'Small',
  'Medium',
  'Large',
  'Extra large',
];

/// (Jellyfin/ISO language code, label). Empty code = keep the server/mpv default.
const List<(String, String)> kAudioLanguageOptions = [
  ('', 'Automatic'),
  ('eng', 'English'),
  ('spa', 'Spanish'),
  ('fra', 'French'),
  ('deu', 'German'),
  ('ita', 'Italian'),
  ('por', 'Portuguese'),
  ('jpn', 'Japanese'),
  ('kor', 'Korean'),
  ('zho', 'Chinese'),
  ('rus', 'Russian'),
  ('hin', 'Hindi'),
  ('ara', 'Arabic'),
];

/// How the theme picker groups the presets.
enum ThemeGroup {
  essentials('Essentials'),
  streaming('Streaming service mocks'),
  movies('Movie worlds'),
  digital('Digital');

  const ThemeGroup(this.label);
  final String label;
}

/// Personal looks shown in first-run setup and appearance settings. Add new
/// ones at the end: old versions stored the position.
enum PersonalThemePreset {
  systemPreference(
    'System Preference',
    'Follows your operating system\'s light or dark appearance.',
    ThemeGroup.essentials,
    '',
  ),
  uwuJapanese(
    'UwU Japanese Theme',
    'A soft sakura pink look with drifting petals and rounded cards.',
    ThemeGroup.essentials,
    'UwUFlix',
  ),
  mockflix(
    'Mockflix',
    'A bold red-and-black cinema style with sharp corners.',
    ThemeGroup.streaming,
    'MOCKFLIX',
  ),
  orphanStyle(
    'OrphanStyle',
    "Orphan's Way",
    ThemeGroup.essentials,
    'ORPHANFLIX',
  ),
  digitalRain(
    'Matrix Rain',
    'Falling code on black. Choose how much rain and how many colours.',
    ThemeGroup.digital,
    'THE ORPHANAGE',
  ),
  neonGrid(
    'Neon Grid',
    'A glowing cyan horizon with orange highlights.',
    ThemeGroup.digital,
    'ORPHANGRID',
  ),
  mousePlus(
    'Mouse Plus',
    'Deep midnight blue with bright, rounded cards.',
    ThemeGroup.streaming,
    'MOUSE+',
  ),
  hoola(
    'Hoola',
    'Near black with a fresh green accent.',
    ThemeGroup.streaming,
    'hoola',
  ),
  maxxed(
    'Maxxed',
    'Royal violet fading into blue.',
    ThemeGroup.streaming,
    'MAXXED',
  ),
  primeTime(
    'PrimeTime',
    'Slate blue with a sky blue accent.',
    ThemeGroup.streaming,
    'primetime',
  ),
  farGalaxy(
    'Far Galaxy',
    'Opening-crawl yellow over a quiet field of stars.',
    ThemeGroup.movies,
    'FAR GALAXY',
  ),
  heroAssembly(
    'Hero Assembly',
    'Armour red and gold on dark steel.',
    ThemeGroup.movies,
    'ASSEMBLE',
  ),
  darkCity(
    'Dark City',
    'Rain-soaked graphite with a signal-lamp amber.',
    ThemeGroup.movies,
    'DARK CITY',
  ),
  wizardSchool(
    'Wizard School',
    'Candlelit burgundy and old gold.',
    ThemeGroup.movies,
    'WIZARDRY',
  ),
  ringQuest(
    'Ring Quest',
    'Forest green, weathered leather and a glint of gold.',
    ThemeGroup.movies,
    'RING QUEST',
  );

  const PersonalThemePreset(
      this.label, this.description, this.group, this.wordmark);

  final String label;
  final String description;
  final ThemeGroup group;

  /// Name shown in the header. Empty means the server's own name.
  final String wordmark;

  static PersonalThemePreset fromStored(Object? raw) {
    if (raw is int && raw >= 0 && raw < values.length) return values[raw];
    if (raw is String) {
      // Migrate the original placeholder names so saved choices keep their
      // slot when themes were replaced with real styles.
      switch (raw) {
        case 'theme1':
          return PersonalThemePreset.systemPreference;
        case 'theme2':
          return PersonalThemePreset.uwuJapanese;
        case 'theme3':
          return PersonalThemePreset.mockflix;
        case 'theme4':
          return PersonalThemePreset.orphanStyle;
      }
      for (final preset in values) {
        if (preset.name == raw) return preset;
      }
    }
    return PersonalThemePreset.systemPreference;
  }
}

/// Matrix Rain: how far the code strays from plain green.
const List<String> kMatrixColorLabels = [
  'Classic green',
  'Green and teal',
  'Cool mix',
  'Neon mix',
  'Full spectrum',
];
const List<String> kMatrixRainLabels = ['Off', 'Light', 'Steady', 'Downpour'];

/// Accent colours that can replace a personal theme's own. 0 = theme default.
const List<(int, String)> kAccentOptions = [
  (0, 'Theme default'),
  (0xFFE5484D, 'Red'),
  (0xFFF76B15, 'Orange'),
  (0xFFFFC53D, 'Gold'),
  (0xFF46A758, 'Green'),
  (0xFF12A594, 'Teal'),
  (0xFF0090FF, 'Blue'),
  (0xFF6E56CF, 'Violet'),
  (0xFFD6409F, 'Pink'),
  (0xFFB0B4BA, 'Silver'),
];

/// How mpv should decode video. "VAAPI copy" is the default because the
/// denoise/sharpen chain is a CPU filter and needs frames in system memory.
enum HardwareDecodeMode {
  auto(
    mpvValue: 'auto-safe',
    label: 'Automatic',
    description:
        'Let the player choose a hardware decoder when one is available.',
  ),
  vaapiCopy(
    mpvValue: 'vaapi-copy',
    label: 'VAAPI copy (recommended)',
    description:
        'Decodes on the GPU and copies frames back, keeping video polish filters sharp.',
  ),
  off(
    mpvValue: 'no',
    label: 'Off (software)',
    description:
        'Decodes on the CPU. Uses more power, but works on every system.',
  );

  const HardwareDecodeMode({
    required this.mpvValue,
    required this.label,
    required this.description,
  });

  final String mpvValue;
  String get platformValue => this != off &&
          (Platform.isAndroid || Platform.isIOS)
      ? 'auto-safe'
      : this == vaapiCopy && !Platform.isLinux
          ? 'auto-copy'
          : mpvValue;
  final String label;
  final String description;

  static HardwareDecodeMode fromStored(Object? raw) {
    if (raw is int && raw >= 0 && raw < values.length) return values[raw];
    if (raw is String) {
      for (final mode in values) {
        if (mode.name == raw || mode.mpvValue == raw) return mode;
      }
    }
    return HardwareDecodeMode.vaapiCopy;
  }
}

/// mpv-side enhancement. Nothing here is a CPU video filter, so hardware
/// decoding stays on. Everything can be changed while playing.
///
/// Video polish (0-3): GPU denoise shader + mpv's built-in GPU debanding +
/// light sharpening.
Map<String, String> videoProps(int level) {
  if (Platform.isAndroid || Platform.isIOS) {
    // Phones, tablets and TV sticks: GPU-only polish. No CPU `vf` chain and
    // no user shaders, which are too heavy for mobile hardware.
    final m = level.clamp(0, 3).toInt();
    return {
      'scale': 'bilinear',
      'cscale': 'bilinear',
      'deband': m == 0 ? 'no' : 'yes',
      'deband-iterations': '1',
      'contrast': const ['0', '0', '2', '4'][m],
      'saturation': const ['0', '0', '4', '6'][m],
      'vf': '',
      'glsl-shaders': '',
    };
  }
  final v = level.clamp(0, 3).toInt();
  final home = Platform.environment['HOME'] ?? '';
  final fsrcnnx = '$home/.config/mpv/shaders/FSRCNNX_x2_8-0-4-1.glsl';
  final haveFsrcnnx = !kIsWeb && File(fsrcnnx).existsSync();
  const denoise = [
    '',
    'hqdn3d=2:1.5:3:2',
    'hqdn3d=4:3:6:4.5',
    'lavfi=[deblock=filter=weak:block=8,hqdn3d=3:2:6:4.5]',
  ];
  const sharpen = [
    '',
    '',
    'unsharp=5:5:0.6:3:3:0.3',
    'unsharp=5:5:0.8:3:3:0.4',
  ];
  const contrast = ['0', '0', '2', '4'];
  const saturation = ['0', '0', '4', '6'];
  final chain = [denoise[v], sharpen[v]].where((x) => x.isNotEmpty).join(',');
  return {
    'scale': 'ewa_lanczossharp',
    'cscale': 'ewa_lanczossharp',
    'deband': v == 0 ? 'no' : 'yes',
    'deband-iterations': '2',
    'deband-threshold': '48',
    'deband-range': '16',
    'deband-grain': v == 3 ? '12' : '6',
    // CPU filters: need hwdec=vaapi-copy, which is set when playback starts.
    'vf': chain,
    'contrast': contrast[v],
    'saturation': saturation[v],
    'glsl-shaders': (v >= 2 && haveFsrcnnx) ? fsrcnnx : '',
  };
}

/// GLSL source for mpv's `glsl-shaders` (luma bilateral denoise, GPU).
/// Edge-preserving: pixels are averaged with neighbours only when similar.
String denoiseShader(int level) {
  final v = level.clamp(1, 3).toInt();
  const sigmaRange = [0.0, 0.025, 0.045, 0.07];
  const sigmaSpace = [0.0, 1.0, 1.3, 1.6];
  return '''
//!HOOK LUMA
//!BIND HOOKED
//!DESC OrphanJelly luma denoise (bilateral)

#define SIGMA_S ${sigmaSpace[v]}
#define SIGMA_R ${sigmaRange[v]}

vec4 hook() {
    float c = HOOKED_tex(HOOKED_pos).x;
    float sum = 0.0;
    float wsum = 0.0;
    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            float p = HOOKED_texOff(vec2(float(x), float(y))).x;
            float ws = exp(-float(x * x + y * y) / (2.0 * SIGMA_S * SIGMA_S));
            float d = p - c;
            float wr = exp(-(d * d) / (2.0 * SIGMA_R * SIGMA_R));
            float w = ws * wr;
            sum += p * w;
            wsum += w;
        }
    }
    return vec4(sum / wsum, 0.0, 0.0, 1.0);
}
''';
}

/// Voice mode (1) lifts speech and evens out loud scenes. Night mode (2) goes
/// further: speech, quiet scenes and explosions end up about equally loud.
/// The same on every system; web/enhance.js does it for browsers.
/// [downmix]: surround sound on stereo speakers. Films keep dialogue in the
/// centre channel, so that one is made louder before everything is mixed.
///
/// [even] brings everything to the same loudness, whatever it was recorded at,
/// and leaves the difference between whispers and explosions in place.
Map<String, String> audioProps(int mode,
    {bool downmix = false, bool even = false}) {
  final m = mode.clamp(0, 2).toInt();
  if (m == 0) {
    return {
      'audio-swresample-o': '',
      'af': even
          ? '${downmix ? 'format=channels=stereo,' : ''}lavfi=[$evenLoudness]'
          : '',
    };
  }
  final chain = m == 1
      ? 'highpass=f=80,'
          'equalizer=f=250:t=q:w=1:g=-3,'
          'equalizer=f=1800:t=q:w=0.8:g=5,'
          'equalizer=f=3500:t=q:w=1:g=4,'
          'equalizer=f=7500:t=q:w=1:g=-2,'
          'acompressor=threshold=-34dB:ratio=3:attack=8:release=220:makeup=8:knee=6,'
          'alimiter=limit=0.9:level=0'
      : 'highpass=f=90,'
          'bass=f=160:g=-9,'
          'equalizer=f=1800:t=q:w=0.8:g=5,'
          'equalizer=f=3500:t=q:w=1:g=3,'
          'equalizer=f=8000:t=q:w=0.8:g=-4,'
          'acompressor=threshold=-42dB:ratio=5:attack=5:release=350:makeup=14:knee=6,'
          'acompressor=threshold=-24dB:ratio=12:attack=2:release=150:knee=3:makeup=3.5,'
          'alimiter=limit=0.7:level=0';
  return {
    'audio-swresample-o':
        downmix ? 'center_mix_level=1.1,surround_mix_level=0.5' : '',
    'af': '${downmix ? 'format=channels=stereo,' : ''}'
        'lavfi=[$chain${even ? ',$evenLoudness' : ''}]',
  };
}

/// -18 LUFS: loud enough for a phone, with room left for loud scenes. The
/// filter works at 192 kHz, which no speaker needs.
const evenLoudness = 'loudnorm=I=-18:TP=-1.5:LRA=11,aresample=48000';

/// For a player without those filters, e.g. a very small system library.
const plainVoice =
    'lavfi=[equalizer=f=1800:t=q:w=0.8:g=6,equalizer=f=3500:t=q:w=1:g=4,'
    'equalizer=f=80:t=q:w=0.7:g=-10]';

/// Player-side subtitle appearance. Sizes are mpv font sizes in pixels.
Map<String, String> subtitleProps(int sizeLevel) {
  final v = sizeLevel.clamp(0, kSubtitleSizeLabels.length - 1).toInt();
  const sizes = [34, 44, 56, 70];
  return {
    'sub-font-size': '${sizes[v]}',
  };
}

/// All user-configurable app settings. Immutable and value-comparable so it
/// can be persisted, tested and used directly as Riverpod state.
class AppSettings {
  final int localBitrate;
  final int remoteBitrate;
  final int videoEnhance;
  final int voiceMode;

  /// Every film and episode about equally loud.
  final bool evenVolume;
  final HardwareDecodeMode hardwareDecode;
  final int seekStep;
  final bool autoplayNext;
  final bool resumePlayback;
  final bool startFullscreen;
  final bool autoPip;
  final int subtitleSize;
  final String audioLanguage;
  final bool useServerTheme;
  final PersonalThemePreset personalTheme;
  final bool reduceMotion;
  final int matrixColors;
  final int matrixRain;
  final int accentColor;
  final HomeLayout homeLayout;
  final List<HomeLayout> savedLayouts;
  final String seerrUrl;
  final String seerrApiKey;
  final String seerrSessionCookie;
  final String seerrUserName;
  final bool kidsOn;
  final int kidsAge;
  final bool kidsUnrated;
  final String kidsPin;

  const AppSettings({
    this.localBitrate = kAutoBitrate,
    this.remoteBitrate = kAutoBitrate,
    this.videoEnhance = 2,
    this.voiceMode = 0,
    this.evenVolume = true,
    this.hardwareDecode = HardwareDecodeMode.vaapiCopy,
    this.seekStep = 10,
    this.autoplayNext = true,
    this.resumePlayback = true,
    this.startFullscreen = false,
    this.autoPip = true,
    this.subtitleSize = 1,
    this.audioLanguage = '',
    this.useServerTheme = true,
    this.personalTheme = PersonalThemePreset.systemPreference,
    this.reduceMotion = false,
    this.matrixColors = 0,
    this.matrixRain = 2,
    this.accentColor = 0,
    this.homeLayout = const HomeLayout(),
    this.savedLayouts = const [],
    this.seerrUrl = '',
    this.seerrApiKey = '',
    this.seerrSessionCookie = '',
    this.seerrUserName = '',
    this.kidsOn = false,
    this.kidsAge = 10,
    this.kidsUnrated = false,
    this.kidsPin = '',
  });

  /// A Seerr server address is enough to connect; signing in or supplying an
  /// API key is optional and unlocks Discover and Requests.
  bool get hasSeerrConnection => seerrUrl.trim().isNotEmpty;

  bool get hasSeerrAuth =>
      seerrApiKey.trim().isNotEmpty || seerrSessionCookie.trim().isNotEmpty;

  bool get hasSeerrSession => seerrSessionCookie.trim().isNotEmpty;

  AppSettings copyWith({
    int? localBitrate,
    int? remoteBitrate,
    int? videoEnhance,
    int? voiceMode,
    bool? evenVolume,
    HardwareDecodeMode? hardwareDecode,
    int? seekStep,
    bool? autoplayNext,
    bool? resumePlayback,
    bool? startFullscreen,
    bool? autoPip,
    int? subtitleSize,
    String? audioLanguage,
    bool? useServerTheme,
    PersonalThemePreset? personalTheme,
    bool? reduceMotion,
    int? matrixColors,
    int? matrixRain,
    int? accentColor,
    HomeLayout? homeLayout,
    List<HomeLayout>? savedLayouts,
    String? seerrUrl,
    String? seerrApiKey,
    String? seerrSessionCookie,
    String? seerrUserName,
    bool? kidsOn,
    int? kidsAge,
    bool? kidsUnrated,
    String? kidsPin,
  }) =>
      AppSettings(
        localBitrate: localBitrate ?? this.localBitrate,
        remoteBitrate: remoteBitrate ?? this.remoteBitrate,
        videoEnhance: videoEnhance ?? this.videoEnhance,
        voiceMode: voiceMode ?? this.voiceMode,
        evenVolume: evenVolume ?? this.evenVolume,
        hardwareDecode: hardwareDecode ?? this.hardwareDecode,
        seekStep: seekStep ?? this.seekStep,
        autoplayNext: autoplayNext ?? this.autoplayNext,
        resumePlayback: resumePlayback ?? this.resumePlayback,
        startFullscreen: startFullscreen ?? this.startFullscreen,
        autoPip: autoPip ?? this.autoPip,
        subtitleSize: subtitleSize ?? this.subtitleSize,
        audioLanguage: audioLanguage ?? this.audioLanguage,
        useServerTheme: useServerTheme ?? this.useServerTheme,
        personalTheme: personalTheme ?? this.personalTheme,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        matrixColors: matrixColors ?? this.matrixColors,
        matrixRain: matrixRain ?? this.matrixRain,
        accentColor: accentColor ?? this.accentColor,
        homeLayout: homeLayout ?? this.homeLayout,
        savedLayouts: savedLayouts ?? this.savedLayouts,
        seerrUrl: seerrUrl ?? this.seerrUrl,
        seerrApiKey: seerrApiKey ?? this.seerrApiKey,
        seerrSessionCookie: seerrSessionCookie ?? this.seerrSessionCookie,
        seerrUserName: seerrUserName ?? this.seerrUserName,
        kidsOn: kidsOn ?? this.kidsOn,
        kidsAge: kidsAge ?? this.kidsAge,
        kidsUnrated: kidsUnrated ?? this.kidsUnrated,
        kidsPin: kidsPin ?? this.kidsPin,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          runtimeType == other.runtimeType &&
          localBitrate == other.localBitrate &&
          remoteBitrate == other.remoteBitrate &&
          videoEnhance == other.videoEnhance &&
          voiceMode == other.voiceMode &&
          evenVolume == other.evenVolume &&
          hardwareDecode == other.hardwareDecode &&
          seekStep == other.seekStep &&
          autoplayNext == other.autoplayNext &&
          resumePlayback == other.resumePlayback &&
          startFullscreen == other.startFullscreen &&
          autoPip == other.autoPip &&
          subtitleSize == other.subtitleSize &&
          audioLanguage == other.audioLanguage &&
          useServerTheme == other.useServerTheme &&
          personalTheme == other.personalTheme &&
          reduceMotion == other.reduceMotion &&
          matrixColors == other.matrixColors &&
          matrixRain == other.matrixRain &&
          accentColor == other.accentColor &&
          homeLayout == other.homeLayout &&
          listEquals(savedLayouts, other.savedLayouts) &&
          seerrUrl == other.seerrUrl &&
          seerrApiKey == other.seerrApiKey &&
          seerrSessionCookie == other.seerrSessionCookie &&
          seerrUserName == other.seerrUserName &&
          kidsOn == other.kidsOn &&
          kidsAge == other.kidsAge &&
          kidsUnrated == other.kidsUnrated &&
          kidsPin == other.kidsPin;

  @override
  int get hashCode => Object.hashAll([
        localBitrate,
        remoteBitrate,
        videoEnhance,
        voiceMode,
        evenVolume,
        hardwareDecode,
        seekStep,
        autoplayNext,
        resumePlayback,
        startFullscreen,
        autoPip,
        subtitleSize,
        audioLanguage,
        useServerTheme,
        personalTheme,
        reduceMotion,
        matrixColors,
        matrixRain,
        accentColor,
        homeLayout,
        Object.hashAll(savedLayouts),
        seerrUrl,
        seerrApiKey,
        seerrSessionCookie,
        seerrUserName,
        kidsOn,
        kidsAge,
        kidsUnrated,
        kidsPin,
      ]);
}
