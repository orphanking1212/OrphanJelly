import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/theme/app_theme.dart';
import 'package:orphanjelly/core/theme/server_theme.dart';
import 'package:material_ui/material_ui.dart';

AppThemeTokens _tokens(ThemeData theme) => theme.extension<AppThemeTokens>()!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppThemeData', () {
    test('system preference has distinct light and dark schemes', () {
      final light = AppThemeData.systemTheme(Brightness.light);
      final dark = AppThemeData.systemTheme(Brightness.dark);
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(_tokens(light).backdrop, AppBackdropKind.system);
      expect(_tokens(dark).backdrop, AppBackdropKind.system);
      expect(_tokens(light).background, isNot(_tokens(dark).background));
      expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
      expect(_tokens(light).isLight, isTrue);
      expect(_tokens(dark).isLight, isFalse);
    });

    test('UwU Japanese Theme uses a sakura palette and rounded cards', () {
      final theme = AppThemeData.sakuraTheme();
      final tokens = _tokens(theme);
      expect(theme.brightness, Brightness.light);
      expect(tokens.backdrop, AppBackdropKind.sakura);
      expect(tokens.isLight, isTrue);
      expect(tokens.cardRadius, 20);
      expect(theme.colorScheme.primary, const Color(0xFFD6427A));
    });

    test('Mockflix uses a red and black cinema style', () {
      final theme = AppThemeData.mockflixTheme();
      final tokens = _tokens(theme);
      expect(theme.brightness, Brightness.dark);
      expect(tokens.backdrop, AppBackdropKind.mockflix);
      expect(tokens.background, const Color(0xFF050505));
      expect(theme.colorScheme.primary, const Color(0xFFE50914));
      expect(tokens.wordmarkText, 'MOCKFLIX');
      expect(tokens.controlRadius, 4);
    });

    test('OrphanStyle mirrors server branding without using its name', () {
      const server = ServerTheme(
        accent: Color(0xFF00A4DC),
        background: Color(0xFF121212),
        buttonRadius: 28,
      );
      final theme = AppThemeData.orphanStyleTheme(server);
      final tokens = _tokens(theme);

      expect(theme.colorScheme.primary, server.accent);
      expect(tokens.background, server.background);
      expect(tokens.backdrop, AppBackdropKind.galaxy);
      expect(tokens.wordmarkText, 'ORPHANFLIX');
      expect(tokens.controlRadius, 28);

      final shape = theme.filledButtonTheme.style?.shape
          ?.resolve(<WidgetState>{}) as RoundedRectangleBorder?;
      expect(shape?.borderRadius, BorderRadius.circular(28));
    });

    test('OrphanStyle falls back to the original galaxy look', () {
      final theme = AppThemeData.orphanStyleTheme(ServerTheme.none);
      final tokens = _tokens(theme);
      expect(tokens.background, const Color(0xFF0B0B10));
      expect(tokens.backdrop, AppBackdropKind.galaxy);
      expect(tokens.wordmarkText, 'ORPHANFLIX');
      expect(theme.colorScheme.primary, Colors.deepPurple);
    });

    test('OrphanStyle adapts to a light server background', () {
      const server = ServerTheme(
        accent: Color(0xFF2E7D32),
        background: Color(0xFFF4F4F0),
      );
      final theme = AppThemeData.orphanStyleTheme(server);
      final tokens = _tokens(theme);
      expect(theme.brightness, Brightness.light);
      expect(tokens.isLight, isTrue);
      expect(theme.colorScheme.primary, server.accent);
    });

    test('buildTheme follows server branding for OrphanStyle only', () {
      const server = ServerTheme(accent: Color(0xFF00A4DC));
      const orphanStyle = AppSettings(
        useServerTheme: false,
        personalTheme: PersonalThemePreset.orphanStyle,
      );
      expect(AppThemeData.followsServerBranding(orphanStyle), isTrue);
      expect(
        AppThemeData.buildTheme(settings: orphanStyle, serverTheme: server)
            .colorScheme
            .primary,
        server.accent,
      );

      const mockflix = AppSettings(
        useServerTheme: false,
        personalTheme: PersonalThemePreset.mockflix,
      );
      expect(AppThemeData.followsServerBranding(mockflix), isFalse);
      final mockTheme =
          AppThemeData.buildTheme(settings: mockflix, serverTheme: server);
      expect(_tokens(mockTheme).backdrop, AppBackdropKind.mockflix);
      expect(mockTheme.colorScheme.primary, const Color(0xFFE50914));

      const serverBrandingOn = AppSettings(useServerTheme: true);
      expect(AppThemeData.followsServerBranding(serverBrandingOn), isTrue);
      final serverTheme = AppThemeData.buildTheme(
        settings: serverBrandingOn,
        serverTheme: server,
      );
      expect(serverTheme.colorScheme.primary, server.accent);
    });

    test('every preset offers a preview palette', () {
      for (final preset in PersonalThemePreset.values) {
        final colors = AppThemeData.previewColors(preset);
        expect(colors, hasLength(3), reason: preset.label);
      }
    });
  });
}
