import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../core/platform.dart';
import '../core/providers/settings_provider.dart';
import '../core/skip_stack.dart';
import '../core/downloads.dart';
import 'fullscreen.dart';
import 'gamepad.dart';
import 'skip_badge.dart';
import 'touch_controls.dart';
import 'widgets.dart';

/// Plays a downloaded file. Needs no server or network.
class LocalPlayer extends StatefulWidget {
  final String path;
  final Download download;
  const LocalPlayer({super.key, required this.path, required this.download});

  @override
  State<LocalPlayer> createState() => _LocalPlayerState();
}

class _LocalPlayerState extends State<LocalPlayer> {
  static const _step = 10;
  final _player = Player();
  late final _video = VideoController(_player);
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _save, _hide;
  bool _shown = true;
  bool _fullscreen = false;
  double? _drag;
  late final _skips = SkipStack(
    position: () => _player.state.position,
    length: () => _player.state.duration,
    seek: _player.seek,
  )..addListener(() {
      if (mounted) setState(() {});
    });
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
    _subs.add(_player.stream.position.listen((p) {
      if (p > Duration.zero) _last = p;
    }));
    _subs.add(_player.stream.completed.listen((done) {
      if (done && _last > Duration.zero) _show();
    }));
    _save = Timer.periodic(const Duration(seconds: 10), (_) => _remember());
    if (isMobile) _setFullscreen(true);
    _start();
    _show();
  }

  Future<void> _start() async {
    final settings = ProviderScope.containerOf(context, listen: false)
        .read(settingsProvider)
        .value;
    if (settings?.evenVolume ?? true) {
      try {
        await (_player.platform as dynamic)
            .setProperty('af', audioProps(0, even: true)['af']!);
      } catch (_) {}
    }
    if (!mounted) return;
    await _player.open(Media(widget.path));
    final at = Duration(milliseconds: widget.download.positionMs);
    if (at < const Duration(seconds: 5)) return;
    try {
      if (_player.state.duration == Duration.zero) {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(const Duration(seconds: 15));
      }
      await _player.seek(at);
    } catch (_) {}
  }

  /// Watched to the end counts as finished: start over next time.
  void _remember() {
    final total = _player.state.duration;
    if (total == Duration.zero || _last == Duration.zero) return;
    final finished = _last > total * .95;
    Downloads.setPosition(
            widget.download.id, finished ? Duration.zero : _last)
        .catchError((_) {});
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    _save?.cancel();
    _hide?.cancel();
    _skips.dispose();
    _remember();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    if (_fullscreen) setFullscreen(false);
    super.dispose();
  }

  void _setFullscreen(bool on) {
    _fullscreen = on;
    setFullscreen(on);
    if (mounted) setState(() {});
  }

  void _show() {
    _hide?.cancel();
    if (!_shown && mounted) setState(() => _shown = true);
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _player.state.playing) setState(() => _shown = false);
    });
  }

  void _toggle() {
    _player.playOrPause();
    _show();
  }

  void _seek(int seconds) {
    _skips.add(seconds);
    _show();
  }

  void _escape() => _fullscreen && !isMobile
      ? _setFullscreen(false)
      : Navigator.of(context).maybePop();

  bool _onPad(PadButton b) {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    switch (b) {
      case PadButton.a:
        _toggle();
      case PadButton.b:
        _escape();
      case PadButton.left:
        _seek(-_step);
      case PadButton.right:
        _seek(_step);
      case PadButton.start:
        _setFullscreen(!_fullscreen);
      case PadButton.x:
        _pickAudio();
      case PadButton.y:
        _pickSubtitle();
      default:
        _show();
    }
    return true;
  }

  String _label(String? title, String? language, String id) {
    final parts = [title, language].nonNulls.where((x) => x.isNotEmpty);
    return parts.isEmpty ? 'Track $id' : parts.join(' · ');
  }

  Future<T?> _choose<T>(String title, List<(T, String, bool)> options) =>
      showModalBottomSheet<T>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                  title: Text(title,
                      style: Theme.of(c).textTheme.titleLarge)),
              for (final o in options)
                ListTile(
                  autofocus: o.$3,
                  leading: Icon(o.$3 ? Icons.check : null),
                  title: Text(o.$2),
                  onTap: () => Navigator.pop(c, o.$1),
                ),
            ],
          ),
        ),
      );

  bool _real(String id) => id != 'auto' && id != 'no';

  Future<void> _pickAudio() async {
    final now = _player.state.track.audio.id;
    final pick = await _choose('Audio', [
      for (final t in _player.state.tracks.audio)
        if (_real(t.id)) (t, _label(t.title, t.language, t.id), t.id == now),
    ]);
    if (pick != null) await _player.setAudioTrack(pick);
  }

  Future<void> _pickSubtitle() async {
    final now = _player.state.track.subtitle.id;
    final files = [
      for (final s in widget.download.subtitles)
        (await Downloads.subtitle(s.$1), s.$2),
    ];
    if (!mounted) return;
    final pick = await _choose('Subtitles', [
      (SubtitleTrack.no(), 'Off', now == 'no'),
      for (final t in _player.state.tracks.subtitle)
        if (_real(t.id)) (t, _label(t.title, t.language, t.id), t.id == now),
      for (final (File f, String label) in files)
        (
          SubtitleTrack.uri(f.uri.toString(), title: label),
          label,
          now == f.uri.toString()
        ),
    ]);
    if (pick != null) await _player.setSubtitleTrack(pick);
  }

  Widget _icon(IconData icon, String label, VoidCallback onPressed,
          {double size = 26}) =>
      IconButton(
        icon: Icon(icon, size: size),
        tooltip: label,
        onPressed: () {
          _show();
          onPressed();
        },
      );

  Widget _controls() => Column(
        children: [
          Container(
            color: Colors.black54,
            child: SafeArea(
              bottom: false,
              child: Row(children: [
                _icon(Icons.arrow_back, 'Back',
                    () => Navigator.of(context).maybePop()),
                Expanded(
                  child: Text(widget.download.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                _icon(Icons.audiotrack, 'Audio track', _pickAudio),
                _icon(Icons.subtitles, 'Subtitles', _pickSubtitle),
              ]),
            ),
          ),
          const Spacer(),
          Container(
            color: Colors.black54,
            child: SafeArea(
              top: false,
              child: StreamBuilder<Duration>(
                stream: _player.stream.position,
                initialData: _player.state.position,
                builder: (context, snap) {
                  final total = _player.state.duration;
                  final max = total > Duration.zero
                      ? total.inMilliseconds.toDouble()
                      : 1.0;
                  final now = (_drag ??
                          (_skips.value?.to ?? snap.data!)
                              .inMilliseconds
                              .toDouble())
                      .clamp(0.0, max)
                      .toDouble();
                  return Row(children: [
                    _icon(Icons.fast_rewind_rounded, 'Back ${_step}s',
                        () => _seek(-_step)),
                    StreamBuilder<bool>(
                      stream: _player.stream.playing,
                      initialData: _player.state.playing,
                      builder: (context, playing) => _icon(
                          playing.data! ? Icons.pause : Icons.play_arrow,
                          playing.data! ? 'Pause' : 'Play',
                          _toggle,
                          size: 32),
                    ),
                    _icon(Icons.fast_forward_rounded, 'Forward ${_step}s',
                        () => _seek(_step)),
                    Text(formatTicks(now.round() * 10000)),
                    Expanded(
                      child: Slider(
                        value: now,
                        max: max,
                        onChanged: (x) {
                          _show();
                          setState(() => _drag = x);
                        },
                        onChangeEnd: (x) async {
                          _skips.clear();
                          await _player.seek(Duration(milliseconds: x.round()));
                          if (mounted) setState(() => _drag = null);
                        },
                      ),
                    ),
                    Text(formatTicks(total.inMilliseconds * 10000)),
                    _icon(
                        _fullscreen
                            ? Icons.fullscreen_exit
                            : Icons.fullscreen,
                        'Fullscreen',
                        () => _setFullscreen(!_fullscreen)),
                  ]);
                },
              ),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): _toggle,
          const SingleActivator(LogicalKeyboardKey.select): _toggle,
          const SingleActivator(LogicalKeyboardKey.enter): _toggle,
          const SingleActivator(LogicalKeyboardKey.mediaPlayPause): _toggle,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _seek(-_step),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _seek(_step),
          const SingleActivator(LogicalKeyboardKey.arrowUp): _pickSubtitle,
          const SingleActivator(LogicalKeyboardKey.arrowDown): _pickAudio,
          const SingleActivator(LogicalKeyboardKey.keyF): () =>
              _setFullscreen(!_fullscreen),
          const SingleActivator(LogicalKeyboardKey.escape): _escape,
        },
        child: Focus(
          autofocus: true,
          child: Theme(
            data: ThemeData.dark(),
            child: Scaffold(
              backgroundColor: Colors.black,
              body: MouseRegion(
                onHover: (_) => _show(),
                child: Stack(fit: StackFit.expand, children: [
                  Video(controller: _video, controls: NoVideoControls),
                  if (isMobile)
                    TouchLayer(
                      onTap: () =>
                          _shown ? setState(() => _shown = false) : _show(),
                      onSeek: (direction) => _skips.add(direction * _step),
                    )
                  else
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          _shown ? setState(() => _shown = false) : _show(),
                      onDoubleTap: () => _setFullscreen(!_fullscreen),
                    ),
                  AnimatedOpacity(
                    opacity: _shown ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !_shown,
                      child: ExcludeFocus(child: _controls()),
                    ),
                  ),
                  SkipBadge(stack: _skips),
                ]),
              ),
            ),
          ),
        ),
      );
}
