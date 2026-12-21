import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/app_providers.dart';
import 'settings_widgets.dart';

class AccountSettingsView extends ConsumerWidget {
  const AccountSettingsView({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will return to the server list. Your saved settings stay on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(sessionProvider.notifier).set(null);
    if (context.mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final profile = ref.watch(selectedProfileProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Account',
          subtitle: session == null
              ? 'No Jellyfin session is active.'
              : 'Your current Jellyfin session on this device.',
          children: session == null
              ? [
                  SettingsActionTile(
                    icon: Icons.dns_outlined,
                    title: 'Choose a server',
                    subtitle: 'Connect to a Jellyfin server to start watching.',
                    onTap: () => context.go('/'),
                  ),
                ]
              : [
                  SettingsInfoTile(
                    icon: Icons.person_outline,
                    label: 'Signed in as',
                    value: session.userName,
                  ),
                  SettingsInfoTile(
                    icon: Icons.dns_outlined,
                    label: 'Server',
                    value: session.baseUrl,
                  ),
                  if (profile != null)
                    SettingsInfoTile(
                      icon: Icons.bookmark_border,
                      label: 'Saved connection',
                      value: profile.name,
                    ),
                  SettingsActionTile(
                    key: const Key('setting-logout'),
                    icon: Icons.logout,
                    title: 'Log out',
                    subtitle: 'End this session and return to the server list.',
                    destructive: true,
                    onTap: () => _logout(context, ref),
                  ),
                ],
        ),
        if (profile != null) ...[
          const SizedBox(height: 24),
          SettingsSection(
            title: 'Connection addresses',
            subtitle:
                'Used by the app to pick local or remote streaming quality.',
            children: [
              SettingsInfoTile(
                icon: Icons.home_outlined,
                label: 'Local URL',
                value: profile.localUrl,
              ),
              SettingsInfoTile(
                icon: Icons.public,
                label: 'Remote URL',
                value: profile.remoteUrl,
              ),
            ],
          ),
        ],
      ],
    );
  }
}
