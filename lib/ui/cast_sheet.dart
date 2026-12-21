import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../core/api/cast_api.dart';
import '../core/api/jellyfin_api.dart';

class _Started {
  bool value = false;
}

/// Pick a device, start the item there, then control it. Returns true if
/// playback was started on another device.
Future<bool> showCastSheet(
  BuildContext context, {
  required Session session,
  required String itemId,
  required String title,
  int startTicks = 0,
}) async {
  final started = _Started();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CastSheet(
      session: session,
      itemId: itemId,
      title: title,
      startTicks: startTicks,
      started: started,
    ),
  );
  return started.value;
}

class _CastSheet extends StatefulWidget {
  final Session session;
  final String itemId;
  final String title;
  final int startTicks;
  final _Started started;
  const _CastSheet({
    required this.session,
    required this.itemId,
    required this.title,
    required this.startTicks,
    required this.started,
  });

  @override
  State<_CastSheet> createState() => _CastSheetState();
}

class _CastSheetState extends State<_CastSheet> {
  final _api = CastApi();
  List<CastTarget>? _targets;
  String? _error;
  CastTarget? _chosen;
  CastState? _remote;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _targets = null;
      _error = null;
    });
    try {
      final t = await _api.targets(widget.session);
      if (mounted) setState(() => _targets = t);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reach the server.');
    }
  }

  Future<void> _choose(CastTarget t) async {
    setState(() => _busy = true);
    try {
      await _api.play(widget.session, t.sessionId, widget.itemId, widget.startTicks);
      widget.started.value = true;
      _chosen = t;
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
      await _refresh();
    } catch (_) {
      if (mounted) setState(() => _error = 'That device did not accept the video.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refresh() async {
    final c = _chosen;
    if (c == null) return;
    try {
      final st = await _api.state(widget.session, c.sessionId);
      if (mounted) setState(() => _remote = st);
    } catch (_) {}
  }

  Future<void> _send(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {}
    await _refresh();
  }

  String _clock(int ticks) {
    final s = ticks ~/ 10000000;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    final mm = m.toString().padLeft(2, '0'), ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: _chosen == null ? _picker(context) : _controls(context),
      ),
    );
  }

  Widget _picker(BuildContext context) {
    final t = _targets;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text('Cast to…',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Look again',
              onPressed: _load),
        ]),
        Text(widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        if (_error != null) Text(_error!),
        if (_error == null && t == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (t != null && t.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
                'No devices found. Open Jellyfin on your TV, Roku, Fire TV or '
                'another device and sign in with this account, then tap refresh.'),
          ),
        if (t != null)
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final d in t)
                  ListTile(
                    leading: const Icon(Icons.cast),
                    title: Text(d.deviceName),
                    subtitle: d.client.isEmpty ? null : Text(d.client),
                    enabled: !_busy,
                    onTap: () => _choose(d),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    final r = _remote;
    final paused = r?.paused ?? false;
    final pos = r?.positionTicks ?? widget.startTicks;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Playing on ${_chosen!.deviceName}',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(r != null && r.nowPlaying.isNotEmpty ? r.nowPlaying : widget.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 12),
        Text(_clock(pos)),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 36,
              icon: const Icon(Icons.replay_10),
              onPressed: () => _send(() => _api.seek(
                  widget.session, _chosen!.sessionId, pos - 100000000)),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(
              iconSize: 44,
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
              onPressed: () => _send(
                  () => _api.command(widget.session, _chosen!.sessionId, 'PlayPause')),
            ),
            const SizedBox(width: 12),
            IconButton(
              iconSize: 36,
              icon: const Icon(Icons.forward_10),
              onPressed: () => _send(() => _api.seek(
                  widget.session, _chosen!.sessionId, pos + 100000000)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.stop),
          label: const Text('Stop casting'),
          onPressed: () async {
            await _send(
                () => _api.command(widget.session, _chosen!.sessionId, 'Stop'));
            if (mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
