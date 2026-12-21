import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/settings_provider.dart';
import 'settings_widgets.dart';

class AppearanceSettingsView extends ConsumerWidget {
  const AppearanceSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(settingsProvider).value ?? const AppSettings();
    final notifier = ref.read(settingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Look & feel',
          subtitle: 'Personalise the app shell around your media.',
          children: [
            SettingsSwitchTile(
              key: const Key('setting-use-server-theme'),
              icon: Icons.palette_outlined,
              title: 'Use server branding',
              subtitle:
                  'Use the accent colour, background and button shape published by your Jellyfin server.',
              value: st.useServerTheme,
              onChanged: (v) =>
                  saveSetting(context, notifier.setUseServerTheme(v)),
            ),
            if (!st.useServerTheme)
              SettingsDropdownTile<PersonalThemePreset>(
                key: const Key('setting-personal-theme'),
                icon: Icons.brush_outlined,
                title: 'Personal theme',
                subtitle: st.personalTheme.description,
                value: st.personalTheme,
                items: [
                  for (final preset in PersonalThemePreset.values)
                    DropdownMenuItem<PersonalThemePreset>(
                      value: preset,
                      child: Text(preset.label),
                    ),
                ],
                onChanged: (v) =>
                    saveSetting(context, notifier.setPersonalTheme(v)),
              ),
            SettingsSwitchTile(
              key: const Key('setting-reduce-motion'),
              icon: Icons.motion_photos_off_outlined,
              title: 'Reduce motion',
              subtitle:
                  'Pause the drifting galaxy and twinkling stars in the background.',
              value: st.reduceMotion,
              onChanged: (v) =>
                  saveSetting(context, notifier.setReduceMotion(v)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SettingsNote(
          'Server branding is read from your server\'s custom CSS and cached '
          'for offline launches. OrphanStyle mirrors that same server look '
          'without using its name. System Preference follows your device\'s '
          'light or dark mode.',
          icon: Icons.auto_awesome_outlined,
        ),
      ],
    );
  }
}
