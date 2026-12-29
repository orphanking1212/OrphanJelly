import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'controller_navigation.dart';
import 'gamepad.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'fullscreen.dart';
import 'skip_badge.dart';
import 'touch_controls.dart';
import '../core/browser.dart';
import '../core/platform.dart';
import '../core/skip_stack.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/account_providers.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import '../core/providers/settings_provider.dart';
import 'cast_sheet.dart';
import 'waterframes_button.dart';
import 'sync_sheet.dart';
import 'pip.dart';
import 'pip_controls.dart';
import 'player_host.dart';
import '../core/api/device_identity.dart';
import '../core/downloads.dart';
import '../core/api/remote_control.dart';
import '../core/api/sync_play.dart';
import '../core/playback/auto_quality.dart';
import '../core/playback/ending.dart';
import '../core/playback/watch_state.dart';

/// Something picked in the player. It holds for everything played after it,
/// until the setting behind it is changed or the app is closed.
class _Choice<T> {
  T? _picked, _setting;
  T from(T setting) =>
      _setting == setting ? _picked ?? setting : setting;
  bool holds(T setting) => _picked != null && _setting == setting;
  void pick(T value, T setting) {
    _picked = value;
    _setting = setting;
  }
}

final _bitrateChoice = _Choice<int>();
final _videoChoice = _Choice<int>();
final _voiceChoice = _Choice<int>();

class PlayPage extends ConsumerStatefulWidget {
  final PlayArgs args;

  /// Shown as the small player while the rest of the app is used.
  final bool mini;
  const PlayPage({super.key, required this.args, this.mini = false});

  @override
  ConsumerState<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends ConsumerState<PlayPage>
    with WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _video;
  final List<StreamSubscription<dynamic>> _subs = [];
  int _videoLevel = 0; // 0 off, 1 light, 2 medium, 3 strong
  int _voiceMode = 0; // 0 off, 1 voice boost, 2 voice boost + night
  AppSettings _settings = const AppSettings();
  bool _initialTrackApplied = false;
  bool _userPickedAudio = false;
  final _focus = FocusNode();
  late final MediaApi _api = ref.read(mediaApiProvider);
  Timer? _progressTimer;
  Timer? _hideTimer;

  Session? _session;
  MediaItem? _item;
  PlaybackDecision? _decision;

  int _bitrate = kAutoBitrate; // 0 = original
  int _bitrateSetting = kAutoBitrate;
  AutoQuality? _auto;
  Timer? _sampler;
  bool _sampling = false;
  final _clock = Stopwatch()..start();

  /// What to go back and on to.
  PlayArgs? _previous, _following;

  /// The place the stream was opened at, until the picture has arrived there.
  /// Positions before it are not where the viewer is.
  Duration? _landing;
  Future<void>? _reporting;
  int _losses = 0;
  Duration _lostAt = Duration.zero;
  int? _audioIndex; // server audio stream (while transcoding)
  int _subIndex = -1; // server subtitle stream, -1 = off (while transcoding)
  String? _mpvAudio; // last chosen mpv audio track id (direct play)
  String? _mpvSub; // last chosen subtitle key (direct play)
  List<({String type, Duration start, Duration end})> _segments = const [];
  Timer? _skipTimer;
  Duration? _skipStart;
  bool _skipFaded = false;
  bool _forceTranscode = false;
  bool _started = false;
  bool _switching = false;
  bool _closing = false;
  bool _loadingStream = true;
  bool _errorHandled = false;
  bool _controlsVisible = true;
  bool _fullscreen = false;
  static bool _muted = false;
  static double _volume = 100;
  double? _dragMs;

  /// Quick skips add up on screen and become one jump.
  late final SkipStack _skips = SkipStack(
    position: () => _player.state.position,
    length: () => _player.state.duration,
    seek: _userSeek,
  )..addListener(() {
      if (mounted) setState(() {});
    });

  /// On a TV, Up selects the time bar: Left and Right then move along it.
  bool _onBar = false;

