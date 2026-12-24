import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'settings/about_settings_view.dart';
import 'settings/account_settings_view.dart';
import 'settings/appearance_settings_view.dart';
import 'settings/kids_settings_view.dart';
import 'settings/language_settings_view.dart';
import 'settings/playback_settings_view.dart';
import 'settings/seerr_settings_view.dart';
import 'settings/settings_widgets.dart';
import 'settings/update_settings_view.dart';
import 'settings/waterframes_settings_view.dart';
import 'waterframes_button.dart';

/// Top-level categories shown in the desktop sidebar and the narrow list.
enum SettingsCategory {
  playback,
  language,
  appearance,
  requests,
  kids,
  account,
  waterframes,
  updates,
  about
}

extension on SettingsCategory {
  String get title => switch (this) {
        SettingsCategory.playback => 'Playback',
        SettingsCategory.language => 'Language & subtitles',
        SettingsCategory.appearance => 'Appearance',
        SettingsCategory.requests => 'Requests & Seerr',
        SettingsCategory.kids => 'Kids mode',
        SettingsCategory.account => 'Account',
        SettingsCategory.waterframes => 'WaterFrames',
        SettingsCategory.updates => 'Updates',
        SettingsCategory.about => 'About',
      };

  String get subtitle => switch (this) {
        SettingsCategory.playback =>
          'Streaming quality, enhancements, decoding and player behavior',
        SettingsCategory.language =>
          'Subtitle size and preferred audio language',
        SettingsCategory.appearance => 'Server branding and motion',
        SettingsCategory.requests =>
          'Native Seerr connection for Discover and requests',
        SettingsCategory.kids => 'Age limit and PIN for parents',
        SettingsCategory.account => 'Current session, server and logout',
        SettingsCategory.waterframes => 'Play on frames in Minecraft',
        SettingsCategory.updates => 'Automatic update checks',
        SettingsCategory.about => 'Version, licenses and maintenance',
      };

  IconData get icon => switch (this) {
        SettingsCategory.playback => Icons.play_circle_outline,
        SettingsCategory.language => Icons.subtitles_outlined,
        SettingsCategory.appearance => Icons.palette_outlined,
        SettingsCategory.requests => Icons.explore_outlined,
        SettingsCategory.kids => Icons.child_care,
        SettingsCategory.account => Icons.person_outline,
        SettingsCategory.waterframes => waterFramesIcon,
        SettingsCategory.updates => Icons.system_update_alt,
        SettingsCategory.about => Icons.info_outline,
      };

  Widget get view => switch (this) {
        SettingsCategory.playback => const PlaybackSettingsView(),
        SettingsCategory.language => const LanguageSettingsView(),
        SettingsCategory.appearance => const AppearanceSettingsView(),
        SettingsCategory.requests => const SeerrSettingsView(),
        SettingsCategory.kids => const KidsSettingsView(),
        SettingsCategory.account => const AccountSettingsView(),
        SettingsCategory.waterframes => const WaterFramesSettingsView(),
        SettingsCategory.updates => const UpdateSettingsView(),
        SettingsCategory.about => const AboutSettingsView(),
      };
}

/// Settings shell. Wide windows use a persistent category sidebar; narrow
/// windows show a category list and push each category onto the navigator,
/// giving a normal back stack on mobile-sized windows.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Scaffold(
          appBar: AppBar(
            title: const OrphanTitle(label: 'Settings'),
          ),
          body: settings.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 36),
                    const SizedBox(height: 12),
                    Text('Could not load settings: $e'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => ref.invalidate(settingsProvider),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
            data: (_) {
              if (!wide) {
                return _CategoryList(
                  onOpen: (category) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _CategoryDetailPage(category: category),
                      ),
                    );
                  },
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 244,
                    child: _SettingsSidebar(
                      selected: _selected,
                      onSelected: (i) => setState(() => _selected = i),
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: AppThemeTokens.of(context).divider,
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _selected,
                      children: [
                        for (final category in SettingsCategory.values)
                          KeyedSubtree(
                            key: ValueKey(category),
                            child: category.view,
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _SettingsSidebar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;

  const _SettingsSidebar({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Preferences',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.heading,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Changes are saved automatically.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < SettingsCategory.values.length; i++)
          _SidebarItem(
            key: Key('settings-nav-${SettingsCategory.values[i].name}'),
            category: SettingsCategory.values[i],
            selected: selected == i,
            onTap: () => onSelected(i),
          ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: SettingsNote(
            'Playback enhancements can still be changed from the wand menu while a video is playing.',
          ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final SettingsCategory category;
  final bool selected;
  final VoidCallback onTap;
  const _SidebarItem({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final accent = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  category.icon,
                  size: 20,
                  color: selected ? tokens.selectedIcon : tokens.icon,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    category.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: selected ? tokens.selectedText : tokens.bodyText,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  final ValueChanged<SettingsCategory> onOpen;

  const _CategoryList({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
      itemCount: SettingsCategory.values.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: tokens.divider,
      ),
      itemBuilder: (context, i) {
        final category = SettingsCategory.values[i];
        return SettingsActionTile(
          key: Key('settings-category-${category.name}'),
          icon: category.icon,
          title: category.title,
          subtitle: category.subtitle,
          onTap: () => onOpen(category),
        );
      },
    );
  }
}

class _CategoryDetailPage extends StatelessWidget {
  final SettingsCategory category;
  const _CategoryDetailPage({required this.category});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: OrphanTitle(label: category.title),
      ),
      body: category.view,
    );
  }
}
