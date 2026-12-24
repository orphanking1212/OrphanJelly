import 'dart:async';
import 'package:flutter/foundation.dart';

class SkipState {
  final Duration from, to;

  /// Moving along the time bar with a remote instead of a quick skip.
  final bool bar;
  final int presses, direction;

  /// The jump was made; the total stays on screen for a moment.
  final bool sent;

  const SkipState(this.from, this.to,
      {this.bar = false, this.presses = 0, this.direction = 0, this.sent = false});

  /// "+40 s"
  String get sum {
    final n = ((to - from).inMilliseconds / 1000).round();
    return '${n < 0 ? '-' : '+'}${n.abs()} s';
  }
}

/// Quick skips add up, to five minutes at most, and become one jump. On the
/// time bar there is no limit and it speeds up. Same rules as tv/src/seek.ts.
class SkipStack extends ValueNotifier<SkipState?> {
  static const limit = Duration(minutes: 5);
  final Duration Function() position, length;
  final Future<void> Function(Duration to) seek;
  final Duration wait, barWait, linger;

  SkipStack({
    required this.position,
    required this.length,
    required this.seek,
    this.wait = const Duration(milliseconds: 600),
    this.barWait = const Duration(seconds: 2),
    this.linger = const Duration(milliseconds: 800),
  }) : super(null);

  Timer? _timer;
  Duration? _landed;
  final _since = Stopwatch();

  /// The player needs a moment to arrive; until then it is where it jumped to.
  Duration get _place {
    final now = position(), landed = _landed;
    if (landed != null &&
        _since.elapsed < const Duration(seconds: 4) &&
        (now - landed).abs() > const Duration(seconds: 6)) {
      return landed;
    }
    return now;
  }

  bool get pending => value != null && !value!.sent;

  void add(int seconds, {bool bar = false}) {
    if (seconds == 0) return;
    final direction = seconds.sign;
    final now = _place;
    final c = value ?? SkipState(now, now, bar: bar, direction: direction);
    final presses = c.direction == direction ? c.presses + 1 : 1;
    final end = length();
    final step = !c.bar
        ? seconds.abs()
        : presses <= 5
            ? 10
            : presses <= 15
                ? 30
                : presses <= 40
                    ? 60
                    : (end.inSeconds ~/ 60).clamp(60, 3600);
    var to = c.to + Duration(seconds: direction * step);
    if (!c.bar) {
      if (to > c.from + limit) to = c.from + limit;
      if (to < c.from - limit) to = c.from - limit;
    }
    final last = end - const Duration(seconds: 1);
    if (end > Duration.zero && to > last) to = last;
    if (to < Duration.zero) to = Duration.zero;
    value = SkipState(c.from, to,
        bar: c.bar, presses: presses, direction: direction);
    _timer?.cancel();
    _timer = Timer(c.bar ? barWait : wait, commit);
  }

  Future<void> commit() async {
    final s = value;
    if (s == null || s.sent) return;
    _timer?.cancel();
    value = SkipState(s.from, s.to,
        bar: s.bar, presses: s.presses, direction: s.direction, sent: true);
    _timer = Timer(linger, () => value = null);
    _landed = s.to;
    _since
      ..reset()
      ..start();
    try {
      await seek(s.to);
    } catch (_) {}
  }

  /// Forget a jump that was not made yet.
  void clear() {
    _timer?.cancel();
    _landed = null;
    value = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
