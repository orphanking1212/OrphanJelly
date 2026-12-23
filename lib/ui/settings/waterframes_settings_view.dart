import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/waterframes_provider.dart';
import '../waterframes_button.dart';
import 'account_dialogs.dart';
import 'settings_widgets.dart';

/// Pairs a Minecraft game that has the WaterFrames add-on.
class WaterFramesSettingsView extends ConsumerWidget {
  const WaterFramesSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final games = ref.watch(waterFramesGamesProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'WaterFrames',
          subtitle: 'Play your library on frames in Minecraft.',
          children: [
            if (session == null)
              const SettingsInfoTile(
                icon: Icons.dns_outlined,
                label: 'Log in to a server first',
                value: '',
              )
            else ...[
              if (games.isEmpty)
                const SettingsInfoTile(
                  icon: Icons.link_off,
                  label: 'No game connected',
                  value: '',
                ),
              for (final g in games)
                SettingsInfoTile(
                  icon: waterFramesIcon,
                  label: g.deviceName,
                  value: 'Connected',
                ),
              SettingsActionTile(
                key: const Key('setting-waterframes-connect'),
                icon: Icons.add_link,
                title: 'Connect a game',
                subtitle: 'Enter the code Minecraft shows.',
                onTap: () async {
                  final ok = await approveDeviceDialog(context, ref, session,
                      title: 'Connect a game',
                      intro: 'In Minecraft press J, type your server address '
                          'and choose Get a code. Then enter it here.',
                      done: 'Approved. The game connects in a few seconds.');
                  if (ok && context.mounted) {
                    ref.read(waterFramesGamesProvider.notifier).expectGame();
                  }
                },
              ),
              SettingsActionTile(
                key: const Key('setting-waterframes-refresh'),
                icon: Icons.refresh,
                title: 'Look again',
                subtitle: 'A game is found only while Minecraft is running.',
                onTap: () =>
                    ref.read(waterFramesGamesProvider.notifier).refresh(),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        const SettingsNote(
          'While a game is connected, a Send to WaterFrames button appears on '
          'titles and in the player. In Minecraft, look at a frame, press J '
          'and link it, then stay near it. To disconnect, press J in the game.',
        ),
      ],
    );
  }
}
