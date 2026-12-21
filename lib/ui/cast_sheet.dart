import 'dart:async';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/cast_api.dart';
import '../core/api/cast_receivers.dart';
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
  List<CastReceiver>? _native;
  List<CastTarget>? _apps;
  String? _error;
  CastReceiver? _rx;
  CastTarget? _tx;
  RemoteStatus? _status;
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
    // Leave the video playing on the TV, just let go of the connection.
    _rx?.close();
    super.dispose();
  }

  void _load() {
    setState(() {
      _native = null;
      _apps = null;
      _error = null;
    });
    discoverReceivers().then((l) {
      if (mounted) setState(() => _native = l);
    }).catchError((_) {
      if (mounted) setState(() => _native = []);
    });
    _api.targets(widget.session).then((l) {
      if (mounted) setState(() => _apps = l);
    }).catchError((_) {
      if (mounted) setState(() => _apps = []);
    });
  }

  Future<void> _chooseReceiver(CastReceiver r) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await r.start(widget.session, widget.itemId, widget.title, widget.startTicks);
      widget.started.value = true;
      _rx = r;
      _beginPolling();
    } catch (e) {
      if (mounted) setState(() => _error = '${r.name}: ${_why(e)}');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _chooseApp(CastTarget t) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.play(widget.session, t.sessionId, widget.itemId, widget.startTicks);
      var playing = false;
      for (var i = 0; i < 15 && !playing && mounted; i++) {
        await Future.delayed(const Duration(seconds: 1));
        final c = await _api.state(widget.session, t.sessionId);
        playing = c?.hasItem ?? false;
      }
      if (!mounted) return;
      if (playing) {
        widget.started.value = true;
        _tx = t;
        _beginPolling();
      } else {
        _error = '${t.deviceName} got the request but did not start playing.';
      }
    } catch (e) {
      if (mounted) setState(() => _error = '${t.deviceName}: ${_why(e)}');
    }
    if (mounted) setState(() => _busy = false);
  }

  String _why(Object e) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      return code != null ? 'request refused (HTTP $code).' : 'could not connect.';
    }
    if (e is TimeoutException) return 'timed out waiting for the TV.';
    return 'did not accept the video ($e).';
  }

  void _beginPolling() {
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      RemoteStatus? st;
      if (_rx != null) {
        st = await _rx!.status();
      } else if (_tx != null) {
        final c = await _api.state(widget.session, _tx!.sessionId);
        if (c != null) st = RemoteStatus(c.paused, c.positionTicks);
      }
      if (mounted) setState(() => _status = st ?? _status);
    } catch (_) {}
  }

  int get _pos => _status?.positionTicks ?? widget.startTicks;
  bool get _paused => _status?.paused ?? false;
  String get _deviceName => _rx?.name ?? _tx?.deviceName ?? '';

  Future<void> _do(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {}
    await _refresh();
  }

  Future<void> _toggle() => _do(() => _rx != null
      ? _rx!.togglePause(_paused)
      : _api.command(widget.session, _tx!.sessionId, 'PlayPause'));

  Future<void> _skip(int seconds) => _do(() => _rx != null
      ? _rx!.skip(seconds, _pos)
      : _api.seek(widget.session, _tx!.sessionId, _pos + seconds * 10000000));

  Future<void> _stopCasting() async {
    await _do(() => _rx != null
        ? _rx!.stop()
        : _api.command(widget.session, _tx!.sessionId, 'Stop'));
    if (mounted) Navigator.of(context).pop();
  }

  String _clock(int ticks) {
    final s = ticks ~/ 10000000;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    final mm = m.toString().padLeft(2, '0'), ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final casting = _rx != null || _tx != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: casting ? _controls(context) : _picker(context),
      ),
    );
  }

  Widget _picker(BuildContext context) {
    final native = _native, apps = _apps;
    final scanning = native == null || apps == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text('Cast to…',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          if (scanning)
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2)),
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
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final r in native ?? <CastReceiver>[])
                ListTile(
                  leading: Icon(r.kind == 'Roku' ? Icons.tv : Icons.cast),
                  title: Text(r.name),
                  subtitle: Text(r.kind),
                  enabled: !_busy,
                  onTap: () => _chooseReceiver(r),
                ),
              if (apps != null && apps.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(
                    native != null && native.isEmpty
                        ? 'No TVs found directly. These have OrphanJelly or Jellyfin open:'
                        : 'Devices with OrphanJelly or Jellyfin open',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                for (final d in apps)
                  ListTile(
                    leading: const Icon(Icons.devices),
                    title: Text(d.deviceName),
                    subtitle: d.client.isEmpty ? null : Text(d.client),
                    enabled: !_busy,
                    onTap: () => _chooseApp(d),
                  ),
              ],
              if (!scanning &&
                  native.isEmpty &&
                  apps.isEmpty &&
                  _error == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                      'Nothing found. Make sure the TV is on and on the same Wi-Fi, '
                      'or open Jellyfin on it, then tap refresh.'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Playing on $_deviceName',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 12),
        Text(_clock(_pos)),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 36,
              icon: const Icon(Icons.replay_10),
              onPressed: () => _skip(-10),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(
              iconSize: 44,
              icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
              onPressed: _toggle,
            ),
            const SizedBox(width: 12),
            IconButton(
              iconSize: 36,
              icon: const Icon(Icons.forward_10),
              onPressed: () => _skip(10),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.stop),
          label: const Text('Stop casting'),
          onPressed: _stopCasting,
        ),
      ],
    );
  }
}
