import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/kids.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/settings_provider.dart';
import '../kids_pin.dart';
import 'settings_widgets.dart';

class KidsSettingsView extends ConsumerWidget {
  const KidsSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(settingsProvider).value ?? const AppSettings();
    final notifier = ref.read(settingsProvider.notifier);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Kids mode',
          subtitle: 'Only shows titles up to the age you choose. Settings, movie requests and logging out ask for your PIN.',
          children: [
            SettingsSwitchTile(
              key: const Key('setting-kids'),
              icon: Icons.child_care,
              title: 'Kids mode',
              subtitle: st.kidsOn ? 'On' : 'Off',
              value: st.kidsOn,
              onChanged: (v) async {
                if (!v) return saveSetting(context, notifier.setKids(on: false));
                if (await startKids(context, ref) && context.mounted && ref.read(sessionProvider) != null) context.go('/home');
              },
            ),
            SettingsDropdownTile<int>(
              key: const Key('setting-kids-age'),
              icon: Icons.cake_outlined,
              title: 'Highest age',
              subtitle: 'Titles rated above this are hidden',
              value: st.kidsAge,
              items: [for (final a in kKidsAges) DropdownMenuItem(value: a.$1, child: Text(a.$2))],
              onChanged: (v) => saveSetting(context, notifier.setKids(age: v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-kids-unrated'),
              icon: Icons.help_outline,
              title: 'Show titles without an age rating',
              subtitle: 'Off is safer: nobody has checked these',
              value: st.kidsUnrated,
              onChanged: (v) => saveSetting(context, notifier.setKids(unrated: v)),
            ),
            SettingsActionTile(
              key: const Key('setting-kids-pin'),
              icon: Icons.pin_outlined,
              title: st.kidsPin.isEmpty ? 'Choose a PIN' : 'Change the PIN',
              onTap: () async {
                final pin = await choosePin(context);
                if (pin != null && context.mounted) await saveSetting(context, notifier.setKids(pin: pin));
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'This works in OrphanJelly on this device only. To protect every app and browser, also give your child their own Jellyfin account with an age limit: Jellyfin Dashboard > Users > Parental control.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
