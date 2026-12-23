import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/active_cast.dart';
import '../core/api/cast_api.dart';
import '../core/api/waterframes_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/waterframes_provider.dart';

const waterFramesIcon = Icons.filter_frames;

/// Plays an item on a frame in Minecraft and hands the controls to the cast
/// bar. Returns whether it started. Without [startTicks] the saved place
/// counts.
Future<bool> sendToWaterFrames(BuildContext context, WidgetRef ref,
    {required String itemId, int? startTicks}) async {
  final session = ref.read(sessionProvider);
  final games = ref.read(waterFramesGamesProvider);
  final api = ref.read(waterFramesApiProvider);
  if (session == null || games.isEmpty) return false;
  final messenger = ScaffoldMessenger.of(context);
  final game =
      games.length == 1 ? games.first : await _chooseGame(context, games);
  if (game == null) return false;

  void say(String text, {int seconds = 4}) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(text), duration: Duration(seconds: seconds)));
  }

  say('Sending to ${game.deviceName}…', seconds: 30);
  try {
    final queue = await api.queue(session, itemId, startTicks: startTicks);
    if (!await api.send(session, game, queue)) {
      say(
          'Minecraft got the request, but no frame started. Link a frame with '
          'J, stand near it, and read the message above your hotbar.',
          seconds: 10);
      return false;
    }
    ActiveCast(
      session: session,
      itemId: queue.ids.first,
      title: queue.title,
      positionTicks: queue.startTicks,
      tx: game,
    );
    say('Playing on ${game.deviceName}');
    return true;
  } on DioException catch (e) {
    final code = e.response?.statusCode;
    say(code == null
        ? 'The server could not be reached.'
        : 'The server refused (HTTP $code).');
  } on String catch (e) {
    say(e);
  } catch (_) {
    say('That did not work. Try again.');
  }
  return false;
}

Future<CastTarget?> _chooseGame(BuildContext context, List<CastTarget> games) =>
    showDialog<CastTarget>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Play in which game?'),
        children: [
          for (final g in games)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, g),
              child: Text(g.deviceName),
            ),
        ],
      ),
    );

enum WaterFramesButtonStyle { labelled, icon, card }

/// Sends one title to Minecraft. Takes no room while no game is connected.
class WaterFramesButton extends ConsumerStatefulWidget {
  final String itemId;
  final String type;
  final WaterFramesButtonStyle style;

  /// Where to begin, asked at the moment of sending; null for the saved place.
  final FutureOr<int?> Function()? startTicks;
  final VoidCallback? onStarted;

  const WaterFramesButton({
    super.key,
    required this.itemId,
    this.type = 'Video',
    this.style = WaterFramesButtonStyle.icon,
    this.startTicks,
    this.onStarted,
  });

  @override
  ConsumerState<WaterFramesButton> createState() => _WaterFramesButtonState();
}

class _WaterFramesButtonState extends ConsumerState<WaterFramesButton> {
  static const _label = 'Send to WaterFrames';
  bool _busy = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    var started = false;
    try {
      final ticks = await widget.startTicks?.call();
      if (!mounted) return;
      started = await sendToWaterFrames(context, ref,
          itemId: widget.itemId, startTicks: ticks);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (started && mounted) widget.onStarted?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (!WaterFramesApi.canSend(widget.type) ||
        ref.watch(waterFramesGamesProvider).isEmpty) {
      return const SizedBox.shrink();
    }
    final onPressed = _busy ? null : _send;
    const icon = Icon(waterFramesIcon);
    return switch (widget.style) {
      WaterFramesButtonStyle.labelled => OutlinedButton.icon(
          onPressed: onPressed, icon: icon, label: const Text(_label)),
      WaterFramesButtonStyle.icon =>
        IconButton(onPressed: onPressed, icon: icon, tooltip: _label),
      // A remote would have to step over it on every card. The page of the
      // title has the same button.
      WaterFramesButtonStyle.card => ExcludeFocus(
          child: IconButton(
            onPressed: onPressed,
            icon: icon,
            iconSize: 18,
            tooltip: _label,
            style: IconButton.styleFrom(
              backgroundColor: Colors.black54,
              disabledBackgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white38,
              minimumSize: const Size.square(34),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
    };
  }
}
