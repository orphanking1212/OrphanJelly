import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/kids.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/settings_provider.dart';
import 'kids_pin.dart';

const kidsYellow = Color(0xFFFBBF24), kidsInk = Color(0xFF1F1300);

/// The round picture of whoever is watching.
class ProfileMark extends ConsumerWidget {
  final double size;
  const ProfileMark({super.key, this.size = 30});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kids = ref.watch(kidsRulesProvider).$1;
    final name = ref.watch(sessionProvider)?.userName ?? '';
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: kids ? kidsYellow : colors.primary,
      child: Text(kids ? 'K' : _letter(name),
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w700, color: kids ? kidsInk : colors.onPrimary)),
    );
  }
}

String _letter(String name) => name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();

/// After signing in, and at every start once the kids' profile is set up: the
/// grown-up's profile or the kids'. Only leaving the kids' one asks for the PIN.
class WhoPage extends ConsumerWidget {
  const WhoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(settingsProvider).value ?? const AppSettings();
    final name = ref.watch(sessionProvider)?.userName ?? '';
    final theme = Theme.of(context);
    final age = kKidsAges.firstWhere((a) => a.$1 == st.kidsAge, orElse: () => kKidsAges[2]).$2;

    Widget tile(Key key, String title, String letter, String note, Color color, Color ink, bool first, VoidCallback open) => SizedBox(
          width: 176,
          // The words under the square open the profile too.
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: open, excludeFromSemantics: true, child: Column(mainAxisSize: MainAxisSize.min, children: [
            FilledButton(
              key: key,
              autofocus: first,
              onPressed: open,
              style: FilledButton.styleFrom(
                fixedSize: const Size(130, 130),
                backgroundColor: color,
                foregroundColor: ink,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ).copyWith(
                side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? BorderSide(color: theme.colorScheme.onSurface, width: 4) : null),
              ),
              child: Text(letter, semanticsLabel: title, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(note, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ])),
        );

    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text("Who's watching?", textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 32),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 24, children: [
                  tile(const Key('who-me'), name.isEmpty ? 'Me' : name, _letter(name), st.kidsOn ? 'Asks for the PIN' : 'Everything', theme.colorScheme.primary, theme.colorScheme.onPrimary, !st.kidsOn, () async {
                    if (st.kidsOn) {
                      if (!await askPin(context, ref)) return;
                      await ref.read(settingsProvider.notifier).setKids(on: false);
                    }
                    if (context.mounted) context.go('/home');
                  }),
                  tile(const Key('who-kids'), 'Kids', 'K', 'Titles for $age'.replaceFirst('for Up', 'up'), kidsYellow, kidsInk, st.kidsOn, () async {
                    if (!st.kidsOn && !await startKids(context, ref)) return;
                    if (context.mounted) context.go('/home');
                  }),
                ]),
              ]),
            ),
          ),
          if (context.canPop()) const Align(alignment: Alignment.topLeft, child: BackButton()),
        ]),
      ),
    );
  }
}
