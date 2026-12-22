import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/device_identity.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'home_page.dart' show homeRowsProvider;
import 'mobile_shell.dart';
import 'settings/settings_widgets.dart';

void openLayoutPage(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const LayoutPage()));

/// A sandbox for the home screen: nothing changes for real until Save.
/// "Try it" shows the draft on the real home screen with a way back.
class LayoutPage extends ConsumerStatefulWidget {
  const LayoutPage({super.key});

  @override
  ConsumerState<LayoutPage> createState() => _LayoutPageState();
}

class _LayoutPageState extends ConsumerState<LayoutPage> {
  late HomeLayout _draft = ref.read(activeLayoutProvider);

  void _set(HomeLayout v) => setState(() => _draft = v);

  void _save() {
    ref.read(layoutTrialProvider.notifier).end();
    saveSetting(
        context, ref.read(settingsProvider.notifier).setHomeLayout(_draft));
    Navigator.of(context).pop();
  }

  void _try() {
    ref.read(layoutTrialProvider.notifier).start(_draft);
    Navigator.of(context).popUntil((r) => r.isFirst || r is! MaterialPageRoute);
    context.go('/home');
  }

  Future<void> _saveAs() async {
    final text = TextEditingController(text: _draft.name);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Name this layout'),
        content: TextField(
          key: const Key('layout-name'),
          controller: text,
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(hintText: 'Movie night'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, text.text),
              child: const Text('Keep')),
        ],
      ),
    );
    final clean = name?.trim() ?? '';
    if (clean.isEmpty || !mounted) return;
    _set(_draft.copyWith(name: clean));
    await saveSetting(
        context, ref.read(settingsProvider.notifier).saveLayoutAs(_draft));
  }

  Widget _mover(int i, int count, void Function(int from, int to) move) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Phones have room for the drag handle only.
          if (MediaQuery.sizeOf(context).width >= 480) ...[
            IconButton(
              tooltip: 'Move up',
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: i == 0 ? null : () => move(i, i - 1),
            ),
            IconButton(
              tooltip: 'Move down',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: i == count - 1 ? null : () => move(i, i + 1),
            ),
          ],
          if (!DeviceIdentity.isTv)
            ReorderableDragStartListener(
              index: i,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
        ],
      );

  /// A list whose entries can be dragged, or moved with the arrow buttons
  /// when there is only a remote or a keyboard.
  Widget _list({
    required List<(String, String, IconData)> entries,
    required Set<String> hidden,
    required void Function(List<String> order) onOrder,
    required void Function(Set<String> hidden) onHidden,
    String? locked,
  }) {
    void move(int from, int to) {
      final ids = [for (final e in entries) e.$1];
      ids.insert(to, ids.removeAt(from));
      onOrder(ids);
    }

    Widget entry(BuildContext context, int i) {
      final (id, title, icon) = entries[i];
      final shown = id == locked || !hidden.contains(id);
      return Material(
        key: ValueKey(id),
        type: MaterialType.transparency,
        child: Row(children: [
          Expanded(
              child: ListTile(
            key: Key('layout-item-$id'),
            // A full-width stop, so a remote going down finds every row. OK
            // shows or hides it, and right reaches the arrows.
            onTap: !DeviceIdentity.isTv
                ? null
                : () {
                    if (id == locked) return;
                    onHidden(
                        shown ? {...hidden, id} : ({...hidden}..remove(id)));
                  },
            leading: Icon(icon),
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: shown
                  ? null
                  : TextStyle(color: AppThemeTokens.of(context).muted),
            ),
          )),
          if (id != locked)
            IconButton(
              key: Key('layout-toggle-$id'),
              tooltip: shown ? 'Hide' : 'Show',
              icon: Icon(shown ? Icons.visibility : Icons.visibility_off),
              onPressed: () =>
                  onHidden(shown ? {...hidden, id} : ({...hidden}..remove(id))),
            ),
          _mover(i, entries.length, move),
          const SizedBox(width: 16),
        ]),
      );
    }

    // Nothing is dragged on a TV, and a list inside the page's list would send
    // the remote to the bottom buttons before the rows below the screen.
    if (DeviceIdentity.isTv) {
      return Column(children: [
        for (var i = 0; i < entries.length; i++) entry(context, i),
      ]);
    }
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: entries.length,
      onReorderItem: move,
      itemBuilder: entry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final r in ref.watch(homeRowsProvider)) r.$1: r.$2};
    final saved =
        ref.watch(settingsProvider).value?.savedLayouts ?? const <HomeLayout>[];
    final rows = _draft.arrange(names.keys);
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const OrphanTitle(label: 'Layout'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SettingsNote(
                    'Play around freely. Nothing is kept until you press Save.',
                    icon: Icons.science_outlined,
                  ),
                  const SizedBox(height: 16),
                  _Preview(layout: _draft, rows: [
                    for (final id in rows)
                      if (!_draft.hiddenRows.contains(id)) names[id]!,
                  ]),
                  const SizedBox(height: 20),
                  SettingsSection(
                    title: 'Tabs',
                    subtitle:
                        'The first tab opens at start. Stream is always shown.',
                    children: [
                      _list(
                        entries: [
                          for (final t in _draft.tabs)
                            (t, homeTabInfo[t]!.$3, homeTabInfo[t]!.$1),
                        ],
                        hidden: _draft.hiddenTabs,
                        locked: 'stream',
                        onOrder: (v) => _set(_draft.copyWith(tabs: v)),
                        onHidden: (v) => _set(_draft.copyWith(hiddenTabs: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SettingsSection(
                    title: 'Rows on the Stream tab',
                    subtitle:
                        'Move rows into the order you like, or hide them.',
                    children: [
                      _list(
                        entries: [
                          for (final id in rows)
                            (
                              id,
                              names[id]!,
                              id == 'libraries'
                                  ? Icons.video_library_outlined
                                  : Icons.view_carousel_outlined
                            ),
                        ],
                        hidden: _draft.hiddenRows,
                        // Rows of a library that is missing today keep
                        // their place for when it is back.
                        onOrder: (v) => _set(_draft.copyWith(rows: [
                          ...v,
                          ..._draft.rows.where((r) => !v.contains(r)),
                        ])),
                        onHidden: (v) => _set(_draft.copyWith(hiddenRows: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SettingsSection(
                    title: 'Posters',
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Text('Size'),
                            Expanded(
                              child: Slider(
                                key: const Key('layout-scale'),
                                min: HomeLayout.minScale,
                                max: HomeLayout.maxScale,
                                divisions: 9,
                                label: '${(_draft.posterScale * 100).round()}%',
                                value: _draft.posterScale,
                                onChanged: (v) => _set(_draft.copyWith(
                                    posterScale: (v * 10).round() / 10)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SettingsDropdownTile<int>(
                        icon: Icons.density_medium,
                        title: 'Space between rows',
                        value: _draft.rowSpacing,
                        items: [
                          for (final (i, l) in kRowSpacingLabels.indexed)
                            DropdownMenuItem(value: i, child: Text(l)),
                        ],
                        onChanged: (v) => _set(_draft.copyWith(rowSpacing: v)),
                      ),
                      SettingsSwitchTile(
                        icon: Icons.title,
                        title: 'Titles under posters',
                        value: _draft.showTitles,
                        onChanged: (v) => _set(_draft.copyWith(showTitles: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SettingsSection(
                    title: 'My layouts',
                    subtitle: 'Keep several and switch between them.',
                    children: [
                      for (final l in saved)
                        SettingsActionTile(
                          icon: Icons.dashboard_outlined,
                          title: l.name,
                          subtitle: 'Load into the editor',
                          onTap: () => _set(l),
                          trailing: IconButton(
                            tooltip: 'Delete ${l.name}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => saveSetting(
                                context,
                                ref
                                    .read(settingsProvider.notifier)
                                    .deleteLayout(l.name)),
                          ),
                        ),
                      SettingsActionTile(
                        key: const Key('layout-save-as'),
                        icon: Icons.bookmark_add_outlined,
                        title: 'Keep this one as...',
                        onTap: _saveAs,
                      ),
                      SettingsActionTile(
                        key: const Key('layout-reset'),
                        icon: Icons.restart_alt,
                        title: 'Back to the original layout',
                        onTap: () => _set(const HomeLayout()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Discard'),
              ),
              OutlinedButton.icon(
                key: const Key('layout-try'),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Try it'),
                onPressed: _try,
              ),
              FilledButton(
                key: const Key('layout-save'),
                onPressed: _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small drawing of the home screen that follows every change.
class _Preview extends StatelessWidget {
  final HomeLayout layout;
  final List<String> rows;
  const _Preview({required this.layout, required this.rows});

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    const small = TextStyle(fontSize: 9, height: 1.2);
    final h = 30 * layout.posterScale;
    return ExcludeFocus(
      child: Container(
        height: 230,
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.background.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          border: Border.all(color: tokens.cardBorder),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                children: [
                  for (final (i, t) in layout.visibleTabs.indexed)
                    Text(homeTabInfo[t]!.$2,
                        style: small.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: i == 0 ? accent : tokens.muted)),
                ],
              ),
              for (final name in rows)
                Padding(
                  padding: EdgeInsets.only(
                      top: const [4.0, 8.0, 15.0][layout.rowSpacing]),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small.copyWith(color: tokens.heading)),
                      const SizedBox(height: 3),
                      SizedBox(
                        height: h + (layout.showTitles ? 6 : 0),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (var i = 0; i < 40; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Column(
                                  children: [
                                    Container(
                                      width: h * 2 / 3,
                                      height: h,
                                      color: tokens.cardBorder,
                                    ),
                                    if (layout.showTitles)
                                      Container(
                                        margin: const EdgeInsets.only(top: 3),
                                        width: h * 0.55,
                                        height: 2,
                                        color: tokens.muted,
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown over the home screen while a layout is being tried.
class LayoutTrialBar extends ConsumerWidget {
  const LayoutTrialBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trial = ref.watch(layoutTrialProvider);
    if (trial == null) return const SizedBox.shrink();
    final notifier = ref.read(layoutTrialProvider.notifier);
    return Center(
      heightFactor: 1,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Text('Trying a layout'),
              TextButton(
                key: const Key('trial-undo'),
                onPressed: notifier.end,
                child: const Text('Undo'),
              ),
              TextButton(
                onPressed: () => openLayoutPage(context),
                child: const Text('Keep editing'),
              ),
              FilledButton(
                key: const Key('trial-keep'),
                onPressed: () {
                  saveSetting(context,
                      ref.read(settingsProvider.notifier).setHomeLayout(trial));
                  notifier.end();
                },
                child: const Text('Keep'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
