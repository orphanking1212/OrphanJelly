import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/seerr_providers.dart';
import '../../core/providers/settings_provider.dart';
import '../seerr_connection_form.dart';
import 'settings_widgets.dart';

class SeerrSettingsView extends ConsumerWidget {
  const SeerrSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final hasConnection = settings.hasSeerrConnection;
    final authenticated = settings.hasSeerrAuth;
    final statusAsync = hasConnection ? ref.watch(seerrStatusProvider) : null;
    final statusText = !hasConnection
        ? 'Not configured'
        : statusAsync!.when(
            loading: () => 'Checking...',
            error: (e, _) => 'Not connected',
            data: (status) => authenticated
                ? 'Connected · v${status.version}'
                : 'Reachable · sign in required',
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Seerr server',
          subtitle:
              'Connect Overseerr, Jellyseerr or Seerr to browse Discover and '
              'manage requests inside the app.',
          children: [
            SettingsInfoTile(
              key: const Key('setting-seerr-status'),
              icon: Icons.hub_outlined,
              label: 'Connection status',
              value: statusText,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: const SeerrConnectionForm(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SettingsNote(
          'The Discover and Requests tabs follow the app\'s active theme and '
          'server branding. The API key and login session are saved locally on '
          'this device and are only sent to the Seerr server you enter here. An '
          'API key is optional if you sign in with an account.',
          icon: Icons.palette_outlined,
        ),
      ],
    );
  }
}
