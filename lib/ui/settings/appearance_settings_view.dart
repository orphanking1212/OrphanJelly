import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/theme/app_theme.dart';
import '../layout_page.dart';
import 'settings_widgets.dart';
import 'theme_picker.dart';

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
            SettingsSwitchTile(
              key: const Key('setting-reduce-motion'),
              icon: Icons.motion_photos_off_outlined,
              title: 'Reduce motion',
              subtitle:
                  'Pause the galaxy, petals, falling code and other moving backgrounds.',
              value: st.reduceMotion,
              onChanged: (v) =>
                  saveSetting(context, notifier.setReduceMotion(v)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SettingsSection(
          title: 'Layout',
          children: [
            SettingsActionTile(
              key: const Key('setting-layout'),
              icon: Icons.dashboard_customize_outlined,
              title: 'Customize the home screen',
              subtitle:
                  'Move or hide tabs and rows, resize posters, and try it out before you keep it.',
              onTap: () => openLayoutPage(context),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SettingsSection(
          title: 'Personal theme',
          subtitle: st.useServerTheme
              ? 'Choosing one turns server branding off.'
              : 'Now using ${st.personalTheme.label}.',
          boxed: false,
          children: [
            ThemePicker(
              selected: st.useServerTheme ? null : st.personalTheme,
              onChanged: (p) => saveSetting(context, notifier.chooseTheme(p)),
            ),
          ],
        ),
        if (!st.useServerTheme) ...[
          const SizedBox(height: 20),
          SettingsSection(
            title: 'Fine-tune this theme',
            children: [
              if (st.personalTheme == PersonalThemePreset.digitalRain) ...[
                _LevelTile(
                  key: const Key('setting-matrix-colors'),
                  icon: Icons.color_lens_outlined,
                  title: 'Rain colours',
                  labels: kMatrixColorLabels,
                  value: st.matrixColors,
                  onChanged: (v) =>
                      saveSetting(context, notifier.setMatrixColors(v)),
                ),
                _LevelTile(
                  key: const Key('setting-matrix-rain'),
                  icon: Icons.grain,
                  title: 'Amount of rain',
                  labels: kMatrixRainLabels,
                  value: st.matrixRain,
                  onChanged: (v) =>
                      saveSetting(context, notifier.setMatrixRain(v)),
                ),
              ],
              SettingsDropdownTile<int>(
                key: const Key('setting-accent'),
                icon: Icons.format_color_fill,
                title: 'Accent colour',
                subtitle: 'Used for highlights, buttons and titles.',
                value: st.accentColor,
                items: [
                  for (final (value, label) in kAccentOptions)
                    DropdownMenuItem(
                      value: value,
                      child: Row(children: [
                        Icon(Icons.circle,
                            size: 14,
                            color: value == 0
                                ? AppThemeData.presetTheme(st.personalTheme)
                                    .colorScheme
                                    .primary
                                : Color(value)),
                        const SizedBox(width: 10),
                        Text(label),
                      ]),
                    ),
                ],
                onChanged: (v) =>
                    saveSetting(context, notifier.setAccentColor(v)),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        const SettingsNote(
          'Server branding is read from your server\'s custom CSS and cached '
          'for offline launches. System Preference follows your device\'s '
          'light or dark mode.',
          icon: Icons.auto_awesome_outlined,
        ),
      ],
    );
  }
}

/// A slider over named steps.
class _LevelTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;

  const _LevelTile({
    super.key,
    required this.icon,
    required this.title,
    required this.labels,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, size: 20, color: AppThemeTokens.of(context).icon),
        title: Text('$title: ${labels[value]}'),
        subtitle: Slider(
          max: labels.length - 1,
          divisions: labels.length - 1,
          label: labels[value],
          value: value.toDouble(),
          onChanged: (v) => onChanged(v.round()),
        ),
      );
}
