import 'dart:async';
import 'package:flutter/foundation.dart';
import 'cast_api.dart';
import 'cast_receivers.dart';
import 'jellyfin_api.dart';

/// The video playing on another device. It outlives the cast sheet, so
/// closing the sheet or changing page never loses control of the TV.
class ActiveCast extends ChangeNotifier {
  static final current = ValueNotifier<ActiveCast?>(null);

  final Session session;
  String itemId;
  String title;
  final CastReceiver? rx;
  final CastTarget? tx;

  int positionTicks;
  bool paused = false;

  /// Something to tell the viewer, such as an error from the TV.
  String? problem;
  bool busy = false;

  Timer? _poll;
  bool _asking = false;
  int _misses = 0;
  int _ended = 0;

  ActiveCast({
    required this.session,
    required this.itemId,
    required this.title,
    required this.positionTicks,
    this.rx,
    this.tx,
    Duration every = const Duration(seconds: 2),
  }) {
    current.value?.release();
    current.value = this;
    _poll = Timer.periodic(every, (_) => refresh());
    refresh();
  }

  String get deviceName => rx?.name ?? tx?.deviceName ?? '';

  /// Several polls in a row went unanswered.
  bool get lost => _misses >= 5;

  /// Playback can be started again from the last known position.
  bool get canRestart => rx != null && (lost || problem != null);

  Future<RemoteStatus?> _status() async {
    if (rx != null) return rx!.status();
    final c = await CastApi().state(session, tx!.sessionId);
    // The device went on to the next episode by itself.
    if (c != null && c.hasItem && c.itemId.isNotEmpty && c.itemId != itemId) {
      itemId = c.itemId;
      title = c.nowPlaying;
    }
    return c == null
        ? null
        : RemoteStatus(c.paused, c.positionTicks, ended: !c.hasItem);
  }

  Future<void> refresh() async {
    if (_asking || busy || problem != null) return;
    _asking = true;
    RemoteStatus? st;
    try {
      st = await _status();
    } catch (_) {}
    _asking = false;
    if (current.value != this) return;
    if (st == null) {
      _misses++;
    } else {
      _misses = 0;
      if (st.error != null) {
        problem = st.error;
      } else if (st.ended) {
        // Once can be a gap between streams; three times is the end. A frame
        // in Minecraft needs longer to open its next episode.
        if (++_ended >= (tx?.client == 'WaterFrames' ? 8 : 3)) {
          release();
          return;
        }
      } else {
        _ended = 0;
        paused = st.paused;
        if (st.positionTicks > 0) positionTicks = st.positionTicks;
      }
    }
    notifyListeners();
  }

  Future<void> _do(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {}
    await refresh();
  }

  Future<void> toggle() => _do(() => rx != null
      ? rx!.togglePause(paused)
      : CastApi().command(session, tx!.sessionId, 'PlayPause'));

  Future<void> skip(int seconds) => _do(() => rx != null
      ? rx!.skip(seconds, positionTicks)
      : CastApi().seek(
          session, tx!.sessionId, positionTicks + seconds * 10000000));

  Future<void> restart() async {
    if (rx == null || busy) return;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await rx!.close();
      await rx!.start(session, itemId, title, positionTicks);
      _misses = 0;
      _ended = 0;
    } catch (e) {
      problem = '$e';
    }
    busy = false;
    if (current.value == this) notifyListeners();
  }

  Future<void> stop() async {
    try {
      await (rx != null
          ? rx!.stop()
          : CastApi().command(session, tx!.sessionId, 'Stop'));
      // The Roku collects the command from us: stay up until it has.
      if (rx is RokuReceiver) await Future.delayed(const Duration(seconds: 2));
    } catch (_) {}
    release();
  }

  /// Lets go of the device without stopping what it plays.
  void release() {
    _poll?.cancel();
    rx?.close();
    if (current.value == this) current.value = null;
  }
}
