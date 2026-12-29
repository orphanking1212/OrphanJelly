/// Decides by itself how much the server may send, from what the player sees.
/// Holds no timers and no player, so that tests can feed it anything.
library;

/// Best first: bits per second and the tallest picture worth sending with it.
const List<(int, int)> kQualitySteps = [
  (20000000, 1080),
  (10000000, 1080),
  (8000000, 1080),
  (4000000, 720),
  (2000000, 480),
  (1000000, 360),
];

/// The tallest picture that still looks good at [bitrate].
int heightFor(int bitrate) {
  for (final (rate, height) in kQualitySteps) {
    if (bitrate >= rate) return height;
  }
  return kQualitySteps.last.$2;
}

enum QualityMove {
  none,

  /// Ask the server for less: see [AutoQuality.bitrate].
  lower,

  /// There is room again: measure the line, then call [AutoQuality.raise].
  tryHigher,

  /// The line is fine but this device cannot draw fast enough.
  polishOff,
}

class AutoQuality {
  /// What the file itself needs, 0 when the server did not say.
  final int fileBitrate;

  /// The current ceiling. 0 means the original file.
  int bitrate;

  AutoQuality({required this.fileBitrate, int? speed})
      : bitrate = startFor(fileBitrate, speed);

  /// [speed] in bits per second, null when it was not measured.
  static int startFor(int fileBitrate, int? speed) {
    if (speed == null || speed <= 0) return 0;
    if (fileBitrate > 0 && fileBitrate <= speed * .8) return 0;
    // An unknown file on a fast line is worth a try.
    if (fileBitrate <= 0 && speed >= 25000000) return 0;
    return _fitting((speed * .8).round());
  }

  static int _fitting(int most) {
    for (final (rate, _) in kQualitySteps) {
      if (rate <= most) return rate;
    }
    return kQualitySteps.last.$1;
  }

  final List<Duration> _stalls = [];
  bool _waiting = false;
  Duration _waitingSince = Duration.zero;
  Duration _lastMove = Duration.zero;
  Duration _calmSince = Duration.zero;
  Duration _patience = const Duration(minutes: 2);
  bool _raised = false;
  double? _lastAhead;
  int _shrinking = 0;
  int _lastDrops = 0;
  int _slowRounds = 0;
  bool _polishGone = false;

  /// After a jump or a new stream the player always waits a moment.
  Duration _quietUntil = const Duration(seconds: 8);

  int get _now => bitrate > 0 ? bitrate : fileBitrate;
  bool get canLower => bitrate == 0 || bitrate > kQualitySteps.last.$1;

  /// Waiting right after a jump says nothing about the line.
  void jumped(Duration clock) {
    _quietUntil = clock + const Duration(seconds: 8);
    _waiting = false;
    _lastAhead = null;
    _shrinking = 0;
  }

  /// Called every two seconds. [clock] only ever grows. [ahead] is how many
  /// seconds are loaded, [speed] what arrives in bits per second and [drops]
  /// all frames left out so far; null where the system cannot tell. A polish
  /// somebody [polishChosen] by hand stays; the quality goes down instead.
  QualityMove sample({
    required Duration clock,
    required bool waiting,
    double? ahead,
    int? speed,
    int? drops,
    bool polishChosen = false,
  }) {
    if (clock < _quietUntil) {
      if (drops != null) _lastDrops = drops;
      _calmSince = clock;
      return QualityMove.none;
    }
    if (waiting && !_waiting) {
      _stalls.add(clock);
      _waitingSince = clock;
    }
    _waiting = waiting;
    _stalls.removeWhere((s) => clock - s > const Duration(minutes: 1));
    if (waiting) _calmSince = clock;

    // Two stops within a minute, or one long one.
    final stuck = _stalls.length >= 2 ||
        (waiting && clock - _waitingSince >= const Duration(seconds: 6));
    // Better still: act before it runs dry.
    if (ahead != null && _lastAhead != null && ahead < 6 && ahead < _lastAhead! - .3) {
      _shrinking++;
    } else {
      _shrinking = 0;
    }
    _lastAhead = ahead;
    final tooSlow = speed != null && speed > 0 && _now > 0 && speed < _now;
    if ((stuck || (_shrinking >= 3 && tooSlow)) && canLower) {
      return _lower(clock, speed);
    }

    // Dropped frames with plenty loaded: the device is too slow, not the line.
    if (drops != null) {
      final more = drops - _lastDrops;
      _lastDrops = drops;
      _slowRounds = more >= 8 && (ahead ?? 0) > 5 ? _slowRounds + 1 : 0;
      if (_slowRounds >= 3) {
        _slowRounds = 0;
        if (!_polishGone && !polishChosen) {
          _polishGone = true;
          return QualityMove.polishOff;
        }
        if (canLower) return _lower(clock, null);
      }
    }

    if (bitrate > 0 &&
        clock - _calmSince >= _patience &&
        clock - _lastMove >= _patience &&
        (ahead == null || ahead >= 15)) {
      _calmSince = clock;
      return QualityMove.tryHigher;
    }
    return QualityMove.none;
  }

  QualityMove _lower(Duration clock, int? speed) {
    // Going up did not hold: wait longer before the next try.
    if (_raised) _patience *= 2;
    _raised = false;
    final needed = _now > 0 ? _now : 20000000;
    var most = (needed * .7).round();
    if (speed != null && speed > 0 && speed * .8 < most) most = (speed * .8).round();
    bitrate = _fitting(most);
    _moved(clock);
    return QualityMove.lower;
  }

  /// One step up when [speed] leaves room for it. False: stay.
  bool raise(Duration clock, int speed) {
    if (bitrate == 0) return false;
    final at = kQualitySteps.indexWhere((s) => s.$1 == bitrate);
    var next = at > 0 ? kQualitySteps[at - 1].$1 : 0;
    // Nothing between here and the file itself.
    if (next == 0 || (fileBitrate > 0 && next >= fileBitrate)) next = 0;
    final needed = next > 0 ? next : (fileBitrate > 0 ? fileBitrate : 25000000);
    if (speed < needed * 1.6) return false;
    bitrate = next;
    _raised = true;
    _moved(clock);
    return true;
  }

  void _moved(Duration clock) {
    _lastMove = clock;
    _calmSince = clock;
    _stalls.clear();
    jumped(clock);
  }
}