  /// On a TV, the button under the cursor; null while none is.
  int? _tvAt;
  final Map<int, BuildContext> _tvSpots = {};
  bool _touching = false;
  Duration _lastPos = Duration.zero;
  DateTime _openedAt = DateTime.now();
  String? _error;
  Timer? _stall;
  bool _stalled = false;

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
    RemoteControl.player = _onRemote;
    SyncPlay.player = _onGroup;
    WidgetsBinding.instance.addObserver(this);
    // Room to load well ahead; sticks and TV boxes have little memory.
    _player = Player(
        configuration: PlayerConfiguration(
            bufferSize: (DeviceIdentity.isTv ? 64 : (isMobile ? 96 : 192)) *
                1024 *
                1024));
    _video = VideoController(_player);
    PlayerHost.onBack = _back;
    _fullscreen = PlayerHost.keepFullscreen;
    PlayerHost.keepFullscreen = false;
    _api; // needed by dispose, when ref is gone
    Pip.init(
      onClosed: _player.pause,
      onAction: _onPipAction,
      onAway: _onPipAway,
      onBack: _onPipBack,
    ).then((_) {
      if (mounted) setState(() {});
    });
    _subs.add(_player.stream.playing.listen((_) {
      _syncPip();
      // Phones that control this app should see a pause at once.
      _progress();
    }));
    _subs.add(_player.stream.position.listen((p) {
      final landing = _landing;
      if (landing != null) {
        if (p < landing - const Duration(seconds: 8)) return;
        _landing = null;
      }
      if (p > Duration.zero) _lastPos = p;
    }));
    _subs.add(_player.stream.completed.listen((done) {
      if (!done || _closing || _switching) return;
      if (DateTime.now().difference(_openedAt) < const Duration(seconds: 3)) {
        return;
      }
      final length = _player.state.duration;
      // The end may also only be the end of the connection.
      if (!reallyEnded(_lastPos, length) && _again()) {
        debugPrint('[JL] stopped at $_lastPos of $length: loading again');
        _reload();
        return;
      }
      _onCompleted();
    }));
    _subs.add(_player.stream.tracks.listen((tracks) {
      if (_closing || _switching) return;
      _applyPreferredAudio(tracks.audio);
    }));
    _subs.add(_player.stream.error.listen((e) {
      if (e.isEmpty || _closing || _switching || _errorHandled) return;
      // No working sound output says nothing about the file: keep playing it.
      if (e.toLowerCase().contains('audio device')) return;
      _errorHandled = true;
      _onPlayerError(e);
    }));
    _subs.add(_player.stream.buffering.listen(_onBuffering));
    _start();
    _showControls();
  }

  int _ticks() => _lastPos.inMicroseconds * 10;

  // --------------------------------------------------------- enhancement
  Future<bool> _setProp(String key, String value) async {
    try {
      await (_player.platform as dynamic).setProperty(key, value);
      return true;
    } catch (e) {
      debugPrint('[JL] set $key="$value" failed: $e');
      return false;
    }
  }

  Future<String> _getProp(String key) async {
    try {
      return '${await (_player.platform as dynamic).getProperty(key)}';
    } catch (e) {
      return '<error $e>';
    }
  }

  /// mpv properties can change while playing, so no restart is needed.
  Future<void> _applyEnhancement() async {
    if (kIsWeb) {
      browserEnhance(await _player.handle, _videoLevel, _voiceMode,
          _settings.evenVolume);
      return;
    }
    for (final e in videoProps(_videoLevel).entries) {
      final ok = await _setProp(e.key, e.value);
      if (!ok && e.key == 'vf' && e.value.contains('deblock')) {
        // deblock not available in this ffmpeg: fall back to denoise only
        await _setProp('vf', 'hqdn3d=3:2:6:4.5,unsharp=5:5:0.8:3:3:0.4');
      }
    }
    debugPrint('[JL] level=$_videoLevel vf="${await _getProp('vf')}" '
        'hwdec="${await _getProp('hwdec')}" '
        'hwdec-current="${await _getProp('hwdec-current')}" '
        'shaders="${await _getProp('glsl-shaders')}"');
    await _applyVoice();
    for (final e in subtitleProps(_settings.subtitleSize).entries) {
      await _setProp(e.key, e.value);
    }
  }

  Future<void> _applyVoice() async {
    if (kIsWeb) return;
    // Only when the speakers are stereo: real surround speakers keep theirs.
    int count(String v) => int.tryParse(v) ?? 0;
    final from = count(await _getProp('audio-params/channel-count'));
    final to = count(await _getProp('audio-out-params/channel-count'));
    final downmix = from > 2 && to <= 2;
    final plain = _voiceMode > 0 ? plainVoice : '';
    for (final e in audioProps(_voiceMode,
            downmix: downmix, even: _settings.evenVolume)
        .entries) {
      final ok = await _setProp(e.key, e.value);
      if (!ok && e.key == 'af') await _setProp('af', plain);
    }
    // Setting a wrong filter does not always fail loudly.
    if (_voiceMode > 0 && !(await _getProp('af')).contains('lavfi')) {
      await _setProp('af', plainVoice);
    }
    debugPrint('[JL] voice=$_voiceMode channels=$from>$to');
  }

  String? _canonicalLanguage(String? raw) {
    if (raw == null) return null;
    final code = raw.toLowerCase().trim();
    if (code.isEmpty) return null;
    const aliases = {
      'eng': 'en',
      'spa': 'es',
      'fra': 'fr',
      'fre': 'fr',
      'deu': 'de',
      'ger': 'de',
      'ita': 'it',
      'por': 'pt',
      'jpn': 'ja',
      'kor': 'ko',
      'zho': 'zh',
      'chi': 'zh',
      'rus': 'ru',
      'hin': 'hi',
      'ara': 'ar',
    };
    return aliases[code] ?? code;
  }

  bool _languageMatches(String? trackLanguage, String preferred) {
    final a = _canonicalLanguage(trackLanguage);
    final b = _canonicalLanguage(preferred);
    if (a == null || b == null) return false;
    if (a == b) return true;
    if (a.startsWith('$b-') || b.startsWith('$a-')) return true;
    return a.length >= 2 &&
        b.length >= 2 &&
        a.substring(0, 2) == b.substring(0, 2);
  }

  StreamInfo? _preferredAudioStream(MediaItem item, String preferred) {
    for (final stream in item.audioStreams) {
      if (_languageMatches(stream.language, preferred)) return stream;
    }
    return null;
  }

  /// Applies the preferred audio language once per stream load. For direct
  /// play this runs when mpv reports its tracks; transcode selection is passed
  /// to the server before playback starts.
  Future<void> _applyPreferredAudio(List<AudioTrack> tracks) async {
    if (_initialTrackApplied || _userPickedAudio || _closing) return;
    final preferred = _settings.audioLanguage;
    if (preferred.isEmpty) {
      _initialTrackApplied = true;
      return;
    }
    final real = tracks.where((t) => _realTrack(t.id)).toList();
    if (real.isEmpty) return; // wait for mpv's next tracks update
    AudioTrack? match;
    for (final track in real) {
      if (_languageMatches(track.language, preferred)) {
        match = track;
        break;
      }
    }
    if (match != null) {
      try {
        await _player.setAudioTrack(match);
        _mpvAudio = match.id;
      } catch (e) {
        debugPrint('[JL] preferred audio track failed: $e');
      }
    }
    _initialTrackApplied = true;
  }

  // ------------------------------------------------------------ playback
  Future<void> _start() async {
    final s = ref.read(sessionProvider);
    if (s == null) {
      setState(() => _error = 'Not logged in');
      return;
    }
    _session = s;
    try {
      final settings = await ref.read(settingsProvider.future);
      _settings = settings;
      final profile = ref.read(selectedProfileProvider);
      final isLocal =
          profile != null && normalizeUrl(profile.localUrl) == s.baseUrl;
      _bitrateSetting =
          isLocal ? settings.localBitrate : settings.remoteBitrate;
      _bitrate = _bitrateChoice.from(_bitrateSetting);
      _videoLevel = _videoChoice.from(settings.videoEnhance);
      _voiceMode = _voiceChoice.from(settings.voiceMode);
      if (kIsWeb) {
        browserPrepare(await _player.handle);
      } else {
        await _setProp('hwdec', settings.hardwareDecode.platformValue);
        // A server that starts converting needs longer than five seconds for
        // the first piece.
        await _setProp('network-timeout', '25');
        // Loaded ahead matters more than what was already seen.
        await _setProp('demuxer-max-back-bytes', '${24 * 1024 * 1024}');
        // After running dry, collect a little before going on.
        await _setProp('cache-pause-wait', '2');
      }
      await _applyEnhancement();

      final speed = _bitrate == kAutoBitrate ? _lineSpeed(s) : null;
      final item = _item = await _api.item(s, widget.args.itemId);
      if (speed != null) {
        _auto = AutoQuality(fileBitrate: item.bitrate, speed: await speed);
      }
      if (!mounted || _closing) return;
      unawaited(_findNeighbours(s, item));
      if (settings.audioLanguage.isNotEmpty) {
        final match = _preferredAudioStream(_item!, settings.audioLanguage);
        if (match != null) _audioIndex = match.index;
      }
      await _open(Duration(microseconds: widget.args.startTicks ~/ 10));
      ref.read(mediaApiProvider).skipSegments(s, _item!.id).then((v) {
        if (mounted) setState(() => _segments = v);
      }).catchError((Object e) {
        debugPrint('[JL] no skip segments: $e');
      });
      _syncPip();
      if ((isMobile || settings.startFullscreen) && !widget.mini) {
        await _enterFullscreen();
      }
      _progressTimer =
          Timer.periodic(const Duration(seconds: 10), (_) => _progress());
      _sampler = Timer.periodic(const Duration(seconds: 2), (_) => _sample());
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start playback: $e');
    }
  }

  /// A line that takes longer than this for the first small piece is slow.
  Future<int?> _lineSpeed(Session s) => _api
      .speed(s)
      .timeout(const Duration(seconds: 3), onTimeout: () => 1500000);

  /// Two attempts to go on from the same place, then it is not the line.
  bool _again() {
    if ((_lastPos - _lostAt).abs() > const Duration(seconds: 15)) _losses = 0;
    _lostAt = _lastPos;
    return ++_losses <= 2;
  }

  Future<void> _findNeighbours(Session s, MediaItem item) async {
    final args = widget.args;
    if (args.queue.isNotEmpty) {
      _previous = _queued(args.queueIndex - 1);
      _following = _queued(args.queueIndex + 1);
    } else {
      try {
        final n = await _api.neighbours(s, item);
        PlayArgs? to(MediaItem? e) => e == null
            ? null
            : PlayArgs(
                itemId: e.id,
                title: '${e.seriesName ?? ''} · S${e.parentIndexNumber ?? 0}'
                    'E${e.indexNumber ?? 0} · ${e.name}',
                startTicks: e.positionTicks);
        _previous = to(n.previous);
        _following = to(n.next);
      } catch (e) {
        debugPrint('[JL] no neighbours: $e');
      }
    }
    if (mounted) setState(() {});
  }

  bool get _hasNeighbours =>
      widget.args.queue.length > 1 || _item?.type == 'Episode';

  /// The buttons for the episode before and after.
  Future<void> _goTo(PlayArgs? to, {bool forward = false}) async {
    if (_closing || !mounted) return;
    if (SyncPlay.active) {
      if (forward && SyncPlay.hasNext) await SyncPlay.next();
      return;
    }
    if (to != null) await _leaveFor(to);
  }

  /// Saves the place, then plays [to] in the same window.
  Future<void> _leaveFor(PlayArgs to) async {
    if (_closing || !mounted) return;
    _closing = true;
    _progressTimer?.cancel();
    _sampler?.cancel();
    _hideTimer?.cancel();
    final app = ProviderScope.containerOf(context, listen: false);
    _player.pause().ignore();
    final told = _reportStopQuiet();
    // Usually at once, but a server that is converting may take seconds.
    await told.timeout(const Duration(seconds: 2), onTimeout: () {});
    if (!mounted) return;
    _handOver();
    PlayerHost.replace(to);
    await told;
    refreshWatched(app.invalidate);
  }

  // ---------------------------------------------------- automatic quality
  Future<void> _sample() async {
    final auto = _auto, s = _session;
    if (_bitrate != kAutoBitrate ||
        auto == null ||
        s == null ||
        _sampling ||
        _switching ||
        _closing ||
        !_started ||
        Pip.away.value ||
        !_player.state.playing) {
      return;
    }
    _sampling = true;
    try {
      double? ahead;
      int? speed, drops;
      if (!kIsWeb) {
        ahead = double.tryParse(await _getProp('demuxer-cache-duration'));
        final raw = double.tryParse(await _getProp('cache-speed'));
        if (raw != null) speed = (raw * 8).round();
        final a = int.tryParse(await _getProp('frame-drop-count'));
        final b = int.tryParse(await _getProp('decoder-frame-drop-count'));
        if (a != null || b != null) drops = (a ?? 0) + (b ?? 0);
      }
      final move = auto.sample(
          clock: _clock.elapsed,
          waiting: _player.state.buffering,
          ahead: ahead,
          speed: speed,
          drops: drops,
          polishChosen: _videoChoice.holds(_settings.videoEnhance));
      if (!mounted || _closing || _switching) return;
      switch (move) {
        case QualityMove.none:
          break;
        case QualityMove.lower:
          debugPrint('[JL] automatic quality down to ${auto.bitrate}');
          await _reload(keepPause: true);
        case QualityMove.polishOff:
          debugPrint('[JL] this device drops frames: polish off');
          _videoLevel = 0;
          await _applyEnhancement();
          if (mounted) setState(() {});
        case QualityMove.tryHigher:
          // Everybody would have to wait for it.
          if (SyncPlay.active) break;
          final now = await _api.speed(s, fresh: true);
          if (now != null &&
              mounted &&
              !_closing &&
              _bitrate == kAutoBitrate &&
              auto.raise(_clock.elapsed, now)) {
            debugPrint('[JL] automatic quality up to ${auto.bitrate}');
            await _reload(keepPause: true);
          }
      }
    } finally {
      _sampling = false;
    }
  }

  /// What the server may send, 0 for the file as it is.
  int get _limit => _bitrate == kAutoBitrate ? _auto?.bitrate ?? 0 : _bitrate;

  /// Leaving the app may be the last chance to say where one was.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _progress();
    }
  }

  Future<void> _enterFullscreen() async {
    if (_fullscreen) return;
    _fullscreen = true;
    try {
      setFullscreen(true);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  PlayArgs? _queued(int nextIndex) {
    final args = widget.args;
    if (nextIndex < 0 || nextIndex >= args.queue.length) return null;
    final next = args.queue[nextIndex];
    return PlayArgs(
      itemId: next.id,
      title: next.title,
      startTicks: next.startTicks,
      queue: args.queue,
      queueIndex: nextIndex,
    );
  }

  /// Called when the current item finishes. An explicit queue (Universe Map)
  /// takes priority; otherwise, with autoplay enabled, episodes advance to the
  /// next episode in the series, or the player closes.
  Future<void> _onCompleted() async {
    if (_closing) return;
    if (SyncPlay.active) {
      // The server moves everyone on together, and ignores repeats.
      if (SyncPlay.hasNext) await SyncPlay.next();
      return;
    }
    final duration = _player.state.duration;
    if (duration > Duration.zero) _lastPos = duration;
    final item = _item;

    // An explicit queue (Universe Map in-universe playback) fully owns what
    // plays next; when it is exhausted the player closes rather than falling
    // back to series autoplay.
    if (widget.args.queue.isNotEmpty && _session != null) {
      final queued = _queued(widget.args.queueIndex + 1);
      queued == null ? await _close() : await _leaveFor(queued);
      return;
    }

    if (_settings.autoplayNext &&
        item != null &&
        item.type == 'Episode' &&
        _session != null) {
      try {
        if (_following == null) await _findNeighbours(_session!, item);
        final next = _following;
        if (_closing || !mounted) return;
        if (next != null) {
          return await _leaveFor(
              PlayArgs(itemId: next.itemId, title: next.title, startTicks: 0));
        }
      } catch (e) {
        debugPrint('[JL] autoplay next episode failed: $e');
      }
    }
    if (mounted) await _close();
  }

  /// The stream opens at [to] by itself; browsers, and files that cannot do
  /// that, are sent there.
  Future<void> _land(Duration to) async {
    try {
      if (_player.state.duration == Duration.zero) {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(const Duration(seconds: 25));
      }
      var at = _player.state.position;
      if (!kIsWeb && at == Duration.zero) {
        at = await _player.stream.position
            .firstWhere((p) => p > Duration.zero)
            .timeout(const Duration(seconds: 25));
      }
      if (_landing == null && !kIsWeb) return;
      if ((at - to).abs() > const Duration(seconds: 8)) await _player.seek(to);
    } catch (_) {}
  }

  /// Asks the server how to play, loads the stream, resumes at [resumeAt].
  /// With [keepPause] a video paused in the meantime stays paused.
  Future<void> _open(Duration resumeAt, {bool keepPause = false}) async {
    // The server may have been found at its other address meanwhile.
    final s = _session = ref.read(sessionProvider) ?? _session!;
    final item = _item!;
    final api = _api;
    _switching = true;
    if (mounted) {
      setState(() {
        _loadingStream = true;
        _error = null;
      });
    }
    try {
      final d = await api.playbackInfo(
        s,
        item.id,
        maxBitrate: _limit > 0 ? _limit : (_forceTranscode ? 40000000 : 200000000),
        allowDirect: !_forceTranscode,
        exact: _bitrate > 0,
        mediaSourceId: item.mediaSourceId,
        audioIndex: _audioIndex,
        subtitleIndex: _subIndex,
      );
      _decision = d;
      _errorHandled = false;
      _lastPos = resumeAt;
      _landing = resumeAt > const Duration(seconds: 8) ? resumeAt : null;
      _auto?.jumped(_clock.elapsed);
      _mpvAudio = null;
      _mpvSub = null;
      _initialTrackApplied = false;
      _openedAt = DateTime.now();

      final resumes = resumeAt > Duration.zero;
      final now = _player.state;
      final paused = keepPause && !now.playing && !now.completed;
      await _player.open(
          Media(d.url, start: resumes && !kIsWeb ? resumeAt : null),
          play: !paused);
      try {
        await _player.setVolume(_muted ? 0 : _volume);
      } catch (_) {}
      await _applyPreferredAudio(_player.state.tracks.audio);
      if (resumes) await _land(resumeAt);
      _auto?.jumped(_clock.elapsed);
      if (SyncPlay.active) {
        // Wait paused until the server starts everyone together.
        await _player.pause();
        await SyncPlay.ready(resumeAt.inMicroseconds * 10, false);
      }

      try {
        await api.reportStart(s, item.id, d, _ticks());
      } catch (_) {}
      _started = true;
      // The number of channels is only known now.
      if (_voiceMode > 0 || _settings.evenVolume) unawaited(_applyVoice());
    } finally {
      _switching = false;
      if (mounted) setState(() => _loadingStream = false);
    }
    // A pause during the switch was not reported yet.
    if (!_player.state.playing) unawaited(_progress());
  }

  Future<void> _reportStopQuiet() async {
    final s = _session;
    final d = _decision;
    final item = _item;
    if (s == null || d == null || item == null || !_started) return;
    final ticks = _ticks();
    try {
      await WatchState.keep(s, item.id, ticks);
      // A report still on its way would arrive last and undo this one.
      await _reporting?.timeout(const Duration(seconds: 2), onTimeout: () {});
    } catch (_) {}
    for (var i = 0; i < 3; i++) {
      try {
        if (i > 0) await Future<void>.delayed(Duration(seconds: i));
        await _api.reportStop(s, item.id, d, ticks);
        await _api.keepEarlyPlace(s, item.id, ticks, item.runTimeTicks);
        await WatchState.saved(item.id);
        return;
      } catch (_) {}
    }
  }

  /// Re-requests the stream (new quality / audio / subtitle), keeps position.
  Future<void> _reload({bool keepPause = false}) async {
    if (_closing || _switching) return;
    final pos = _lastPos;
    _switching = true;
    if (mounted) setState(() => _loadingStream = true);
    await _reportStopQuiet()
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    _switching = false;
    if (!mounted || _closing) return;
    try {
      await _open(pos, keepPause: keepPause);
    } catch (e) {
      await _failUnlessPlaying('Playback failed: $e');
    }
  }

  /// The player also reports problems it recovers from by itself, so a video
  /// that keeps moving is left alone.
  Future<void> _failUnlessPlaying(String message) async {
    final before = _player.state.position;
    final opened = _openedAt;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted || _closing || opened != _openedAt) return;
    if (_player.state.position > before) {
      _errorHandled = false;
      return;
    }
    setState(() => _error = message);
  }

  void _onPlayerError(String e) {
    if (_closing || !mounted) return;
    debugPrint('[JL] player error: $e');
    final d = _decision;
    // It played before, so the file is fine and the line was not.
    final played = _started &&
        DateTime.now().difference(_openedAt) > const Duration(seconds: 20);
    if (d != null && !d.transcoding && !_forceTranscode && !played) {
      // Direct play failed: let the server transcode instead.
      _forceTranscode = true;
      _reload();
      return;
    }
    _recover(e);
  }

  /// Loads again from the same place when the picture really stands still.
  Future<void> _recover(String message) async {
    final before = _player.state.position;
    final opened = _openedAt;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted || _closing || opened != _openedAt) return;
    if (_player.state.position > before || !_again()) {
      return _failUnlessPlaying(message);
    }
    await _reload();
  }

  Future<void> _progress() {
    final now = _report();
    _reporting = now;
    return now;
  }

  Future<void> _report() async {
    final s = _session;
    final d = _decision;
    final item = _item;
    if (s == null || d == null || item == null || !_started || _closing) return;
    if (_switching) return;
    final ticks = _ticks();
    try {
      await _api.reportProgress(
        s,
        item.id,
        d,
        ticks,
        Pip.away.value ? Pip.awayPaused : !_player.state.playing,
      );
    } catch (_) {
      // Not lost: handed over once the server answers again.
      if (!_closing) await WatchState.keep(s, item.id, ticks);
    }
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    if (SyncPlay.active) SyncPlay.leave();
    _progressTimer?.cancel();
    _hideTimer?.cancel();
    if (_fullscreen) {
      try {
        setFullscreen(false);
      } catch (_) {}
      _fullscreen = false;
    }
    // A server that is converting takes seconds to answer: close right away
    // and refresh the lists once it has saved the position.
    final app = ProviderScope.containerOf(context, listen: false);
    final told = _reportStopQuiet();
    PlayerHost.close();
    await told;
    refreshWatched(app.invalidate);
  }

  /// Leaves the window as it is for whatever plays next.
  void _handOver() {
    PlayerHost.keepFullscreen = _fullscreen;
    _fullscreen = false;
  }

  bool get _autoPip =>
      ref.read(settingsProvider).value?.autoPip ?? _settings.autoPip;

  void _syncPip() {
    if (!mounted) return;
    Pip.update(
      playing: _player.state.playing,
      auto: _autoPip && !DeviceIdentity.isTv && !_closing,
    );
  }

  /// iPhones play the small window themselves, so they need an address the
  /// system's own player understands: always the server's converted stream.
  Future<void> _enterPip() async {
    final s = _session, item = _item;
    if (kIsWeb) return browserPip(await _player.handle).catchError((_) {});
    if (!Platform.isIOS) return Pip.enter();
    if (s == null || item == null) return;
    try {
      final d = await _api.playbackInfo(s, item.id,
          maxBitrate: _limit > 0 ? _limit : 40000000,
          allowDirect: false,
          mediaSourceId: item.mediaSourceId,
          audioIndex: _audioIndex,
          subtitleIndex: _subIndex);
      if (!mounted || _closing) return;
      await Pip.enter(url: d.url, at: _lastPos);
    } catch (e) {
      debugPrint('[JL] picture in picture: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Picture in picture could not start.')));
      }
    }
  }

  void _onPipAway(Duration at) {
    if (_player.state.playing) _player.pause();
    if (at > Duration.zero) _lastPos = at;
  }

  Future<void> _onPipBack(Duration at, bool play) async {
    if (!mounted || _closing) return;
    if (at > Duration.zero) {
      _lastPos = at;
      await _player.seek(at);
    }
    if (play) await _player.play();
    _progress();
  }

  void _onPipAction(String action) {
    switch (action) {
      case 'play' || 'pause':
        if (_player.state.playing != (action == 'play')) _togglePlay();
      case 'rewind':
        _seekBy(-_settings.seekStep);
      case 'forward':
        _seekBy(_settings.seekStep);
    }
  }

  /// Back closes an open menu, then shrinks or closes the player.
  void _back() {
    if (!mounted) return;
    if (_onBar && _skips.pending) {
      _skips.clear();
      return;
    }
    if (_tvAt != null && _controlsVisible) return _hideControls();
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else if (_autoPip && !DeviceIdentity.isTv) {
      _minimize();
    } else {
      _close();
    }
  }

  void _minimize() {
    if (!_started || _error != null || _closing) {
      _close();
      return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    _hideTimer?.cancel();
    if (_fullscreen) {
      setFullscreen(false);
      _fullscreen = false;
    }
    PlayerHost.minimize();
  }

  @override
  void didUpdateWidget(PlayPage old) {
    super.didUpdateWidget(old);
    if (!old.mini || widget.mini) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (isMobile) _enterFullscreen();
      _showControls();
    });
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    if (PlayerHost.onBack == _back) PlayerHost.onBack = null;
    if (PlayerHost.state.value == null) {
      Pip.exit();
      Pip.update(playing: false, auto: false);
    }
    WidgetsBinding.instance.removeObserver(this);
    _sampler?.cancel();
    // Closed from outside, e.g. by logging out: still tell the server.
    final s = _session, d = _decision, item = _item;
    if (!_closing && _started && s != null && d != null && item != null) {
      _closing = true;
      _reportStopQuiet();
    }
    _focus.dispose();
    _stall?.cancel();
    if (SyncPlay.player == _onGroup) SyncPlay.player = null;
    if (RemoteControl.player == _onRemote) RemoteControl.player = null;
    _progressTimer?.cancel();
    _hideTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _skipTimer?.cancel();
    _skips.dispose();
    if (kIsWeb) {
      final player = _player;
      player.handle.then(browserEnhanceEnd).whenComplete(player.dispose);
    } else {
      _player.dispose();
    }
    if (_fullscreen) {
      setFullscreen(false);
    }
    super.dispose();
  }

  // ------------------------------------------------------------ controls
  bool _onPad(PadButton b) {
    if (widget.mini) {
      if (b == PadButton.start) {
        PlayerHost.expand();
        return true;
      }
      if (b == PadButton.x) {
        _togglePlay();
        return true;
      }
      return false;
    }
    // Leave menus and dialogs to normal focus navigation.
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    switch (b) {
      case PadButton.a:
        if (_error != null) {
          _tryAgain();
          return true;
        }
        if (_skips.pending) {
          _skips.commit();
          return true;
        }
        if (_controlsVisible && _tvAt != null) {
          _tvPress();
          return true;
        }
        final skip = _trackSkip(_player.state.position);
        if (skip != null && (!_skipFaded || _controlsVisible)) {
          _skip(skip.end);
          return true;
        }
        _togglePlay();
      case PadButton.b:
        _onEscape();
        return true;
      case PadButton.x:
        _toggleMute();
      case PadButton.start:
        _toggleFullscreen();
      case PadButton.left:
        _sideways(-1);
      case PadButton.right:
        _sideways(1);
      case PadButton.up:
        _upDown(1);
      case PadButton.down:
        _upDown(-1);
      default:
        break;
    }
    _showControls();
    return true;
  }

  Future<void> _onRemote(String command, int ticks) async {
    if (!mounted || _closing) return;
    if (Pip.away.value && command != 'Stop' && command != 'Replace') {
      return Pip.command(command, Duration(microseconds: ticks ~/ 10));
    }
    switch (command) {
      case 'Pause':
        SyncPlay.active ? await SyncPlay.pause() : await _player.pause();
      case 'Unpause':
        SyncPlay.active ? await SyncPlay.unpause() : await _player.play();
      case 'PlayPause':
        await _togglePlay();
      case 'Seek':
        await _userSeek(Duration(microseconds: ticks ~/ 10));
      case 'Stop':
        await _close();
      case 'Replace': // another cast is about to take over this page
        _closing = true;
        _progressTimer?.cancel();
        _sampler?.cancel();
        await _reportStopQuiet()
            .timeout(const Duration(seconds: 2), onTimeout: () {});
        _handOver();
    }
  }

  Future<void> _userSeek(Duration to) async {
    if (_skips.pending) _skips.clear();
    _landing = null;
    _auto?.jumped(_clock.elapsed);
    if (SyncPlay.active) {
      await SyncPlay.seek(to.inMicroseconds * 10);
    } else {
      await _player.seek(to);
      _lastPos = to;
      _progress();
    }
  }

  /// Timed commands from the group.
  Future<void> _onGroup(String command, int ticks) async {
    if (!mounted || _closing) return;
    final to = Duration(microseconds: ticks ~/ 10);
    try {
      if (command == 'Unpause') {
        if ((_player.state.position - to).abs() >
            const Duration(milliseconds: 500)) {
          await _player.seek(to);
        }
        await _player.play();
      } else {
        await _player.pause();
        await _player.seek(to);
        if (command == 'Seek') await SyncPlay.ready(ticks, false);
      }
    } catch (_) {}
  }

  void _onBuffering(bool buffering) {
    _stall?.cancel();
    if (!SyncPlay.active || _closing) return;
    if (buffering) {
      // Ignore short hiccups so one seek does not stop everybody.
      _stall = Timer(const Duration(seconds: 1), () {
        _stalled = true;
        SyncPlay.buffering(_ticks(), _player.state.playing);
      });
    } else if (_stalled) {
      _stalled = false;
      SyncPlay.ready(_ticks(), _player.state.playing);
    }
  }

  Future<void> _togglePlay() async {
    if (SyncPlay.active) {
      _player.state.playing
          ? await SyncPlay.pause()
          : await SyncPlay.unpause();
      _showControls();
      return;
    }
    try {
      await _player.playOrPause();
    } catch (_) {}
    _showControls();
  }

  ({String type, Duration start, Duration end})? _skipAt(Duration p) {
    for (final m in _segments) {
      if (p >= m.start && p < m.end - const Duration(seconds: 2)) return m;
    }
    return null;
  }

  /// The segment at [p], starting the 8 second fade when a new one begins.
  ({String type, Duration start, Duration end})? _trackSkip(Duration p) {
    final m = _skipAt(p);
    if (m?.start != _skipStart) {
      _skipStart = m?.start;
      _skipFaded = false;
      _skipTimer?.cancel();
      if (m != null) {
        _skipTimer = Timer(const Duration(seconds: 8), () {
          if (mounted) setState(() => _skipFaded = true);
        });
      }
    }
    return m;
  }

  Future<void> _skip(Duration to) async {
    try {
      await _userSeek(to);
    } catch (e) {
      _snack('Skip failed: $e');
    }
  }

  Future<void> _findSubtitles() async {
    final item = _item;
    final s = _session;
    if (item == null || s == null) return;
    final api = ref.read(mediaApiProvider);
    try {
      _snack('Searching for subtitles...');
      var language = 'eng';
      try {
        final me = await ref.read(accountApiProvider).me(s);
        final wanted = '${me.configuration['SubtitleLanguagePreference'] ?? ''}';
        if (wanted.isNotEmpty) language = wanted;
      } catch (_) {
        // English is the best guess without the user's preference.
      }
      final found = await api.searchSubtitles(s, item.id, language);
      if (!mounted) return;
      if (found.isEmpty) {
        _snack('No subtitles found ($language). '
            'Settings > Account changes the subtitle language.');
        return;
      }
      final id = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => ListView(
          children: [
            for (final f in found)
              ListTile(
                title: Text('${f['Name']}'),
                subtitle: Text('${f['ProviderName']}'),
                onTap: () => Navigator.pop(c, '${f['Id']}'),
              ),
          ],
        ),
      );
      if (id == null || !mounted) return;
      final had = item.subtitleStreams.length;
      await api.downloadSubtitle(s, item.id, id);
      _snack('Downloading subtitle...');
      // The server refreshes the item in the background.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted || _closing) return;
        final fresh = await api.item(s, item.id);
        if (fresh.subtitleStreams.length > had) {
          setState(() => _item = fresh);
          _snack('Subtitle added. Pick it from the subtitle menu.');
          return;
        }
      }
      _snack('Downloaded. Reopen the video if it is not listed yet.');
    } catch (e) {
      _snack('Subtitle search failed: $e');
    }
  }

  void _seekBy(int seconds, {bool controls = true}) {
    _skips.add(seconds, bar: _onBar);
    if (controls) _showControls();
  }

  void _tryAgain() {
    _losses = 0;
    _item == null ? PlayerHost.replace(widget.args) : _reload();
  }

  /// Up and Down on a TV remote: the time bar and back. The TV has its own
  /// volume buttons.
  void _upDown(int direction) {
    if (!DeviceIdentity.isTv) {
      _setVolume(_volume + 5 * direction);
      return;
    }
    if (direction < 0 && _skips.pending) _skips.clear();
    setState(() {
      _onBar = direction > 0;
      _tvAt = _onBar
          ? null
          : _tvAt ?? _tvButtons().indexWhere((b) => b.main);
    });
    _showControls();
  }

  /// Left and Right: along the buttons when the cursor is there, else a skip.
  void _sideways(int direction) {
    final at = _tvAt;
    if (at == null || !_controlsVisible) {
      return _seekBy(direction * _settings.seekStep);
    }
    setState(() =>
        _tvAt = (at + direction).clamp(0, _tvButtons().length - 1).toInt());
    _showControls();
  }

  void _tvPress() {
    final at = _tvAt, all = _tvButtons();
    if (at == null || at >= all.length) return;
    _showControls();
    all[at].run(_tvSpots[at] ?? context);
  }

  Future<void> _setVolume(double v) async {
    _volume = v.clamp(0, 100).toDouble();
    _muted = false;
    if (mounted) setState(() {});
    try {
      await _player.setVolume(_volume);
    } catch (_) {}
    _showControls();
  }

  Future<void> _toggleMute() async {
    _muted = !_muted;
    if (mounted) setState(() {});
    try {
      await _player.setVolume(_muted ? 0 : _volume);
    } catch (_) {}
  }

  Future<void> _toggleFullscreen() async {
    _fullscreen = !_fullscreen;
    try {
      setFullscreen(_fullscreen);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _onEscape() async {
    if (_fullscreen && !isMobile) {
      await _toggleFullscreen();
    } else {
      _back();
    }
  }

  void _showControls() {
    if (!_controlsVisible && mounted) setState(() => _controlsVisible = true);
    _hideTimer?.cancel();
    _hideTimer =
        Timer(Duration(seconds: isMobile || DeviceIdentity.isTv ? 5 : 3), () {
      if (!mounted) return;
      _keepControls ? _showControls() : _hideControls();
    });
  }

  /// Buttons never go while somebody is using them or waits for the picture.
  bool get _keepControls =>
      !_player.state.playing ||
      _player.state.buffering ||
      _loadingStream ||
      _touching ||
      _dragMs != null ||
      _skips.value != null ||
      ModalRoute.of(context)?.isCurrent == false;

  void _hideControls() {
    _hideTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _controlsVisible = false;
      _onBar = false;
      _tvAt = null;
    });
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
  }

  // --------------------------------------------------------------- menus
  bool get _transcoding => _decision?.transcoding ?? false;

  /// Browsers cannot switch tracks inside a file, so the server does it.
  bool get _serverTracks => kIsWeb || _transcoding;

  String get _modeLabel {
    final d = _decision;
    if (d == null) return '';
    if (!d.transcoding) return 'Direct play';
    return _limit > 0
        ? 'Transcoding · ${_limit ~/ 1000000} Mbps'
        : 'Transcoding';
  }

  String _trackLabel(String? title, String? language, String id) {
    final parts = <String>[
      if (title != null && title.isNotEmpty) title,
      if (language != null && language.isNotEmpty) language,
    ];
    return parts.isEmpty ? 'Track $id' : parts.join(' · ');
  }

  Future<T?> _menuAt<T>(
      BuildContext btnContext, List<PopupMenuEntry<T>> items) {
    if (DeviceIdentity.isTv) return _sidePanel(items);
    final box = btnContext.findRenderObject() as RenderBox;
    final overlay =
        Overlay.of(btnContext).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy + box.size.height,
      overlay.size.width - topLeft.dx - box.size.width,
      0,
    );
    return showMenu<T>(context: btnContext, position: position, items: items);
  }

  /// On a TV, choices open as a list at the side, on the current one.
  Future<T?> _sidePanel<T>(List<PopupMenuEntry<T>> items) {
    final choices = items.whereType<PopupMenuItem<T>>().toList();
    bool on(PopupMenuItem<T> i) => i is CheckedPopupMenuItem<T> && i.checked;
    var start = choices.indexWhere(on);
    if (start < 0) start = choices.indexWhere((i) => i.enabled);
    return showDialog<T>(
      context: context,
      barrierColor: Colors.black38,
      builder: (c) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: const Color(0xF0141418),
          child: SizedBox(
            width: 330,
            height: double.infinity,
            child: Theme(
              data: ThemeData.dark(),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 28),
                children: [
                  for (final (n, i) in choices.indexed)
                    ListTile(
                      dense: true,
                      autofocus: n == start,
                      enabled: i.enabled,
                      leading: i.enabled
                          ? Icon(on(i) ? Icons.check : null, size: 20)
                          : null,
                      title: i.child,
                      onTap: () => Navigator.pop(c, i.value),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _realTrack(String id) => id != 'auto' && id != 'no';

  Future<void> _pickAudio(BuildContext ctx) async {
    final item = _item;
    if (item == null) return;

    if (_serverTracks) {
      if (item.audioStreams.isEmpty) {
        _snack('No audio tracks found');
        return;
      }
      final defaultIdx = item.audioStreams
          .where((a) => a.isDefault)
          .map((a) => a.index)
          .followedBy(item.audioStreams.map((a) => a.index))
          .first;
      final cur = _audioIndex ?? defaultIdx;
      final choice = await _menuAt<int>(ctx, [
        for (final a in item.audioStreams)
          CheckedPopupMenuItem<int>(
            value: a.index,
            checked: a.index == cur,
            child: Text(a.title),
          ),
      ]);
      if (choice != null) {
        _audioIndex = choice;
        _userPickedAudio = true;
        _initialTrackApplied = true;
        _reload(keepPause: true);
      }
      return;
    }

    final tracks =
        _player.state.tracks.audio.where((t) => _realTrack(t.id)).toList();
    if (tracks.isEmpty) {
      _snack('No audio tracks reported yet, try again in a moment');
      return;
    }
    final cur = _mpvAudio ?? _player.state.track.audio.id;
    final choice = await _menuAt<AudioTrack>(ctx, [
      for (final t in tracks)
        CheckedPopupMenuItem<AudioTrack>(
          value: t,
          checked: t.id == cur,
          child: Text(_trackLabel(t.title, t.language, t.id)),
        ),
    ]);
    if (choice != null) {
      try {
        await _player.setAudioTrack(choice);
        _mpvAudio = choice.id;
        _userPickedAudio = true;
        _initialTrackApplied = true;
      } catch (e) {
        _snack('Audio track failed: $e');
      }
    }
  }

  Future<void> _pickSubtitle(BuildContext ctx) async {
    final item = _item;
    if (item == null) return;

    if (_serverTracks) {
      final choice = await _menuAt<int>(ctx, [
        const PopupMenuItem<int>(
            value: -2, child: Text('Find subtitles online...')),
        CheckedPopupMenuItem<int>(
          value: -1,
          checked: _subIndex == -1,
          child: const Text('Off'),
        ),
        for (final sub in item.subtitleStreams)
          CheckedPopupMenuItem<int>(
            value: sub.index,
            checked: sub.index == _subIndex,
            child: Text('${sub.title} (burned in)'),
          ),
      ]);
      if (choice == -2) {
        _findSubtitles();
        return;
      }
      if (choice != null) {
        _subIndex = choice;
        _reload(keepPause: true);
      }
      return;
    }

    final embedded =
        _player.state.tracks.subtitle.where((t) => _realTrack(t.id)).toList();
    final choice = await _menuAt<String>(ctx, [
      const PopupMenuItem<String>(
          value: 'find', child: Text('Find subtitles online...')),
      CheckedPopupMenuItem<String>(
        value: 'off',
        checked: _mpvSub == 'off',
        child: const Text('Off'),
      ),
      for (final t in embedded)
        CheckedPopupMenuItem<String>(
          value: 'emb:${t.id}',
          checked: _mpvSub == 'emb:${t.id}',
          child: Text(_trackLabel(t.title, t.language, t.id)),
        ),
      for (final e in item.externalSubs)
        CheckedPopupMenuItem<String>(
          value: 'ext:${e.index}',
          checked: _mpvSub == 'ext:${e.index}',
          child: Text('${e.title} (external)'),
        ),
    ]);
    if (choice == null) return;
    if (choice == 'find') {
      _findSubtitles();
      return;
    }

    try {
      if (choice == 'off') {
        await _player.setSubtitleTrack(SubtitleTrack.no());
      } else if (choice.startsWith('emb:')) {
        final id = choice.substring(4);
        await _player.setSubtitleTrack(embedded.firstWhere((t) => t.id == id));
      } else {
        final idx = int.parse(choice.substring(4));
        final sub = item.externalSubs.firstWhere((x) => x.index == idx);
        final url = ref
            .read(mediaApiProvider)
            .subtitleUrl(_session!, item.id, _decision!.sourceId, sub);
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(url, title: sub.title, language: sub.language),
        );
      }
      _mpvSub = choice;
    } catch (e) {
      _snack('Subtitle failed: $e');
    }
  }

  String get _enhLabel {
    final parts = <String>[
      if (_videoLevel > 0) 'Polish: ${kVideoLevelLabels[_videoLevel]}',
      if (_voiceMode > 0) 'Voice',
    ];
    return parts.isEmpty ? '' : '  ·  ${parts.join(' · ')}';
  }

  Future<void> _pickEnhance(BuildContext ctx) async {
    final v = await _menuAt<String>(ctx, [
      const PopupMenuItem<String>(
          enabled: false, child: Text('Video denoise & polish')),
      for (var i = 0; i < kVideoLevelLabels.length; i++)
        CheckedPopupMenuItem<String>(
          value: 'v$i',
          checked: _videoLevel == i,
          child: Text(kVideoLevelLabels[i]),
        ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
          enabled: false, child: Text('Voice mode (clearer dialogue)')),
      for (var i = 0; i < kVoiceLabels.length; i++)
        CheckedPopupMenuItem<String>(
          value: 'a$i',
          checked: _voiceMode == i,
          child: Text(kVoiceLabels[i]),
        ),
    ]);
    if (v == null || !mounted) return;
    final level = int.parse(v.substring(1));
    if (v.startsWith('v')) {
      _videoChoice.pick(level, _settings.videoEnhance);
      if (level == _videoLevel) return;
      _videoLevel = level;
    } else {
      if (level == _voiceMode) return;
      _voiceMode = level;
      _voiceChoice.pick(level, _settings.voiceMode);
    }
    setState(() {});
    _applyEnhancement();
  }

  Widget _enhanceButton() => Builder(
        builder: (c) => IconButton(
          icon: const Icon(Icons.auto_fix_high),
          tooltip: 'Video polish & voice mode',
          onPressed: () => _pickEnhance(c),
        ),
      );

  Widget _castButton() => IconButton(
        icon: const Icon(Icons.cast),
        tooltip: 'Cast to another device',
        onPressed: _cast,
      );

  Future<void> _cast() async {
    final s = _session;
    if (s == null) return;
    final ticks = _player.state.position.inMicroseconds * 10;
    try {
      await _player.pause();
    } catch (_) {}
    if (!mounted) return;
    final started = await showCastSheet(context,
        session: s,
        itemId: widget.args.itemId,
        title: widget.args.title,
        startTicks: ticks,
        audioIndex: _audioIndex,
        subtitleIndex: _subIndex >= 0 ? _subIndex : null);
    if (started && mounted) _close();
  }

  /// Moves what plays here onto a frame in Minecraft, at the same place.
  Widget _waterFramesButton(
          [WaterFramesButtonStyle style = WaterFramesButtonStyle.icon]) =>
      WaterFramesButton(
        style: style,
        itemId: widget.args.itemId,
        startTicks: () async {
          final ticks = _player.state.position.inMicroseconds * 10;
          try {
            await _player.pause();
          } catch (_) {}
          return ticks;
        },
        onStarted: _close,
      );

  Future<void> _pickQuality(BuildContext ctx) async {
    final v = await _menuAt<int>(ctx, [
      for (final o in kBitrateOptions)
        CheckedPopupMenuItem<int>(
          value: o.$1,
          checked: o.$1 == _bitrate,
          child: Text(o.$2),
        ),
    ]);
    final s = _session, item = _item;
    if (v == null || s == null || item == null || !mounted || _closing) return;
    _bitrate = v;
    _bitrateChoice.pick(v, _bitrateSetting);
    _forceTranscode = false;
    _losses = 0;
    if (v == kAutoBitrate) {
      final speed = await _lineSpeed(s);
      _auto = AutoQuality(fileBitrate: item.bitrate, speed: speed);
      if (!mounted) return;
    }
    await _reload(keepPause: true);
  }

  String get _qualityMark =>
      _decision == null ? '…' : (_transcoding ? 'TC' : 'DP');

  Widget _qualityButton() => Builder(
        builder: (c) => IconButton(
          icon: Text(_qualityMark,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          tooltip: 'Quality (DP = direct play, TC = transcoding)',
          onPressed: () => _pickQuality(c),
        ),
      );

  // ------------------------------------------------------------------ UI
  Future<void> _download() async {
    final s = _session;
    final item = _item;
    if (s == null || item == null) return;
    await Downloads.load();
    final old = Downloads.find(item.id);
    if (old != null && old.error == null) {
      _snack(old.progress == 1 ? 'Already downloaded' : 'Already downloading');
      return;
    }
    _snack('Download started');
    await Downloads.start(s, item);
    if (!mounted) return;
    _snack(Downloads.find(item.id)?.error ?? 'Download finished');
  }

  Future<List<(String, String)>> _infoRows() async {
    // mpv properties; anything unavailable on this platform is left out
    Future<String?> prop(String key) async {
      final v = await _getProp(key);
      return v.isEmpty || v == 'null' || v.startsWith('<error') ? null : v;
    }

    String? rate(String? raw, int factor) {
      final n = double.tryParse(raw ?? '');
      return n == null ? null : '${(n * factor / 1000000).toStringAsFixed(1)} Mbps';
    }

    final audio = _player.state.track.audio;
    final sub = _player.state.track.subtitle;
    final w = _player.state.width, h = _player.state.height;
    final rows = <(String, String?)>[
      ('Mode', _modeLabel),
      ('Filters', _enhLabel.replaceFirst('  ·  ', '')),
      ('Resolution', w == null || h == null ? null : '$w × $h'),
      ('Video codec', await prop('video-codec')),
      ('Audio codec', await prop('audio-codec-name')),
      ('Video bitrate', rate(await prop('video-bitrate'), 1)),
      ('Audio bitrate', rate(await prop('audio-bitrate'), 1)),
      ('Network speed', rate(await prop('cache-speed'), 8)),
      ('Buffered', await prop('demuxer-cache-duration')),
      ('Audio track', [audio.title, audio.language].nonNulls.join(' · ')),
      ('Subtitles', [sub.title, sub.language].nonNulls.join(' · ')),
    ];
    return [
      for (final r in rows)
        if (r.$2 != null && r.$2!.isNotEmpty) (r.$1, r.$2!),
    ];
  }

  void _showInfo() {
    final item = _item;
    final about = item?.overview ?? '';
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.args.title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (about.isNotEmpty) ...[
                  Text(about),
                  const SizedBox(height: 12),
                ],
                // What has no button of its own on the small screen.
                if (isMobile) ...[
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    if (!kIsWeb)
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _download();
                        },
                        icon: const Icon(Icons.download),
                        label: const Text('Download'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _minimize();
                      },
                      icon: const Icon(Icons.picture_in_picture_alt),
                      label: const Text('Mini player'),
                    ),
                    _waterFramesButton(WaterFramesButtonStyle.labelled),
                  ]),
                  const SizedBox(height: 12),
                ],
                StreamBuilder<List<(String, String)>>(
                  stream: Stream.periodic(const Duration(seconds: 1))
                      .asyncMap((_) => _infoRows()),
                  builder: (context, snap) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final r in snap.data ?? const <(String, String)>[])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text('${r.$1}: ${r.$2}'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _topBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 28),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back',
            onPressed: _back,
          ),
          if (isMobile) _infoButton(),
          Expanded(
            child: Text(
              widget.args.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (isMobile) ...[
            _audioButton(),
            _enhanceButton(),
            _groupButton(),
            _castButton(),
          ] else ...[
            _infoButton(),
            if (!kIsWeb)
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: 'Download',
                onPressed: _download,
              ),
            IconButton(
              icon: const Icon(Icons.picture_in_picture_alt),
              tooltip: 'Mini player',
              onPressed: _minimize,
            ),
            if (Pip.supported) _pipButton(),
            ..._menuButtons(),
          ],
        ],
      ),
    );
  }

  Widget _infoButton() => IconButton(
        icon: const Icon(Icons.info_outline),
        tooltip: 'Playback info',
        onPressed: _showInfo,
      );

  /// Without the system's window the app's own small player takes its place.
  Widget _pipButton() => IconButton(
        icon: Icon(isMobile ? Icons.picture_in_picture_alt : Icons.open_in_new),
        tooltip: Pip.supported
            ? 'Picture in picture over other apps'
            : 'Mini player',
        onPressed: Pip.supported ? _enterPip : _minimize,
      );

  Widget _episodeButton(bool forward, {VisualDensity? density}) {
    final to = forward ? _following : _previous;
    final can = SyncPlay.active ? forward && SyncPlay.hasNext : to != null;
    return IconButton(
      visualDensity: density,
      icon: Icon(forward ? Icons.skip_next_rounded : Icons.skip_previous_rounded),
      tooltip: forward ? 'Next episode' : 'Previous episode',
      onPressed: can ? () => _goTo(to, forward: forward) : null,
    );
  }

  List<Widget> _menuButtons() => [
          _castButton(),
          _waterFramesButton(),
          _qualityButton(),
          _enhanceButton(),
          _audioButton(),
          _subtitleButton(),
      ];

  Widget _audioButton() => Builder(
        builder: (c) => IconButton(
          icon: const Icon(Icons.audiotrack),
          tooltip: 'Audio track',
          onPressed: () => _pickAudio(c),
        ),
      );

  Widget _groupButton() => IconButton(
        icon: const Icon(Icons.groups),
        tooltip: 'Watch together',
        onPressed: _openGroup,
      );

  void _openGroup() {
    final s = _session;
    if (s == null) return;
    showSyncSheet(context,
        itemId: _item?.id ?? '', userName: s.userName, startTicks: _ticks());
  }

  Widget _subtitleButton() => Builder(
        builder: (c) => IconButton(
          icon: const Icon(Icons.subtitles),
          tooltip: 'Subtitles',
          onPressed: () => _pickSubtitle(c),
        ),
      );

  Widget _centerButtons() {
    return Theme(
      data: ThemeData.dark(),
      child: Center(
        child: StreamBuilder<bool>(
        stream: _player.stream.playing,
        initialData: _player.state.playing,
        builder: (context, playing) {
          final isPlaying = playing.data ?? false;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 44,
                icon: const Icon(Icons.fast_rewind_rounded),
                onPressed: () => _seekBy(-_settings.seekStep),
              ),
              const SizedBox(width: 36),
              IconButton.filledTonal(
                iconSize: 56,
                icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: _togglePlay,
              ),
              const SizedBox(width: 36),
              IconButton(
                iconSize: 44,
                icon: const Icon(Icons.fast_forward_rounded),
                onPressed: () => _seekBy(_settings.seekStep),
              ),
            ],
          );
        },
        ),
      ),
    );
  }

  /// Phone layout: seek bar, then the menus (wand included) within thumb reach.
  Widget _touchBar() {
    return Theme(
      data: ThemeData.dark(),
      child: Container(
      color: Colors.black54,
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<Duration>(
              stream: _player.stream.position,
              initialData: _player.state.position,
              builder: (context, pos) {
                final dur = _player.state.duration;
                final maxMs =
                    dur > Duration.zero ? dur.inMilliseconds.toDouble() : 1.0;
                final posMs = (_dragMs ??
                        _skips.value?.to.inMilliseconds.toDouble() ??
                        (pos.data ?? Duration.zero).inMilliseconds.toDouble())
                    .clamp(0.0, maxMs)
                    .toDouble();
                return Row(
                  children: [
                    SizedBox(width: 16 + MediaQuery.paddingOf(context).left),
                    Text(_fmt(Duration(milliseconds: posMs.round()))),
                    Expanded(
                      child: Slider(
                        value: posMs,
                        max: maxMs,
                        onChanged: (x) {
                          _showControls();
                          setState(() => _dragMs = x);
                        },
                        onChangeEnd: (x) async {
                          try {
                            await _userSeek(Duration(milliseconds: x.round()));
                          } catch (_) {}
                          if (mounted) setState(() => _dragMs = null);
                        },
                      ),
                    ),
                    Text(_fmt(dur)),
                    SizedBox(width: 16 + MediaQuery.paddingOf(context).right),
                  ],
                );
              },
            ),
            // Playing on the left, the picture on the right, in one line on
            // the narrowest phone too.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(minWidth: MediaQuery.sizeOf(context).width),
                child: Padding(
                  padding: EdgeInsets.only(
                      left: 8 + MediaQuery.paddingOf(context).left,
                      right: 8 + MediaQuery.paddingOf(context).right),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(children: [
                        if (_hasNeighbours) _episodeButton(false),
                        IconButton(
                          icon: const Icon(Icons.fast_rewind_rounded),
                          tooltip: 'Back ${_settings.seekStep}s',
                          onPressed: () => _seekBy(-_settings.seekStep),
                        ),
                        StreamBuilder<bool>(
                          stream: _player.stream.playing,
                          initialData: _player.state.playing,
                          builder: (context, playing) => IconButton(
                            iconSize: 30,
                            icon: Icon(playing.data!
                                ? Icons.pause
                                : Icons.play_arrow),
                            tooltip: playing.data! ? 'Pause' : 'Play',
                            onPressed: _togglePlay,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.fast_forward_rounded),
                          tooltip: 'Forward ${_settings.seekStep}s',
                          onPressed: () => _seekBy(_settings.seekStep),
                        ),
                        if (_hasNeighbours) _episodeButton(true),
                      ]),
                      Row(children: [
                        _qualityButton(),
                        _subtitleButton(),
                        _pipButton(),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideControls();
    } else {
      _showControls();
    }
  }

  // ---- TV: the title, a thin time bar and small round buttons
  List<_TvButton> _tvButtons() => [
        if (_hasNeighbours && _previous != null && !SyncPlay.active)
          _TvButton(Icons.skip_previous_rounded, 'Previous episode',
              (_) => _goTo(_previous)),
        _TvButton(Icons.replay_rounded, 'From the beginning',
            (_) => _userSeek(Duration.zero)),
        _TvButton(_player.state.playing ? Icons.pause : Icons.play_arrow,
            _player.state.playing ? 'Pause' : 'Play', (_) => _togglePlay(),
            main: true),
        if (SyncPlay.active ? SyncPlay.hasNext : _following != null)
          _TvButton(Icons.skip_next_rounded, 'Next episode',
              (_) => _goTo(_following, forward: true)),
        _TvButton(Icons.subtitles, 'Subtitles', _pickSubtitle),
        _TvButton(Icons.audiotrack, 'Audio', _pickAudio),
        _TvButton(Icons.high_quality_outlined, 'Quality', _pickQuality),
        _TvButton(
            Icons.auto_fix_high, 'Video polish & voice mode', _pickEnhance),
        _TvButton(Icons.groups, 'Watch together', (_) => _openGroup()),
        _TvButton(
            Icons.cast, 'Cast to another device', (_) => _cast()),
        if (Pip.supported)
          _TvButton(Icons.picture_in_picture_alt,
              'Picture in picture over other apps', (_) => _enterPip()),
        _TvButton(Icons.info_outline, 'Playback info', (_) => _showInfo()),
      ];

  Widget _tvControls() {
    final item = _item;
    final episode = item?.type == 'Episode';
    final small = [
      if (episode)
        'S${item!.parentIndexNumber ?? 0} E${item.indexNumber ?? 0}  ·  ${item.name}'
      else if (item?.year != null)
        '${item!.year}',
      if (item?.officialRating != null) item!.officialRating!,
    ].join('  ·  ');
    final accent = Theme.of(context).colorScheme.primary;
    const shade = TextStyle(color: Colors.white70, fontSize: 14);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(48, 70, 48, 26),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xE6000000), Color(0x99000000), Colors.transparent],
            stops: [0, .55, 1],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                episode
                    ? item!.seriesName ?? item.name
                    : item?.name ?? widget.args.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700)),
            if (small.isNotEmpty)
              Text(small,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: shade),
            const SizedBox(height: 10),
            StreamBuilder<Duration>(
              stream: _player.stream.position,
              initialData: _player.state.position,
              builder: (context, pos) {
                final dur = _player.state.duration;
                final at = _skips.value?.to ?? pos.data ?? Duration.zero;
                final part = dur > Duration.zero
                    ? (at.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                    : 0.0;
                return Row(children: [
                  Text(_fmt(at), style: shade),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 16,
                      child: CustomPaint(
                          painter: _TvBar(part.toDouble(), _onBar, accent)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(dur > at ? '-${_fmt(dur - at)}' : _fmt(dur),
                      style: shade),
                ]);
              },
            ),
            const SizedBox(height: 8),
            StreamBuilder<bool>(
              stream: _player.stream.playing,
              builder: (context, _) => Row(children: [
                for (final (i, b) in _tvButtons().indexed)
                  Builder(builder: (c) {
                    _tvSpots[i] = c;
                    final on = i == _tvAt;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: b.label,
                        child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        // Some boxes come with a mouse-like remote.
                        onTap: () {
                          setState(() => _tvAt = i);
                          _tvPress();
                        },
                        child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        height: 38,
                        constraints: const BoxConstraints(minWidth: 38),
                        padding: EdgeInsets.symmetric(horizontal: on ? 14 : 8),
                        decoration: BoxDecoration(
                          color: on ? Colors.white : Colors.white12,
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(b.icon,
                              size: 22, color: on ? Colors.black : Colors.white),
                          if (on) ...[
                            const SizedBox(width: 6),
                            Text(b.label,
                                style: const TextStyle(
                                    color: Colors.black,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ]),
                      ))),
                    );
                  }),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final narrow = MediaQuery.sizeOf(context).width < 640;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 28, 12, 8),
      child: StreamBuilder<bool>(
        stream: _player.stream.playing,
        initialData: _player.state.playing,
        builder: (context, playing) {
          return StreamBuilder<Duration>(
            stream: _player.stream.position,
            initialData: _player.state.position,
            builder: (context, pos) {
              final dur = _player.state.duration;
              final total = dur.inMilliseconds.toDouble();
              final maxMs = total > 0 ? total : 1.0;
              final posMs = (_dragMs ??
                      _skips.value?.to.inMilliseconds.toDouble() ??
                      (pos.data ?? Duration.zero).inMilliseconds.toDouble())
                  .clamp(0.0, maxMs)
                  .toDouble();
              final isPlaying = playing.data ?? false;
              final compact = narrow ? VisualDensity.compact : null;
              return Row(
                children: [
                  if (_hasNeighbours) _episodeButton(false, density: compact),
                  IconButton(
                    visualDensity: compact,
                    icon: const Icon(Icons.fast_rewind_rounded),
                    tooltip: 'Back ${_settings.seekStep}s',
                    onPressed: () => _seekBy(-_settings.seekStep),
                  ),
                  IconButton(
                    visualDensity: compact,
                    icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                    tooltip: isPlaying ? 'Pause' : 'Play',
                    onPressed: _togglePlay,
                  ),
                  IconButton(
                    visualDensity: compact,
                    icon: const Icon(Icons.fast_forward_rounded),
                    tooltip: 'Forward ${_settings.seekStep}s',
                    onPressed: () => _seekBy(_settings.seekStep),
                  ),
                  if (_hasNeighbours) _episodeButton(true, density: compact),
                  Text(_fmt(Duration(milliseconds: posMs.round()))),
                  Expanded(
                    child: Slider(
                      value: posMs,
                      min: 0,
                      max: maxMs,
                      onChanged:
                          total > 0 ? (x) => setState(() => _dragMs = x) : null,
                      onChangeEnd: (x) async {
                        try {
                          await _userSeek(Duration(milliseconds: x.round()));
                        } catch (_) {}
                        if (mounted) setState(() => _dragMs = null);
                      },
                    ),
                  ),
                  if (!narrow) Text(_fmt(dur)),
                  if (!narrow) const SizedBox(width: 8),
                  IconButton(
                    visualDensity: compact,
                    icon: Icon(_muted || _volume == 0
                        ? Icons.volume_off
                        : Icons.volume_up),
                    tooltip: 'Mute (M)',
                    onPressed: _toggleMute,
                  ),
                  if (!narrow)
                    SizedBox(
                      width: 100,
                      child: Slider(
                        value: _muted ? 0 : _volume,
                        min: 0,
                        max: 100,
                        onChanged: (x) => _setVolume(x),
                      ),
                    ),
                  _groupButton(),
                  IconButton(
                    visualDensity: compact,
                    icon: Icon(
                        _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                    tooltip: 'Fullscreen (F)',
                    onPressed: _toggleFullscreen,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider, (_, __) => _syncPip());
    return ValueListenableBuilder<bool>(
        valueListenable: Pip.active,
        builder: (context, small, _) => small
            ? _pipView()
            : widget.mini
                ? _smallPlayer(PlayerHost.expand)
                : _playerUi(context),
      );
  }

  /// Phones: video only, the system draws the buttons over it.
  Widget _pipView() => isMobile ? _bareVideo(false) : _smallPlayer(Pip.exit);

  Widget _bareVideo(bool pauseInBackground) => Video(
        controller: _video,
        controls: NoVideoControls,
        fill: Colors.black,
        pauseUponEnteringBackgroundMode: pauseInBackground,
      );

  Widget _smallPlayer(VoidCallback onExpand) => PipControls(
        player: _player,
        video: _bareVideo(true),
        seekStep: _settings.seekStep,
        onToggle: _togglePlay,
        onSeek: _seekBy,
        onExpand: onExpand,
        onClose: _close,
      );

  Widget _playerUi(BuildContext context) {
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): _togglePlay,
          if (DeviceIdentity.isTv) ...{
            const SingleActivator(LogicalKeyboardKey.select): () =>
                _onPad(PadButton.a),
            const SingleActivator(LogicalKeyboardKey.mediaRewind): () =>
                _seekBy(-_settings.seekStep),
            const SingleActivator(LogicalKeyboardKey.mediaFastForward): () =>
                _seekBy(_settings.seekStep),
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _sideways(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _sideways(1),
          const SingleActivator(LogicalKeyboardKey.mediaTrackNext): () =>
              _goTo(_following, forward: true),
          const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): () =>
              _goTo(_previous),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
              _upDown(1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _upDown(-1),
          const SingleActivator(LogicalKeyboardKey.keyF): _toggleFullscreen,
          const SingleActivator(LogicalKeyboardKey.keyM): _toggleMute,
          const SingleActivator(LogicalKeyboardKey.escape): _onEscape,
          if (!systemHandlesBackKey)
            const SingleActivator(LogicalKeyboardKey.goBack): _back,
          const SingleActivator(LogicalKeyboardKey.browserBack): _back,
          const SingleActivator(LogicalKeyboardKey.gameButtonB): _back,
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: MouseRegion(
              cursor: _controlsVisible
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.none,
              onHover: (_) => _showControls(),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Video(
                      controller: _video,
                      controls: NoVideoControls,
                      fill: Colors.black,
                    ),
                  ),
                  Positioned.fill(
                    child: isMobile
                        ? TouchLayer(
                            onTap: _toggleControls,
                            onSeek: (direction) =>
                                _seekBy(direction * _settings.seekStep,
                                    controls: false),
                          )
                        : GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _togglePlay,
                      onDoubleTap: _toggleFullscreen,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Positioned.fill(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: Pip.away,
                      builder: (context, away, _) => away
                          ? const ColoredBox(
                              color: Colors.black,
                              child: Center(
                                child: Text('Playing in picture in picture'),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: StreamBuilder<bool>(
                        stream: _player.stream.buffering,
                        initialData: _player.state.buffering,
                        builder: (context, buffering) {
                          final busy =
                              _loadingStream || (buffering.data ?? false);
                          return busy
                              ? const Center(child: CircularProgressIndicator())
                              : const SizedBox.shrink();
                        },
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: AnimatedOpacity(
                      opacity: _controlsVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: IgnorePointer(
                        ignoring: !_controlsVisible,
                        child: ExcludeFocus(
                          child: Listener(
                          onPointerDown: (_) => _touching = true,
                          onPointerUp: (_) => _touching = false,
                          onPointerCancel: (_) => _touching = false,
                          child: DeviceIdentity.isTv ? _tvControls() : Column(
                            children: [
                              SafeArea(
                                  bottom: false,
                                  child: isMobile
                                      ? Theme(
                                          data: ThemeData.dark(),
                                          child: _topBar())
                                      : _topBar()),
                              if (isMobile)
                                Expanded(child: _centerButtons())
                              else
                                const Spacer(),
                              isMobile ? _touchBar() : _bottomBar(),
                            ],
                          )),
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 200),
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom +
                        (_controlsVisible
                            ? (DeviceIdentity.isTv ? 176 : (isMobile ? 112 : 88))
                            : 16),
                    child: StreamBuilder<Duration>(
                      stream: _player.stream.position,
                      builder: (context, pos) {
                        final m = _trackSkip(pos.data ?? Duration.zero);
                        if (m == null) return const SizedBox.shrink();
                        // Faded buttons return while the controls are open.
                        final shown = !_skipFaded || _controlsVisible;
                        return AnimatedOpacity(
                          opacity: shown ? 1 : 0,
                          duration: const Duration(milliseconds: 600),
                          child: IgnorePointer(
                            ignoring: !shown,
                            child: ExcludeFocus(
                              excluding: !shown,
                              child: FilledButton.icon(
                                onPressed: () => _skip(m.end),
                                icon: const Icon(Icons.skip_next),
                                label: Text('Skip ${m.type}'),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Positioned.fill(child: SkipBadge(stack: _skips)),
                  if (_error != null)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black87,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white)),
                            const SizedBox(height: 16),
                            Wrap(spacing: 12, children: [
                              FilledButton(
                                autofocus: true,
                                onPressed: _tryAgain,
                                child: const Text('Try again'),
                              ),
                              OutlinedButton(
                                onPressed: _close,
                                child: const Text('Back'),
                              ),
                            ]),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    );
  }
}

class _TvButton {
  final IconData icon;
  final String label;
  final void Function(BuildContext) run;

  /// Where the cursor starts.
  final bool main;
  const _TvButton(this.icon, this.label, this.run, {this.main = false});
}

class _TvBar extends CustomPainter {
  final double part;
  final bool chosen;
  final Color color;
  const _TvBar(this.part, this.chosen, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final h = chosen ? 6.0 : 4.0, y = size.height / 2;
    void bar(double w, Color c) => canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(0, y - h / 2, w, h), Radius.circular(h / 2)),
        Paint()..color = c);
    bar(size.width, Colors.white30);
    bar(size.width * part, color);
    canvas.drawCircle(Offset(size.width * part, y), chosen ? 8 : 5,
        Paint()..color = chosen ? Colors.white : color);
  }

  @override
  bool shouldRepaint(_TvBar old) =>
      old.part != part || old.chosen != chosen || old.color != color;
}
