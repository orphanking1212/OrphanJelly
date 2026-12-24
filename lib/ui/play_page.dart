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

class PlayPage extends ConsumerStatefulWidget {
  final PlayArgs args;

  /// Shown as the small player while the rest of the app is used.
  final bool mini;
  const PlayPage({super.key, required this.args, this.mini = false});

  @override
  ConsumerState<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends ConsumerState<PlayPage> {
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

  int _bitrate = 0; // 0 = original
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
  bool _muted = false;
  double _volume = 100;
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
    _player = Player();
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
      if (p > Duration.zero) _lastPos = p;
    }));
    _subs.add(_player.stream.completed.listen((done) {
      if (!done || _closing || _switching) return;
      if (DateTime.now().difference(_openedAt) < const Duration(seconds: 3)) {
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
      browserEnhance(await _player.handle, _videoLevel, _voiceMode);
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
    for (final e in audioProps(_voiceMode, downmix: downmix).entries) {
      final ok = await _setProp(e.key, e.value);
      if (!ok && e.key == 'af') await _setProp('af', plainVoice);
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
      _bitrate = isLocal ? settings.localBitrate : settings.remoteBitrate;
      _videoLevel = settings.videoEnhance;
      _voiceMode = settings.voiceMode;
      if (kIsWeb) {
        browserPrepare(await _player.handle);
      } else {
        await _setProp('hwdec', settings.hardwareDecode.platformValue);
      }
      await _applyEnhancement();

      _item = await ref.read(mediaApiProvider).item(s, widget.args.itemId);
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
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start playback: $e');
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

  PlayArgs? _nextQueueArgs() {
    final args = widget.args;
    if (args.queue.isEmpty) return null;
    final nextIndex = args.queueIndex + 1;
    if (nextIndex >= args.queue.length) return null;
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

    Future<bool> leavePlayer() async {
      if (!mounted || _closing) return false;
      _closing = true;
      _progressTimer?.cancel();
      _hideTimer?.cancel();
      await _reportStopQuiet();
      if (!mounted) return false;
      _handOver();
      ref.invalidate(resumeProvider);
      ref.invalidate(nextUpProvider);
      ref.invalidate(itemProvider);
      ref.invalidate(episodesProvider);
      return true;
    }

    // An explicit queue (Universe Map in-universe playback) fully owns what
    // plays next; when it is exhausted the player closes rather than falling
    // back to series autoplay.
    if (widget.args.queue.isNotEmpty && _session != null) {
      final queued = _nextQueueArgs();
      if (queued == null) {
        if (mounted) await _close();
        return;
      }
      if (await leavePlayer()) {
        PlayerHost.replace(queued);
      }
      return;
    }

    if (_settings.autoplayNext &&
        item != null &&
        item.type == 'Episode' &&
        _session != null) {
      try {
        final next =
            await ref.read(mediaApiProvider).nextEpisode(_session!, item);
        if (next != null && await leavePlayer()) {
          final series = next.seriesName ?? '';
          final title = series.isNotEmpty
              ? '$series · S${next.parentIndexNumber ?? 0}'
                  'E${next.indexNumber ?? 0} · ${next.name}'
              : next.name;
          PlayerHost.replace(
            PlayArgs(itemId: next.id, title: title, startTicks: 0),
          );
          return;
        }
      } catch (e) {
        debugPrint('[JL] autoplay next episode failed: $e');
      }
    }
    if (mounted) await _close();
  }

  Future<void> _seekWhenReady(Duration to) async {
    try {
      if (_player.state.duration == Duration.zero) {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(const Duration(seconds: 15));
      }
      await _player.seek(to);
    } catch (_) {}
  }

  /// Asks the server how to play, loads the stream, resumes at [resumeAt].
  Future<void> _open(Duration resumeAt) async {
    final s = _session!;
    final item = _item!;
    final api = ref.read(mediaApiProvider);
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
        maxBitrate: _bitrate == 0 ? 200000000 : _bitrate,
        allowDirect: !_forceTranscode,
        mediaSourceId: item.mediaSourceId,
        audioIndex: _audioIndex,
        subtitleIndex: _subIndex,
      );
      _decision = d;
      _errorHandled = false;
      _lastPos = resumeAt;
      _mpvAudio = null;
      _mpvSub = null;
      _initialTrackApplied = false;
      _openedAt = DateTime.now();

      await _player.open(Media(d.url), play: true);
      try {
        await _player.setVolume(_muted ? 0 : _volume);
      } catch (_) {}
      await _applyPreferredAudio(_player.state.tracks.audio);
      if (resumeAt > Duration.zero) await _seekWhenReady(resumeAt);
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
      if (_voiceMode > 0) unawaited(_applyVoice());
    } finally {
      _switching = false;
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  Future<void> _reportStopQuiet() async {
    final s = _session;
    final d = _decision;
    final item = _item;
    if (s == null || d == null || item == null || !_started) return;
    try {
      await ref.read(mediaApiProvider).reportStop(s, item.id, d, _ticks());
    } catch (_) {}
  }

  /// Re-requests the stream (new quality / audio / subtitle), keeps position.
  Future<void> _reload() async {
    if (_closing || _switching) return;
    final pos = _lastPos;
    await _reportStopQuiet();
    if (!mounted || _closing) return;
    try {
      await _open(pos);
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
    if (d != null && !d.transcoding && !_forceTranscode) {
      // Direct play failed: let the server transcode instead.
      _forceTranscode = true;
      if (_bitrate == 0) _bitrate = 40000000;
      _reload();
      return;
    }
    _failUnlessPlaying(e);
  }

  Future<void> _progress() async {
    final s = _session;
    final d = _decision;
    final item = _item;
    if (s == null || d == null || item == null || !_started || _closing) return;
    if (_switching) return;
    try {
      await ref.read(mediaApiProvider).reportProgress(
            s,
            item.id,
            d,
            _ticks(),
            Pip.away.value ? Pip.awayPaused : !_player.state.playing,
          );
    } catch (_) {}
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
    app.invalidate(resumeProvider);
    app.invalidate(nextUpProvider);
    app.invalidate(itemProvider);
    app.invalidate(episodesProvider);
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
          maxBitrate: _bitrate == 0 ? 40000000 : _bitrate,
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
    // Closed from outside, e.g. by logging out: still tell the server.
    final s = _session, d = _decision, item = _item;
    if (!_closing && _started && s != null && d != null && item != null) {
      _closing = true;
      _api.reportStop(s, item.id, d, _ticks()).catchError((_) {});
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
        if (_skips.pending) {
          _skips.commit();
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
        _seekBy(-_settings.seekStep);
      case PadButton.right:
        _seekBy(_settings.seekStep);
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
        await _reportStopQuiet();
        _handOver();
    }
  }

  Future<void> _userSeek(Duration to) async {
    if (_skips.pending) _skips.clear();
    if (SyncPlay.active) {
      await SyncPlay.seek(to.inMicroseconds * 10);
    } else {
      await _player.seek(to);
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

  /// Up and Down on a TV remote: the time bar and back. The TV has its own
  /// volume buttons.
  void _upDown(int direction) {
    if (!DeviceIdentity.isTv) {
      _setVolume(_volume + 5 * direction);
      return;
    }
    if (direction < 0 && _skips.pending) _skips.clear();
    setState(() => _onBar = direction > 0);
    _showControls();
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
    _hideTimer = Timer(Duration(seconds: isMobile ? 5 : 3), () {
      if (mounted && _player.state.playing) {
        setState(() {
          _controlsVisible = false;
          _onBar = false;
        });
      }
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
    return _bitrate > 0
        ? 'Transcoding · ${_bitrate ~/ 1000000} Mbps'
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
        _reload();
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
        _reload();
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

  Widget _enhanceButton() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.auto_fix_high),
      tooltip: 'Video polish & voice mode',
      onSelected: (v) {
        final level = int.parse(v.substring(1));
        if (v.startsWith('v')) {
          if (level == _videoLevel) return;
          _videoLevel = level;
        } else {
          if (level == _voiceMode) return;
          _voiceMode = level;
        }
        setState(() {});
        _applyEnhancement();
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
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
      ],
    );
  }

  Widget _castButton() => IconButton(
        icon: const Icon(Icons.cast),
        tooltip: 'Cast to another device',
        onPressed: () async {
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
        },
      );

  /// Moves what plays here onto a frame in Minecraft, at the same place.
  Widget _waterFramesButton() => WaterFramesButton(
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

  Widget _qualityButton() {
    return PopupMenuButton<int>(
      icon: Text(_decision == null ? '…' : (_transcoding ? 'TC' : 'DP'),
          style: const TextStyle(fontWeight: FontWeight.bold)),
      tooltip: 'Quality (DP = direct play, TC = transcoding)',
      onSelected: (v) {
        _bitrate = v;
        _forceTranscode = false;
        _reload();
      },
      itemBuilder: (context) => [
        for (final o in kBitrateOptions)
          CheckedPopupMenuItem<int>(
            value: o.$1,
            checked: o.$1 == _bitrate,
            child: Text(o.$2),
          ),
      ],
    );
  }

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
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Playback info'),
        content: StreamBuilder<List<(String, String)>>(
          stream: Stream.periodic(const Duration(seconds: 1))
              .asyncMap((_) => _infoRows()),
          builder: (context, snap) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
        ),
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
          Expanded(
            child: Text(
              widget.args.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'Playback info',
            onPressed: _showInfo,
          ),
          if (!kIsWeb) IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Download',
            onPressed: _download,
          ),
          IconButton(
            icon: const Icon(Icons.picture_in_picture_alt),
            tooltip: 'Mini player',
            onPressed: _minimize,
          ),
          if (Pip.supported)
            IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: 'Picture in picture over other apps',
              onPressed: _enterPip,
            ),
          if (isMobile) ...[
            _qualityButton(),
            _enhanceButton(),
            _audioButton(),
          ] else ..._menuButtons(),
        ],
      ),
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
        onPressed: () {
          final s = _session;
          if (s == null) return;
          showSyncSheet(context,
              itemId: _item?.id ?? '',
              userName: s.userName,
              startTicks: _ticks());
        },
      );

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
                    const SizedBox(width: 16),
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
                    const SizedBox(width: 16),
                  ],
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [_castButton(), _waterFramesButton(), _subtitleButton(), _groupButton(), const SizedBox(width: 8)],
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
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
              _seekBy(-_settings.seekStep),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _seekBy(_settings.seekStep),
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
                          child: Column(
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
                          ),
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 200),
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom +
                        (_controlsVisible ? (isMobile ? 108 : 88) : 16),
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
                            FilledButton(
                              onPressed: _close,
                              child: const Text('Back'),
                            ),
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
