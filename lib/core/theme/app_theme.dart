import 'package:material_ui/material_ui.dart';
import '../settings/app_settings.dart';
import 'server_theme.dart';

/// Which animated/static backdrop belongs to a theme.
enum AppBackdropKind { system, sakura, mockflix, galaxy }

/// Extra colours and shape tokens shared by the app's custom widgets. Material
/// widgets get their colours from [ColorScheme]; these cover the surfaces and
/// accents that are part of the app shell itself.
@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  final Color background;
  final Color surface;
  final Color card;
  final Color cardBorder;
  final Color divider;
  final Color heading;
  final Color sectionStart;
  final Color sectionEnd;
  final Color bodyText;
  final Color muted;
  final Color icon;
  final Color selectedIcon;
  final Color selectedText;
  final Color wordmarkStart;
  final Color wordmarkEnd;
  final List<Color> pillColors;
  final Color pillGlowA;
  final Color pillGlowB;
  final Color hoverOutline;
  final Color appBar;
  final AppBackdropKind backdrop;
  final String wordmarkText;
  final double cardRadius;
  final double controlRadius;
  final bool isLight;

  const AppThemeTokens({
    required this.background,
    required this.surface,
    required this.card,
    required this.cardBorder,
    required this.divider,
    required this.heading,
    required this.sectionStart,
    required this.sectionEnd,
    required this.bodyText,
    required this.muted,
    required this.icon,
    required this.selectedIcon,
    required this.selectedText,
    required this.wordmarkStart,
    required this.wordmarkEnd,
    required this.pillColors,
    required this.pillGlowA,
    required this.pillGlowB,
    required this.hoverOutline,
    required this.appBar,
    required this.backdrop,
    required this.wordmarkText,
    required this.cardRadius,
    required this.controlRadius,
    required this.isLight,
  });

  static AppThemeTokens of(BuildContext context) {
    final theme = Theme.of(context);
    final ext = theme.extension<AppThemeTokens>();
    if (ext != null) return ext;
    return theme.brightness == Brightness.dark
        ? AppThemeData.orphanStyleTheme(ServerTheme.none)
            .extension<AppThemeTokens>()!
        : AppThemeData.systemTheme(Brightness.light)
            .extension<AppThemeTokens>()!;
  }

  @override
  AppThemeTokens copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? cardBorder,
    Color? divider,
    Color? heading,
    Color? sectionStart,
    Color? sectionEnd,
    Color? bodyText,
    Color? muted,
    Color? icon,
    Color? selectedIcon,
    Color? selectedText,
    Color? wordmarkStart,
    Color? wordmarkEnd,
    List<Color>? pillColors,
    Color? pillGlowA,
    Color? pillGlowB,
    Color? hoverOutline,
    Color? appBar,
    AppBackdropKind? backdrop,
    String? wordmarkText,
    double? cardRadius,
    double? controlRadius,
    bool? isLight,
  }) =>
      AppThemeTokens(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        card: card ?? this.card,
        cardBorder: cardBorder ?? this.cardBorder,
        divider: divider ?? this.divider,
        heading: heading ?? this.heading,
        sectionStart: sectionStart ?? this.sectionStart,
        sectionEnd: sectionEnd ?? this.sectionEnd,
        bodyText: bodyText ?? this.bodyText,
        muted: muted ?? this.muted,
        icon: icon ?? this.icon,
        selectedIcon: selectedIcon ?? this.selectedIcon,
        selectedText: selectedText ?? this.selectedText,
        wordmarkStart: wordmarkStart ?? this.wordmarkStart,
        wordmarkEnd: wordmarkEnd ?? this.wordmarkEnd,
        pillColors: pillColors ?? this.pillColors,
        pillGlowA: pillGlowA ?? this.pillGlowA,
        pillGlowB: pillGlowB ?? this.pillGlowB,
        hoverOutline: hoverOutline ?? this.hoverOutline,
        appBar: appBar ?? this.appBar,
        backdrop: backdrop ?? this.backdrop,
        wordmarkText: wordmarkText ?? this.wordmarkText,
        cardRadius: cardRadius ?? this.cardRadius,
        controlRadius: controlRadius ?? this.controlRadius,
        isLight: isLight ?? this.isLight,
      );

  @override
  AppThemeTokens lerp(covariant AppThemeTokens? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

/// Resolves the active theme from settings plus the connected server's
/// branding. Keeping this in one place means first-run setup, settings and the
/// app shell all describe the same look.
class AppThemeData {
  const AppThemeData._();

  /// OrphanStyle follows the connected server just like the explicit server
  /// branding switch, but is selected as a personal theme.
  static bool followsServerBranding(AppSettings settings) =>
      settings.useServerTheme ||
      settings.personalTheme == PersonalThemePreset.orphanStyle;

  static ThemeData buildTheme({
    required AppSettings settings,
    required ServerTheme serverTheme,
    Brightness platformBrightness = Brightness.dark,
  }) {
    if (followsServerBranding(settings)) {
      return orphanStyleTheme(serverTheme);
    }
    return switch (settings.personalTheme) {
      PersonalThemePreset.systemPreference => systemTheme(platformBrightness),
      PersonalThemePreset.uwuJapanese => sakuraTheme(),
      PersonalThemePreset.mockflix => mockflixTheme(),
      PersonalThemePreset.orphanStyle => orphanStyleTheme(serverTheme),
    };
  }

  static ThemeData systemTheme(Brightness brightness) =>
      _systemBundle(brightness).theme;

  static ThemeData sakuraTheme() => _sakuraBundle().theme;

  static ThemeData mockflixTheme() => _mockflixBundle().theme;

  static ThemeData orphanStyleTheme(ServerTheme serverTheme) =>
      _orphanStyleBundle(serverTheme).theme;

  /// Three colours used to preview a preset in setup and settings.
  static List<Color> previewColors(PersonalThemePreset preset) {
    final theme = switch (preset) {
      PersonalThemePreset.systemPreference => systemTheme(Brightness.light),
      PersonalThemePreset.uwuJapanese => sakuraTheme(),
      PersonalThemePreset.mockflix => mockflixTheme(),
      PersonalThemePreset.orphanStyle => orphanStyleTheme(ServerTheme.none),
    };
    final scheme = theme.colorScheme;
    final tokens = theme.extension<AppThemeTokens>()!;
    return [tokens.background, scheme.primary, tokens.heading];
  }

  static _ThemeBundle _systemBundle(Brightness brightness) {
    final light = brightness == Brightness.light;
    const lightBg = Color(0xFFF4F3F8);
    const darkBg = Color(0xFF111014);
    final background = light ? lightBg : darkBg;
    final surface = light ? const Color(0xFFFFFFFF) : const Color(0xFF1C1A24);
    final accent = light ? const Color(0xFF5B4BC4) : const Color(0xFFB9A7FF);
    final secondary = light ? const Color(0xFF8B5CF6) : const Color(0xFFD5C4FF);
    final onSurface = light ? const Color(0xFF1B1A22) : const Color(0xFFF2EFF8);
    final muted = light ? const Color(0xFF686176) : const Color(0xFFB3ACC4);
    final outline = light ? const Color(0xFFCFCADA) : const Color(0xFF3B3647);

    final tokens = AppThemeTokens(
      background: background,
      surface: surface,
      card: light
          ? const Color(0xE6FFFFFF)
          : Colors.white.withValues(alpha: 0.055),
      cardBorder: light
          ? const Color(0x1F1B1A22)
          : Colors.white.withValues(alpha: 0.09),
      divider: light
          ? const Color(0x141B1A22)
          : Colors.white.withValues(alpha: 0.08),
      heading: light ? const Color(0xFF2A2540) : const Color(0xFFE9D5FF),
      sectionStart: light ? const Color(0xFF4E3FB8) : const Color(0xFFF0ABFC),
      sectionEnd: light ? const Color(0xFF8B5CF6) : const Color(0xFFC4B5FD),
      bodyText: light ? const Color(0xFF49435B) : const Color(0xFFD8CCF0),
      muted: muted,
      icon: light ? const Color(0xFF5B4BC4) : const Color(0xFFC4B5FD),
      selectedIcon: light ? const Color(0xFF4E3FB8) : const Color(0xFFF0ABFC),
      selectedText: light ? const Color(0xFF1B1A22) : Colors.white,
      wordmarkStart: light ? const Color(0xFF6D28D9) : const Color(0xFFC026D3),
      wordmarkEnd: light ? const Color(0xFFC026D3) : const Color(0xFF6D28D9),
      pillColors: const [
        Color(0xFF38BDF8),
        Color(0xFF6D28D9),
        Color(0xFF7C3AED),
        Color(0xFF38BDF8),
        Color(0xFF6D28D9),
      ],
      pillGlowA: const Color(0xFF6D28D9),
      pillGlowB: const Color(0xFF38BDF8),
      hoverOutline: light ? const Color(0xFF6D28D9) : const Color(0xFFA855F7),
      appBar: light ? const Color(0xE6F4F3F8) : const Color(0xE6111014),
      backdrop: AppBackdropKind.system,
      wordmarkText: 'ORPHANFLIX',
      cardRadius: 14,
      controlRadius: 12,
      isLight: light,
    );

    final scheme = _scheme(
      seed: accent,
      brightness: brightness,
      primary: accent,
      secondary: secondary,
      surface: surface,
      onSurface: onSurface,
      muted: muted,
      outline: outline,
      background: background,
    );

    return _ThemeBundle(
      theme: _buildTheme(
        brightness: brightness,
        scheme: scheme,
        tokens: tokens,
        buttonRadius: tokens.controlRadius,
      ),
      tokens: tokens,
    );
  }

  static _ThemeBundle _sakuraBundle() {
    const background = Color(0xFFFFF2F7);
    const surface = Color(0xFFFFFFFF);
    const accent = Color(0xFFD6427A);
    const secondary = Color(0xFFF48FB1);
    const onSurface = Color(0xFF3A2230);
    const muted = Color(0xFF866273);
    const outline = Color(0xFFE8B8CA);
    const tokens = AppThemeTokens(
      background: background,
      surface: surface,
      card: Color(0xF5FFFFFF),
      cardBorder: Color(0xFFF0C1D3),
      divider: Color(0xFFF4D3E0),
      heading: Color(0xFFA82A5C),
      sectionStart: Color(0xFFD6427A),
      sectionEnd: Color(0xFFF48FB1),
      bodyText: Color(0xFF57303F),
      muted: muted,
      icon: Color(0xFFD6427A),
      selectedIcon: Color(0xFFB01E57),
      selectedText: onSurface,
      wordmarkStart: Color(0xFFD81B60),
      wordmarkEnd: Color(0xFFFF7BAC),
      pillColors: [
        Color(0xFFF06292),
        Color(0xFFEC407A),
        Color(0xFFFF8A80),
        Color(0xFFF06292),
        Color(0xFFEC407A),
      ],
      pillGlowA: Color(0xFFEC407A),
      pillGlowB: Color(0xFFFF8A80),
      hoverOutline: Color(0xFFD6427A),
      appBar: Color(0xE6FFF2F7),
      backdrop: AppBackdropKind.sakura,
      wordmarkText: 'ORPHANFLIX',
      cardRadius: 20,
      controlRadius: 18,
      isLight: true,
    );

    final scheme = _scheme(
      seed: accent,
      brightness: Brightness.light,
      primary: accent,
      secondary: secondary,
      surface: surface,
      onSurface: onSurface,
      muted: muted,
      outline: outline,
      background: background,
      tertiary: const Color(0xFF7FAE8B),
    );

    return _ThemeBundle(
      theme: _buildTheme(
        brightness: Brightness.light,
        scheme: scheme,
        tokens: tokens,
        buttonRadius: tokens.controlRadius,
      ),
      tokens: tokens,
    );
  }

  static _ThemeBundle _mockflixBundle() {
    const background = Color(0xFF050505);
    const surface = Color(0xFF141414);
    const accent = Color(0xFFE50914);
    const secondary = Color(0xFFB20710);
    const onSurface = Color(0xFFF5F5F5);
    const muted = Color(0xFFA9A9A9);
    const outline = Color(0xFF3A3A3A);
    const tokens = AppThemeTokens(
      background: background,
      surface: surface,
      card: Color(0xE6141414),
      cardBorder: Color(0xFF2C2C2C),
      divider: Color(0xFF242424),
      heading: Colors.white,
      sectionStart: Color(0xFFE50914),
      sectionEnd: Color(0xFFFF5A5F),
      bodyText: Color(0xFFDCDCDC),
      muted: muted,
      icon: Color(0xFFE50914),
      selectedIcon: Color(0xFFE50914),
      selectedText: Colors.white,
      wordmarkStart: Color(0xFFE50914),
      wordmarkEnd: Color(0xFFB20710),
      pillColors: [
        Color(0xFFE50914),
        Color(0xFFB20710),
        Color(0xFFFF2D2D),
        Color(0xFFE50914),
        Color(0xFFB20710),
      ],
      pillGlowA: Color(0xFFE50914),
      pillGlowB: Color(0xFF7F0005),
      hoverOutline: Color(0xFFE50914),
      appBar: Color(0xF2050505),
      backdrop: AppBackdropKind.mockflix,
      wordmarkText: 'MOCKFLIX',
      cardRadius: 4,
      controlRadius: 4,
      isLight: false,
    );

    final scheme = _scheme(
      seed: accent,
      brightness: Brightness.dark,
      primary: accent,
      secondary: secondary,
      surface: surface,
      onSurface: onSurface,
      muted: muted,
      outline: outline,
      background: background,
    );

    return _ThemeBundle(
      theme: _buildTheme(
        brightness: Brightness.dark,
        scheme: scheme,
        tokens: tokens,
        buttonRadius: tokens.controlRadius,
      ),
      tokens: tokens,
    );
  }

  static _ThemeBundle _orphanStyleBundle(ServerTheme server) {
    final hasServerBranding = server.accent != null ||
        server.background != null ||
        server.buttonRadius != null;
    if (!hasServerBranding) {
      const accent = Colors.deepPurple;
      const background = Color(0xFF0B0B10);
      const surface = Color(0xFF1B1430);
      const tokens = AppThemeTokens(
        background: background,
        surface: surface,
        card: Color(0x0EFFFFFF),
        cardBorder: Color(0x17FFFFFF),
        divider: Color(0x14FFFFFF),
        heading: Color(0xFFE9D5FF),
        sectionStart: Color(0xFFF0ABFC),
        sectionEnd: Color(0xFFC4B5FD),
        bodyText: Color(0xFFD8CCF0),
        muted: Color(0xFFB8A9D6),
        icon: Color(0xFFC4B5FD),
        selectedIcon: Color(0xFFF0ABFC),
        selectedText: Colors.white,
        wordmarkStart: Color(0xFFC026D3),
        wordmarkEnd: Color(0xFF6D28D9),
        pillColors: [
          Color(0xFF38BDF8),
          Color(0xFF6D28D9),
          Color(0xFF7C3AED),
          Color(0xFF38BDF8),
          Color(0xFF6D28D9),
        ],
        pillGlowA: Color(0xFF6D28D9),
        pillGlowB: Color(0xFF38BDF8),
        hoverOutline: Color(0xFFA855F7),
        appBar: Color(0xCC0D0219),
        backdrop: AppBackdropKind.galaxy,
        wordmarkText: 'ORPHANFLIX',
        cardRadius: 14,
        controlRadius: 12,
        isLight: false,
      );
      final scheme = _scheme(
        seed: accent,
        brightness: Brightness.dark,
        primary: accent,
        secondary: const Color(0xFFC4B5FD),
        surface: surface,
        onSurface: const Color(0xFFF5F3FF),
        muted: const Color(0xFFB8A9D6),
        outline: const Color(0xFF4A3E64),
        background: background,
      );
      return _ThemeBundle(
        theme: _buildTheme(
          brightness: Brightness.dark,
          scheme: scheme,
          tokens: tokens,
        ),
        tokens: tokens,
      );
    }

    final background = server.background ?? const Color(0xFF0B0B10);
    final accent = server.accent ?? const Color(0xFF7C3AED);
    final light = background.computeLuminance() > 0.45;
    final onSurface = light ? const Color(0xFF1E1A26) : const Color(0xFFF5F3FF);
    final muted = light
        ? Color.lerp(onSurface, background, 0.45)!
        : const Color(0xFFB8A9D6);
    final bodyText = light
        ? Color.lerp(onSurface, background, 0.18)!
        : const Color(0xFFD8CCF0);
    final readableAccent = light && accent.computeLuminance() > 0.55
        ? Color.lerp(accent, Colors.black, 0.35)!
        : accent;
    final primary = light ? readableAccent : accent;
    final heading =
        light ? readableAccent : Color.lerp(accent, Colors.white, 0.55)!;
    final sectionStart =
        light ? readableAccent : Color.lerp(accent, Colors.white, 0.45)!;
    final sectionEnd = light
        ? Color.lerp(readableAccent, Colors.black, 0.15)!
        : Color.lerp(accent, Colors.white, 0.25)!;
    final icon =
        light ? readableAccent : Color.lerp(accent, Colors.white, 0.35)!;
    final surface = light
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.94), background)
        : Color.alphaBlend(accent.withValues(alpha: 0.10), background);
    final card = light
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.78), background)
        : Colors.white.withValues(alpha: 0.055);
    final cardBorder = light
        ? Colors.black.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.09);
    const blue = Color(0xFF38BDF8);
    final pillColors = [
      Color.lerp(accent, blue, 0.55)!,
      accent,
      Color.lerp(accent, Colors.white, 0.18)!,
      Color.lerp(accent, blue, 0.55)!,
      accent,
    ];
    final controlRadius = server.buttonRadius ?? 12;
    final tokens = AppThemeTokens(
      background: background,
      surface: surface,
      card: card,
      cardBorder: cardBorder,
      divider: light
          ? Colors.black.withValues(alpha: 0.07)
          : Colors.white.withValues(alpha: 0.08),
      heading: heading,
      sectionStart: sectionStart,
      sectionEnd: sectionEnd,
      bodyText: bodyText,
      muted: muted,
      icon: icon,
      selectedIcon: heading,
      selectedText: light ? onSurface : Colors.white,
      wordmarkStart:
          light ? readableAccent : Color.lerp(accent, Colors.white, 0.1)!,
      wordmarkEnd: light
          ? Color.lerp(readableAccent, Colors.black, 0.25)!
          : Color.lerp(accent, Colors.black, 0.25)!,
      pillColors: pillColors,
      pillGlowA: accent,
      pillGlowB: Color.lerp(accent, blue, 0.6)!,
      hoverOutline: icon,
      appBar: background.withValues(alpha: 0.88),
      backdrop: AppBackdropKind.galaxy,
      wordmarkText: 'ORPHANFLIX',
      cardRadius: 14,
      controlRadius: controlRadius,
      isLight: light,
    );

    final scheme = _scheme(
      seed: primary,
      brightness: light ? Brightness.light : Brightness.dark,
      primary: primary,
      secondary: light
          ? Color.lerp(primary, Colors.black, 0.15)!
          : Color.lerp(primary, Colors.white, 0.3)!,
      surface: surface,
      onSurface: onSurface,
      muted: muted,
      outline: light
          ? Colors.black.withValues(alpha: 0.18)
          : Colors.white.withValues(alpha: 0.2),
      background: background,
    );

    return _ThemeBundle(
      theme: _buildTheme(
        brightness: light ? Brightness.light : Brightness.dark,
        scheme: scheme,
        tokens: tokens,
        buttonRadius: server.buttonRadius,
      ),
      tokens: tokens,
    );
  }

  static ColorScheme _scheme({
    required Color seed,
    required Brightness brightness,
    required Color primary,
    required Color secondary,
    required Color surface,
    required Color onSurface,
    required Color muted,
    required Color outline,
    required Color background,
    Color? tertiary,
  }) {
    final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final container = Color.alphaBlend(
      primary.withValues(alpha: brightness == Brightness.dark ? 0.26 : 0.14),
      background,
    );
    final onContainer = _onColor(container, lightText: const Color(0xFFFFFFFF));
    return base.copyWith(
      primary: primary,
      onPrimary: _onColor(primary),
      primaryContainer: container,
      onPrimaryContainer: onContainer,
      secondary: secondary,
      onSecondary: _onColor(secondary),
      tertiary: tertiary ?? base.tertiary,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: muted,
      outline: outline,
      outlineVariant: outline.withValues(alpha: 0.55),
      surfaceContainerLowest: background,
      surfaceContainerLow: Color.lerp(surface, background, 0.35),
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: Color.lerp(surface, onSurface, 0.07)!,
    );
  }

  static Color _onColor(
    Color color, {
    Color lightText = const Color(0xFFFFFFFF),
    Color darkText = const Color(0xFF120E1A),
  }) =>
      color.computeLuminance() > 0.42 ? darkText : lightText;

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme scheme,
    required AppThemeTokens tokens,
    double? buttonRadius,
  }) {
    final shape = buttonRadius == null
        ? null
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          );
    final buttonStyle = shape == null
        ? null
        : ButtonStyle(
            shape: WidgetStatePropertyAll<OutlinedBorder>(shape),
          );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      borderSide: BorderSide(color: tokens.cardBorder),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.appBar,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          side: BorderSide(color: tokens.cardBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.divider),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: tokens.card,
        labelStyle: TextStyle(color: tokens.muted),
        hintStyle: TextStyle(color: tokens.muted),
        prefixIconColor: tokens.icon,
        suffixIconColor: tokens.icon,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.surface,
        contentTextStyle: TextStyle(color: scheme.onSurface),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.surface,
        textStyle: TextStyle(color: scheme.onSurface),
      ),
    );
  }
}

class _ThemeBundle {
  final ThemeData theme;
  final AppThemeTokens tokens;
  const _ThemeBundle({required this.theme, required this.tokens});
}
