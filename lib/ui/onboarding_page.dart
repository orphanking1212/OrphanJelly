import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/providers/settings_provider.dart';
import '../core/startup/startup_repository.dart';
import '../core/startup/system_requirements.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'settings/settings_widgets.dart';

/// First-run setup: branding choice, device/system check and recommended
/// playback defaults. Shown once before the normal boot/session flow.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const _stepTitles = [
    'Welcome',
    'Branding',
    'System check',
    'Ready',
  ];

  int _step = 0;
  bool _useServerBranding = true;
  PersonalThemePreset _personalTheme = PersonalThemePreset.systemPreference;
  bool _applyRecommendations = true;
  bool _saving = false;

  void _goBack() {
    if (_saving || _step == 0) return;
    setState(() => _step--);
  }

  Future<void> _finish(SystemReport? report) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(settingsProvider.future);
      final recommended = _applyRecommendations ? report : null;
      await ref.read(settingsProvider.notifier).applySetup(
            useServerTheme: _useServerBranding,
            personalTheme: _personalTheme,
            hardwareDecode: recommended?.recommendedHardwareDecode,
            videoEnhance: recommended?.recommendedVideoEnhance,
          );
      await ref.read(startupRepositoryProvider).markOnboardingComplete();
      if (!mounted) return;
      context.go('/boot');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not finish setup: $e')),
      );
    }
  }

  Future<void> _onPrimary(AsyncValue<SystemReport> report) async {
    if (_step < 3) {
      setState(() => _step++);
      return;
    }
    await _finish(report.value);
  }

  bool _primaryEnabled(AsyncValue<SystemReport> report) {
    if (_saving) return false;
    if (_step == 2 && report.isLoading) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(systemRequirementsProvider);
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const OrphanTitle(label: 'Setup'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Step ${_step + 1} of ${_stepTitles.length}  ·  ${_stepTitles[_step]}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: tokens.bodyText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (var i = 0; i < _stepTitles.length; i++)
                              Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  height: 4,
                                  margin: EdgeInsets.only(
                                    right: i == _stepTitles.length - 1 ? 0 : 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    color: i <= _step
                                        ? theme.colorScheme.primary
                                        : tokens.cardBorder,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: _buildStep(report),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 420;
                        return Row(
                          children: [
                            if (_step > 0)
                              TextButton.icon(
                                key: const Key('onboarding-back'),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 8 : 12,
                                  ),
                                  minimumSize: const Size(0, 44),
                                ),
                                onPressed: _saving ? null : _goBack,
                                icon: Icon(
                                  Icons.arrow_back,
                                  size: compact ? 18 : 24,
                                ),
                                label: const Text('Back'),
                              ),
                            const Spacer(),
                            FilledButton.icon(
                              key: const Key('onboarding-primary'),
                              style: FilledButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: compact ? 16 : 24,
                                ),
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: _primaryEnabled(report)
                                  ? () => _onPrimary(report)
                                  : null,
                              icon: Icon(
                                _step == 3 ? Icons.check : Icons.arrow_forward,
                                size: compact ? 18 : 24,
                              ),
                              label: Text(
                                _step == 3
                                    ? (_saving ? 'Saving...' : 'Finish setup')
                                    : 'Continue',
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep(AsyncValue<SystemReport> report) {
    return switch (_step) {
      0 => _welcomeStep(),
      1 => _brandingStep(),
      2 => _systemStep(report),
      _ => _readyStep(report),
    };
  }

  Widget _welcomeStep() {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    return Column(
      key: const Key('onboarding-step-welcome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.auto_awesome, size: 42, color: theme.colorScheme.primary),
        const SizedBox(height: 14),
        Text(
          'Welcome to OrphanJelly',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Let\'s get this device ready in a few quick steps. Setup covers how '
          'the app looks and checks what this system can handle before you connect.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.bodyText,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 24),
        SettingsSection(
          boxed: true,
          title: 'What setup covers',
          children: [
            _FeatureRow(
              icon: Icons.palette_outlined,
              title: 'Theme',
              detail:
                  'Follow your Jellyfin server\'s look, or pick a personal theme.',
            ),
            _FeatureRow(
              icon: Icons.fact_check_outlined,
              title: 'System check',
              detail:
                  'Check system requirements and tune playback defaults for this device.',
            ),
            _FeatureRow(
              icon: Icons.dns_outlined,
              title: 'Connect next',
              detail:
                  'After setup you can add or choose your Jellyfin server and sign in.',
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandingStep() {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final personal = !_useServerBranding;
    return Column(
      key: const Key('onboarding-step-branding'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'How should OrphanJelly look?',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'You can change this later in Settings. Choose your personal theme '
          'below, or follow the branding published by your server.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.bodyText,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final server = _ChoiceCard(
              key: const Key('onboarding-branding-server'),
              icon: Icons.dns_outlined,
              title: 'Use server branding',
              detail:
                  'Follow the accent colour, background and button shape published by your Jellyfin server.',
              selected: !personal,
              onTap: () => setState(() => _useServerBranding = true),
            );
            final own = _ChoiceCard(
              key: const Key('onboarding-branding-personal'),
              icon: Icons.brush_outlined,
              title: 'Personal choice',
              detail:
                  'Pick one of four themes: System Preference, UwU Japanese Theme, Mockflix or OrphanStyle.',
              selected: personal,
              onTap: () => setState(() => _useServerBranding = false),
            );
            if (constraints.maxWidth >= 620) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: server),
                  const SizedBox(width: 12),
                  Expanded(child: own),
                ],
              );
            }
            return Column(
              children: [
                server,
                const SizedBox(height: 12),
                own,
              ],
            );
          },
        ),
        if (personal) ...[
          const SizedBox(height: 24),
          Text(
            'Personal themes',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.heading,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Each theme changes colours, shapes and the app backdrop.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.muted,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 560;
              final tileWidth = twoColumns
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final preset in PersonalThemePreset.values)
                    SizedBox(
                      width: tileWidth,
                      child: _ThemePresetCard(
                        key: Key('onboarding-theme-${preset.name}'),
                        preset: preset,
                        selected: _personalTheme == preset,
                        onTap: () => setState(() => _personalTheme = preset),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _systemStep(AsyncValue<SystemReport> reportAsync) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    if (reportAsync.isLoading) {
      return const Padding(
        key: Key('onboarding-step-system'),
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Checking this device...'),
            ],
          ),
        ),
      );
    }
    if (reportAsync.hasError) {
      return Column(
        key: const Key('onboarding-step-system'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'System check',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          const SettingsNote(
            'The device check could not be completed. You can retry, or continue '
            'and keep the current playback defaults.',
            icon: Icons.warning_amber_rounded,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('onboarding-retry-check'),
            onPressed: () => ref.invalidate(systemRequirementsProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry check'),
          ),
        ],
      );
    }

    final report = reportAsync.value!;
    return Column(
      key: const Key('onboarding-step-system'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'System check',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'These checks make sure the app can run well on this device. Nothing '
          'here blocks basic playback.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.bodyText,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        SettingsSection(
          boxed: true,
          title: 'Requirements',
          subtitle:
              '${report.platformLabel} · ${report.architectureLabel} · ${report.cpuCores} cores',
          children: [
            for (final check in report.checks) _CheckRow(check: check),
          ],
        ),
        const SizedBox(height: 20),
        SettingsSection(
          boxed: true,
          title: 'Recommended playback',
          children: [
            SettingsSwitchTile(
              key: const Key('onboarding-apply-recommended'),
              icon: Icons.tune,
              title: 'Apply recommended playback settings',
              subtitle:
                  'Hardware decoding: ${report.recommendedHardwareDecode.label}  ·  '
                  'Video polish: ${kVideoLevelLabels[report.recommendedVideoEnhance]}',
              value: _applyRecommendations,
              onChanged: (v) => setState(() => _applyRecommendations = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SettingsNote(
          report.hasWarnings
              ? 'Some checks raised a warning. OrphanJelly should still run, and '
                  'playback settings can be changed later in Settings.'
              : 'This device meets the recommended requirements. The suggested '
                  'playback defaults are ready to apply.',
          icon: report.hasWarnings
              ? Icons.warning_amber_rounded
              : Icons.verified_outlined,
        ),
      ],
    );
  }

  Widget _readyStep(AsyncValue<SystemReport> reportAsync) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final report = reportAsync.value;
    final apply = _applyRecommendations && report != null;
    final branding = _useServerBranding
        ? 'Server branding'
        : 'Personal choice · ${_personalTheme.label}';

    return Column(
      key: const Key('onboarding-step-ready'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ready to go',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Review your setup choices, then finish to open the app.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.bodyText,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        SettingsSection(
          boxed: true,
          title: 'Your setup',
          children: [
            SettingsInfoTile(
              icon: Icons.palette_outlined,
              label: 'Branding',
              value: branding,
            ),
            SettingsInfoTile(
              icon: Icons.memory,
              label: 'Hardware decoding',
              value: apply
                  ? report.recommendedHardwareDecode.label
                  : 'Keep current setting',
            ),
            SettingsInfoTile(
              icon: Icons.auto_fix_high,
              label: 'Video polish',
              value: apply
                  ? kVideoLevelLabels[report.recommendedVideoEnhance]
                  : 'Keep current setting',
            ),
            const SettingsInfoTile(
              icon: Icons.dns_outlined,
              label: 'Next step',
              value: 'Connect to a Jellyfin server',
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SettingsNote(
          'You can change branding, playback and appearance later in Settings. '
          'First-run setup will not be shown again.',
          icon: Icons.settings_outlined,
        ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;

  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tokens.icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final primary = theme.colorScheme.primary;
    final border = selected ? primary : tokens.cardBorder;
    return Material(
      color: selected
          ? Color.alphaBlend(
              primary.withValues(alpha: tokens.isLight ? 0.10 : 0.18),
              tokens.card,
            )
          : tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(color: border, width: selected ? 1.6 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 24, color: tokens.icon),
                  const Spacer(),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected ? primary : tokens.muted,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemePresetCard extends StatelessWidget {
  final PersonalThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _ThemePresetCard({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final primary = theme.colorScheme.primary;
    final swatches = AppThemeData.previewColors(preset);
    return Material(
      color: selected
          ? Color.alphaBlend(
              primary.withValues(alpha: tokens.isLight ? 0.10 : 0.18),
              tokens.card,
            )
          : tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(
          color: selected ? primary : tokens.cardBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: swatches,
                  ),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preset.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 20,
                  color: selected ? primary : tokens.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  final SystemCheckResult check;
  const _CheckRow({required this.check});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final (icon, color, label) = switch (check.status) {
      SystemCheckStatus.ok => (
          Icons.check_circle_outline,
          dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
          'OK',
        ),
      SystemCheckStatus.warning => (
          Icons.warning_amber_rounded,
          dark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
          'Check',
        ),
      SystemCheckStatus.unavailable => (
          Icons.help_outline,
          tokens.muted,
          'Info',
        ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  check.title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  check.detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
