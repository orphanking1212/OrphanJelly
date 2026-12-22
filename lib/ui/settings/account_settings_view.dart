import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/account_api.dart';
import '../../core/providers/account_providers.dart';
import '../../core/providers/app_providers.dart';
import 'account_dialogs.dart';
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
    final user = ref.watch(currentUserProvider);
    final me = user.value;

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
                    key: const Key('setting-password'),
                    icon: Icons.password,
                    title: 'Change password',
                    onTap: () => changePasswordDialog(context, ref, session),
                  ),
                  SettingsActionTile(
                    key: const Key('setting-approve-device'),
                    icon: Icons.phonelink_lock,
                    title: 'Sign in another device',
                    subtitle: 'Approve a Quick Connect code from a TV.',
                    onTap: () => approveDeviceDialog(context, ref, session),
                  ),
                  if (me?.isAdmin == true)
                    SettingsActionTile(
                      key: const Key('setting-add-person'),
                      icon: Icons.person_add_alt,
                      title: 'Add a person',
                      subtitle: 'Create an account on this server.',
                      onTap: () => addPersonDialog(context, ref, session),
                    ),
                  if (me?.isAdmin == true)
                    SettingsActionTile(
                      key: const Key('setting-request-email'),
                      icon: Icons.forward_to_inbox,
                      title: 'Email for account requests',
                      subtitle: 'Where people without an account can write.',
                      onTap: () => requestEmailDialog(context, ref, session),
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
        if (session != null && user.hasError)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SettingsNote(
              'Your server preferences could not be loaded. '
              '${accountError(user.error!)}',
              icon: Icons.cloud_off,
            ),
          ),
        if (me != null) ...[
          const SizedBox(height: 24),
          _ServerPreferences(user: me),
        ],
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

/// Choices the server keeps for this user, so every Jellyfin app sees them.
class _ServerPreferences extends ConsumerWidget {
  final JellyfinUser user;
  const _ServerPreferences({required this.user});

  static const _languages = {
    '': 'No preference',
    'eng': 'English',
    'spa': 'Spanish',
    'fre': 'French',
    'ger': 'German',
    'ita': 'Italian',
    'por': 'Portuguese',
    'dut': 'Dutch',
    'pol': 'Polish',
    'rus': 'Russian',
    'ukr': 'Ukrainian',
    'tur': 'Turkish',
    'ara': 'Arabic',
    'hin': 'Hindi',
    'jpn': 'Japanese',
    'kor': 'Korean',
    'chi': 'Chinese',
  };

  static const _subtitleModes = {
    'Default': 'As the file says',
    'Smart': 'When the audio is foreign',
    'OnlyForced': 'Only forced ones',
    'Always': 'Always',
    'None': 'Never',
  };

  Future<void> _set(
      BuildContext context, WidgetRef ref, String key, Object? value) async {
    final s = ref.read(sessionProvider);
    if (s == null) return;
    try {
      await ref.read(accountApiProvider).updateConfiguration(s, {key: value});
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Not saved. ${accountError(e)}')));
      }
    }
    if (context.mounted) ref.invalidate(currentUserProvider);
  }

  Widget _choice(BuildContext context, WidgetRef ref, String key, IconData icon,
      String title, Map<String, String> options, String fallback) {
    final value = '${user.configuration[key] ?? fallback}';
    return SettingsDropdownTile<String>(
      key: Key('server-$key'),
      icon: icon,
      title: title,
      value: value,
      items: [
        for (final o in options.entries)
          DropdownMenuItem(value: o.key, child: Text(o.value)),
        // Keep a choice made elsewhere that is not in the list above.
        if (!options.containsKey(value))
          DropdownMenuItem(value: value, child: Text(value)),
      ],
      onChanged: (v) => _set(context, ref, key,
          v.isEmpty && key.endsWith('Preference') ? null : v),
    );
  }

  Widget _toggle(BuildContext context, WidgetRef ref, String key, IconData icon,
          String title, bool fallback) =>
      SettingsSwitchTile(
        key: Key('server-$key'),
        icon: icon,
        title: title,
        value: (user.configuration[key] as bool?) ?? fallback,
        onChanged: (v) => _set(context, ref, key, v),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
        title: 'Preferences on the server',
        subtitle:
            'Saved with your account and shared with other Jellyfin apps.',
        children: [
          _choice(
              context,
              ref,
              'AudioLanguagePreference',
              Icons.record_voice_over_outlined,
              'Audio language',
              _languages,
              ''),
          _choice(context, ref, 'SubtitleLanguagePreference',
              Icons.subtitles_outlined, 'Subtitle language', _languages, ''),
          _choice(context, ref, 'SubtitleMode', Icons.closed_caption_outlined,
              'Show subtitles', _subtitleModes, 'Default'),
          _toggle(
              context,
              ref,
              'EnableNextEpisodeAutoPlay',
              Icons.skip_next_outlined,
              'Play the next episode by itself',
              true),
          _toggle(
              context,
              ref,
              'HidePlayedInLatest',
              Icons.visibility_off_outlined,
              'Hide watched titles in Latest',
              true),
          _toggle(context, ref, 'DisplayMissingEpisodes',
              Icons.event_busy_outlined, 'Show missing episodes', false),
        ],
      );
}
