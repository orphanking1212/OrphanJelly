import 'package:material_ui/material_ui.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';

/// Every personal theme as a colour card, grouped by kind.
class ThemePicker extends StatelessWidget {
  final PersonalThemePreset? selected;
  final ValueChanged<PersonalThemePreset> onChanged;
  final String keyPrefix;

  const ThemePicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.keyPrefix = 'theme',
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final columns = (box.maxWidth / 280).floor().clamp(1, 4);
          final width = (box.maxWidth - 12 * (columns - 1)) / columns;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final group in ThemeGroup.values) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Text(group.label,
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: AppThemeTokens.of(context).muted)),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final p in PersonalThemePreset.values)
                      if (p.group == group)
                        SizedBox(
                          width: width,
                          child: ThemePresetCard(
                            key: Key('$keyPrefix-${p.name}'),
                            preset: p,
                            selected: p == selected,
                            onTap: () => onChanged(p),
                          ),
                        ),
                  ],
                ),
              ],
            ],
          );
        },
      );
}

class ThemePresetCard extends StatelessWidget {
  final PersonalThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  const ThemePresetCard({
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
