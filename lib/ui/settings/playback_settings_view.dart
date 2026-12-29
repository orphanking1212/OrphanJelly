import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/platform.dart';
import '../../core/providers/settings_provider.dart';
import 'settings_widgets.dart';

class PlaybackSettingsView extends ConsumerWidget {
  const PlaybackSettingsView({super.key});

  List<DropdownMenuItem<int>> _bitrateItems() => [
        for (final o in kBitrateOptions)
          DropdownMenuItem<int>(value: o.$1, child: Text(o.$2)),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(settingsProvider).value ?? const AppSettings();
    final notifier = ref.read(settingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        SettingsSection(
          title: 'Streaming quality',
          subtitle: 'Automatic follows your connection while you watch. '
              'Any other choice is kept to exactly.',
          children: [
            SettingsDropdownTile<int>(
              key: const Key('setting-local-bitrate'),
              icon: Icons.home_outlined,
              title: 'On your home network',
              subtitle: 'Used when connected through the local address',
              value: st.localBitrate,
              items: _bitrateItems(),
              onChanged: (v) => saveSetting(context, notifier.setLocal(v)),
            ),
            SettingsDropdownTile<int>(
              key: const Key('setting-remote-bitrate'),
              icon: Icons.public,
              title: 'Away from home',
              subtitle: 'Used when connected through the remote address',
              value: st.remoteBitrate,
              items: _bitrateItems(),
              onChanged: (v) => saveSetting(context, notifier.setRemote(v)),
            ),
          ],
        ),
        const SizedBox(height: 24),
        SettingsSection(
          title: 'Picture & sound',
          subtitle:
              'Enhancements run on this device and can also be changed while watching.',
          children: [
            SettingsDropdownTile<int>(
              key: const Key('setting-video-enhance'),
              icon: Icons.auto_fix_high,
              title: 'Video denoise & polish',
              subtitle:
                  'Removes grain and compression noise, smooths banding and adds light sharpening.',
              value: st.videoEnhance,
              items: [
                for (var i = 0; i < kVideoLevelLabels.length; i++)
                  DropdownMenuItem<int>(
                    value: i,
                    child: Text(kVideoLevelLabels[i]),
                  ),
              ],
              onChanged: (v) =>
                  saveSetting(context, notifier.setVideoEnhance(v)),
            ),
            SettingsDropdownTile<int>(
              key: const Key('setting-voice-mode'),
              icon: Icons.record_voice_over_outlined,
              title: 'Voice mode',
              subtitle:
                  'Voice boost lifts dialogue. Night mode also keeps loud scenes '
                  'down and quiet ones up.',
              value: st.voiceMode,
              items: [
                for (var i = 0; i < kVoiceLabels.length; i++)
                  DropdownMenuItem<int>(
                    value: i,
                    child: Text(kVoiceLabels[i]),
                  ),
              ],
              onChanged: (v) => saveSetting(context, notifier.setVoiceMode(v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-even-volume'),
              icon: Icons.graphic_eq,
              title: 'Same volume for everything',
              subtitle: 'Quiet and loud movies and shows play about equally '
                  'loud, so you can leave the volume alone.',
              value: st.evenVolume,
              onChanged: (v) => saveSetting(context, notifier.setEvenVolume(v)),
            ),
            // Browsers decide this themselves.
            if (!kIsWeb) SettingsDropdownTile<HardwareDecodeMode>(
              key: const Key('setting-hardware-decode'),
              icon: Icons.memory,
              title: 'Hardware decoding',
              subtitle: st.hardwareDecode.description,
              value: st.hardwareDecode,
              items: [
                for (final mode in HardwareDecodeMode.values)
                  DropdownMenuItem<HardwareDecodeMode>(
                    value: mode,
                    child: Text(mode.label),
                  ),
              ],
              onChanged: (v) =>
                  saveSetting(context, notifier.setHardwareDecode(v)),
            ),
          ],
        ),
        const SizedBox(height: 24),
        SettingsSection(
          title: 'Playback behavior',
          children: [
            SettingsDropdownTile<int>(
              key: const Key('setting-seek-step'),
              icon: Icons.fast_forward_outlined,
              title: 'Skip interval',
              subtitle: 'How far the skip buttons and arrow keys jump.',
              value: st.seekStep,
              items: [
                for (final seconds in kSeekStepOptions)
                  DropdownMenuItem<int>(
                    value: seconds,
                    child: Text('$seconds seconds'),
                  ),
              ],
              onChanged: (v) => saveSetting(context, notifier.setSeekStep(v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-autoplay-next'),
              icon: Icons.skip_next,
              title: 'Autoplay next episode',
              subtitle:
                  'Start the next episode automatically when one finishes.',
              value: st.autoplayNext,
              onChanged: (v) =>
                  saveSetting(context, notifier.setAutoplayNext(v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-resume-playback'),
              icon: Icons.restore,
              title: 'Resume where I left off',
              subtitle:
                  'Continue partially watched items from their saved position.',
              value: st.resumePlayback,
              onChanged: (v) =>
                  saveSetting(context, notifier.setResumePlayback(v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-start-fullscreen'),
              icon: Icons.fullscreen,
              title: 'Start videos in fullscreen',
              subtitle: 'Open the player in fullscreen mode.',
              value: st.startFullscreen,
              onChanged: (v) =>
                  saveSetting(context, notifier.setStartFullscreen(v)),
            ),
            SettingsSwitchTile(
              key: const Key('setting-auto-pip'),
              icon: Icons.picture_in_picture_alt,
              title: 'Automatic picture in picture',
              subtitle: Platform.isAndroid
                  ? 'Keep watching in a small window when you press Back or '
                      'leave the app.'
                  : 'Keep watching in a small window when you press Back.',
              value: st.autoPip,
              onChanged: (v) => saveSetting(context, notifier.setAutoPip(v)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SettingsNote(
          'With "Original quality" the file is played as-is. With a lower bitrate '
          '(or when a file cannot be played directly) your Jellyfin server '
          'transcodes it to H.264 on the fly, using the hardware acceleration '
          'configured on the server.',
        ),
      ],
    );
  }
}
