import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/sync_play.dart';
import '../core/providers/settings_provider.dart';

/// Start, join or leave a group, and pick what the group watches.
Future<void> showSyncSheet(BuildContext context,
        {String itemId = '',
        required String userName,
        int startTicks = 0}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SyncSheet(itemId, userName, startTicks),
    );

class _SyncSheet extends ConsumerStatefulWidget {
  final String itemId;
  final String userName;
  final int startTicks;
  const _SyncSheet(this.itemId, this.userName, this.startTicks);

  @override
  ConsumerState<_SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends ConsumerState<_SyncSheet> {
  late Future<List<Map<String, dynamic>>> _groups = SyncPlay.groups();
  String? _error;

  Future<void> _try(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'The server refused. Check that SyncPlay is allowed for this user.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: ValueListenableBuilder<String?>(
            valueListenable: SyncPlay.group,
            builder: (context, name, _) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name ?? 'Watch together',
                      style: Theme.of(context).textTheme.titleLarge),
                  if (_error != null) Text(_error!),
                  if (name != null) ...[
                    if (widget.itemId.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.play_arrow),
                      title: const Text('Play this for the group'),
                      onTap: () {
                        Navigator.pop(context);
                        SyncPlay.playItem(widget.itemId, widget.startTicks,
                                followOn: ref
                                        .read(settingsProvider)
                                        .value
                                        ?.autoplayNext ??
                                    true)
                            .catchError((_) {});
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: const Text('Leave group'),
                      onTap: SyncPlay.leave,
                    ),
                  ] else ...[
                    ListTile(
                      leading: const Icon(Icons.group_add),
                      title: const Text('Start a group'),
                      onTap: () => _try(() =>
                          SyncPlay.create("${widget.userName}'s group")),
                    ),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _groups,
                      builder: (context, snap) => Column(children: [
                        for (final g in snap.data ?? const [])
                          ListTile(
                            leading: const Icon(Icons.groups),
                            title: Text('${g['GroupName']}'),
                            subtitle: Text(
                                (g['Participants'] as List? ?? []).join(', ')),
                            onTap: () => _try(
                                () => SyncPlay.join(g['GroupId'] as String)),
                          ),
                        if (snap.hasError) const Text('Could not list groups.'),
                      ]),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _groups = SyncPlay.groups()),
                      child: const Text('Refresh'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
