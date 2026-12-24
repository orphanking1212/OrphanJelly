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
        if (!_outdated(st)) {
          paused = st.paused;
          if (st.positionTicks > 0) positionTicks = st.positionTicks;
        }
      }
    }
    notifyListeners();
  }

  bool? _wantPaused;
  int? _wantTicks;
  bool _sending = false;
  DateTime? _changed;

  /// The buttons answer at once. The TV follows a moment later, and several
  /// quick taps on skip become one jump.
  Future<void> toggle() {
    paused = !paused;
    _wantPaused = paused;
    return _send();
  }

  /// How far the last quick skips add up, in seconds. Zero after a moment.
  int skipped = 0;
  Timer? _skipEnd;

  Future<void> skip(int seconds) {
    // Five minutes at most in one go.
    final sum = (skipped + seconds).clamp(-300, 300);
    final to = positionTicks + (sum - skipped) * 10000000;
    skipped = sum;
    positionTicks = to < 0 ? 0 : to;
    _skipEnd?.cancel();
    _skipEnd = Timer(const Duration(milliseconds: 1500), () {
      skipped = 0;
      if (current.value == this) notifyListeners();
    });
    _wantTicks = positionTicks;
    return _send();
  }

  Future<void> _send() async {
    _changed = DateTime.now();
    notifyListeners();
    if (_sending) return;
    _sending = true;
    try {
      while (_wantPaused != null || _wantTicks != null) {
        final pause = _wantPaused, at = _wantTicks;
        _wantPaused = _wantTicks = null;
        try {
          if (at != null) {
            await (rx != null
                ? rx!.skip(0, at)
                : CastApi().seek(session, tx!.sessionId, at));
          }
          if (pause != null) {
            await (rx != null
                ? rx!.togglePause(!pause)
                : CastApi().command(
                    session, tx!.sessionId, pause ? 'Pause' : 'Unpause'));
          }
        } catch (_) {}
        _changed = DateTime.now();
      }
    } finally {
      _sending = false;
    }
    await refresh();
  }

  /// Just after a tap the TV may still report how things were before it.
  bool _outdated(RemoteStatus st) {
    if (_sending) return true;
    final at = _changed;
    if (at == null || DateTime.now().difference(at) > settle) return false;
    return st.paused != paused ||
        (st.positionTicks - positionTicks).abs() > 80000000;
  }

  Duration settle = const Duration(seconds: 5);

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
    } catch (_) {}
    release();
  }

  /// Lets go of the device without stopping what it plays.
  void release() {
    _poll?.cancel();
    _skipEnd?.cancel();
    rx?.close();
    if (current.value == this) current.value = null;
  }
}
