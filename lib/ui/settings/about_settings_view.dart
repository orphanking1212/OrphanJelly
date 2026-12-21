import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/startup/startup_repository.dart';
import '../../core/theme/orphan_config.dart';
import '../../core/theme/server_theme.dart';
import 'settings_widgets.dart';

class AboutSettingsView extends ConsumerWidget {
  const AboutSettingsView({super.key});

  Future<void> _resetSettings(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset settings?'),
        content: const Text(
          'Playback, language, appearance and account preferences return to their defaults. '
          'Your saved servers, login and watch history are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await saveSetting(context, ref.read(settingsProvider.notifier).reset());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings reset to defaults')),
    );
  }

  Future<void> _clearThemeCache(BuildContext context, WidgetRef ref) async {
    final prefs = await SharedPreferences.getInstance();
    final keys =
        prefs.getKeys().where((k) => k.startsWith('server_theme_')).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
    final activeUrl = ref.read(activeServerThemeUrlProvider);
    final urls = <String>{
      activeUrl,
      for (final key in keys) key.substring('server_theme_'.length),
    };
    for (final url in urls) {
      ref.invalidate(serverThemeProvider(url));
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Cached server themes cleared')),
    );
  }

  Future<void> _replaySetup(BuildContext context, WidgetRef ref) async {
    await ref.read(startupRepositoryProvider).resetOnboarding();
    ref.invalidate(systemRequirementsProvider);
    if (context.mounted) context.go('/onboarding');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'About',
          children: [
            const SettingsInfoTile(
              icon: Icons.apps,
              label: 'OrphanJelly',
              value: 'Version $kAppVersion',
            ),
            SettingsActionTile(
              icon: Icons.description_outlined,
              title: 'Open-source licenses',
              subtitle:
                  'Licenses for Flutter, packages and bundled components.',
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'OrphanJelly',
                applicationVersion: kAppVersion,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        SettingsSection(
          title: 'Maintenance',
          subtitle:
              'Local data used by the app. These actions cannot be undone.',
          children: [
            SettingsActionTile(
              key: const Key('setting-clear-theme-cache'),
              icon: Icons.cached_outlined,
              title: 'Clear cached server themes',
              subtitle:
                  'Forget downloaded server branding and fetch it fresh next time.',
              onTap: () => _clearThemeCache(context, ref),
            ),
            SettingsActionTile(
              key: const Key('setting-rerun-onboarding'),
              icon: Icons.rocket_launch_outlined,
              title: 'Run setup again',
              subtitle:
                  'Reopen the welcome setup, branding choice and device check.',
              onTap: () => _replaySetup(context, ref),
            ),
            SettingsActionTile(
              key: const Key('setting-reset'),
              icon: Icons.restart_alt,
              title: 'Reset all settings',
              subtitle: 'Restore every preference on this page to its default.',
              destructive: true,
              onTap: () => _resetSettings(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SettingsNote(
          'Settings are stored on this device and saved automatically whenever '
          'you change them. They are not synced to your Jellyfin account.',
          icon: Icons.save_outlined,
        ),
      ],
    );
  }
}
