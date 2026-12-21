import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/settings_provider.dart';
import 'settings_widgets.dart';

class LanguageSettingsView extends ConsumerWidget {
  const LanguageSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(settingsProvider).value ?? const AppSettings();
    final notifier = ref.read(settingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Subtitles',
          subtitle: 'How subtitles look when they are shown.',
          children: [
            SettingsDropdownTile<int>(
              key: const Key('setting-subtitle-size'),
              icon: Icons.format_size,
              title: 'Subtitle size',
              subtitle: 'Text size used by the player.',
              value: st.subtitleSize,
              items: [
                for (var i = 0; i < kSubtitleSizeLabels.length; i++)
                  DropdownMenuItem<int>(
                    value: i,
                    child: Text(kSubtitleSizeLabels[i]),
                  ),
              ],
              onChanged: (v) =>
                  saveSetting(context, notifier.setSubtitleSize(v)),
            ),
          ],
        ),
        const SizedBox(height: 24),
        SettingsSection(
          title: 'Audio',
          subtitle: 'Used when playback starts.',
          children: [
            SettingsDropdownTile<String>(
              key: const Key('setting-audio-language'),
              icon: Icons.translate,
              title: 'Preferred audio language',
              subtitle:
                  'Picks a matching audio track automatically. "Automatic" keeps the default track.',
              value: st.audioLanguage,
              items: [
                for (final o in kAudioLanguageOptions)
                  DropdownMenuItem<String>(
                    value: o.$1,
                    child: Text(o.$2),
                  ),
              ],
              onChanged: (v) =>
                  saveSetting(context, notifier.setAudioLanguage(v)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SettingsNote(
          'You can still switch audio and subtitle tracks from the player controls '
          'at any time. Track choices made there apply to the current video only.',
          icon: Icons.subtitles_outlined,
        ),
      ],
    );
  }
}
