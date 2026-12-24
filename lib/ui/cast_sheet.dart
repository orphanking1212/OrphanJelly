import 'dart:async';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../core/api/active_cast.dart';
import '../core/api/cast_api.dart';
import '../core/api/cast_receivers.dart';
import '../core/api/jellyfin_api.dart';
import 'mobile_shell.dart';
import 'player_host.dart';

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
  int? audioIndex,
  int? subtitleIndex,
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
      audioIndex: audioIndex,
      subtitleIndex: subtitleIndex,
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
  final int? audioIndex, subtitleIndex;
  final _Started started;
  const _CastSheet({
    required this.session,
    required this.itemId,
    required this.title,
    required this.startTicks,
    required this.audioIndex,
    required this.subtitleIndex,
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
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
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
      r.audioIndex = widget.audioIndex;
      r.subtitleIndex = widget.subtitleIndex;
      // Free the TV from an earlier cast before starting a new one.
      ActiveCast.current.value?.release();
      await r.start(widget.session, widget.itemId, widget.title, widget.startTicks);
      _begun(rx: r);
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
      for (var i = 0; i < 15 && !playing; i++) {
        await Future.delayed(const Duration(seconds: 1));
        final c = await _api.state(widget.session, t.sessionId);
        playing = c?.hasItem ?? false;
      }
      if (playing) {
        _begun(tx: t);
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
    if (e is String) return '$e.';
    if (e is TimeoutException) return 'timed out waiting for the TV.';
    return 'did not accept the video ($e).';
  }

  /// Also runs when the sheet was closed while the TV was still loading.
  void _begun({CastReceiver? rx, CastTarget? tx}) {
    widget.started.value = true;
    ActiveCast(
      session: widget.session,
      itemId: widget.itemId,
      title: widget.title,
      positionTicks: widget.startTicks,
      rx: rx,
      tx: tx,
    );
    if (!mounted && PlayerHost.state.value?.args.itemId == widget.itemId) {
      PlayerHost.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ValueListenableBuilder<ActiveCast?>(
          valueListenable: ActiveCast.current,
          builder: (context, cast, _) =>
              cast != null && cast.itemId == widget.itemId && !_busy
                  ? CastControls(cast: cast)
                  : _picker(context),
        ),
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
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Starting on the TV. This can take a minute…'),
          ),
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
}

String _clock(int ticks) {
  final s = ticks ~/ 10000000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final mm = m.toString().padLeft(2, '0'), ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}

/// Controls for whatever is playing on another device.
class CastControls extends StatelessWidget {
  final ActiveCast cast;
  const CastControls({super.key, required this.cast});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: cast,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Playing on ${cast.deviceName}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(cast.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 12),
            if (cast.problem != null || cast.lost)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  cast.problem ??
                      'No answer from ${cast.deviceName}. Still trying…',
                  textAlign: TextAlign.center,
                ),
              ),
            if (cast.rx?.notice case final note?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(note,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            Text(cast.skipped == 0
                ? _clock(cast.positionTicks)
                : '${_clock(cast.positionTicks)}   (${cast.skipped > 0 ? '+' : ''}${cast.skipped} s)'),
            const SizedBox(height: 12),
            if (cast.busy)
              const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.replay_10),
                    tooltip: 'Back 10s',
                    onPressed: () => cast.skip(-10),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    iconSize: 44,
                    icon: Icon(cast.paused ? Icons.play_arrow : Icons.pause),
                    tooltip: cast.paused ? 'Play' : 'Pause',
                    onPressed: cast.toggle,
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.forward_10),
                    tooltip: 'Forward 10s',
                    onPressed: () => cast.skip(10),
                  ),
                ],
              ),
            if (cast.rx case final rx? when rx.hasRemote) _RemotePad(rx: rx),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (cast.canRestart && !cast.busy)
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: Text('Resume at ${_clock(cast.positionTicks)}'),
                    onPressed: cast.restart,
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop casting'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    cast.stop();
                  },
                ),
              ],
            ),
          ],
        ),
      );
}

/// The TV's own remote: arrows, OK, Back and Home.
class _RemotePad extends StatelessWidget {
  final CastReceiver rx;
  const _RemotePad({required this.rx});

  @override
  Widget build(BuildContext context) {
    Widget key(IconData icon, String label, String button) => IconButton(
          iconSize: 28,
          tooltip: label,
          icon: Icon(icon),
          onPressed: () => rx.press(button),
        );
    return ExpansionTile(
      key: const Key('cast-remote'),
      leading: const Icon(Icons.settings_remote),
      title: const Text('TV remote'),
      shape: const Border(),
      children: [
        key(Icons.keyboard_arrow_up, 'Up', 'Up'),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            key(Icons.keyboard_arrow_left, 'Left', 'Left'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton.tonal(
                onPressed: () => rx.press('Select'),
                child: const Text('OK'),
              ),
            ),
            key(Icons.keyboard_arrow_right, 'Right', 'Right'),
          ],
        ),
        key(Icons.keyboard_arrow_down, 'Down', 'Down'),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            key(Icons.arrow_back, 'Back on the TV', 'Back'),
            const SizedBox(width: 24),
            key(Icons.home, 'Home on the TV', 'Home'),
          ],
        ),
      ],
    );
  }
}

/// A small bar over every page while something plays on another device.
class CastBar extends StatelessWidget {
  final GoRouter router;
  const CastBar({super.key, required this.router});

  void _open(ActiveCast cast) {
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(child: CastControls(cast: cast)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ActiveCast?>(
        valueListenable: ActiveCast.current,
        builder: (context, cast, _) {
          if (cast == null) return const SizedBox.shrink();
          final phone = MediaQuery.sizeOf(context).width < phoneWidth;
          return Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12,
                  MediaQuery.paddingOf(context).bottom + (phone ? 72 : 12)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: ListenableBuilder(
                    listenable: cast,
                    builder: (context, _) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.cast_connected),
                      title: Text(cast.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        cast.problem != null
                            ? 'Problem on ${cast.deviceName}. Tap for options'
                            : cast.lost
                                ? 'No answer from ${cast.deviceName}'
                                : '${cast.deviceName} · '
                                    '${_clock(cast.positionTicks)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // No tooltip: this sits above the app's overlay.
                      trailing: IconButton(
                        icon: Icon(
                            cast.paused ? Icons.play_arrow : Icons.pause),
                        onPressed: cast.toggle,
                      ),
                      onTap: () => _open(cast),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
