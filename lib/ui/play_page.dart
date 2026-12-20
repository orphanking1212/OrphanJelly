import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';

class PlayPage extends ConsumerStatefulWidget {
  final PlayArgs args;
  const PlayPage({super.key, required this.args});

  @override
  ConsumerState<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends ConsumerState<PlayPage> {
  final Player _player = Player();
  late final VideoController _controller = VideoController(_player);
  Timer? _timer;
  Session? _session;
  String _sourceId = '';
  List<SubtitleTrack> _extSubs = [];
  bool _started = false;
  bool _closing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  int _ticks() => _player.state.position.inMicroseconds * 10;

  Future<void> _start() async {
    final s = ref.read(sessionProvider);
    if (s == null) {
      setState(() => _error = 'Not logged in');
      return;
    }
    _session = s;
    final api = ref.read(mediaApiProvider);
    final itemId = widget.args.itemId;

    try {
      final item = await api.item(s, itemId);
      _sourceId = item.mediaSourceId ?? item.id;
      _extSubs = [
        for (final sub in item.externalSubs)
          SubtitleTrack.uri(
            api.subtitleUrl(s, itemId, _sourceId, sub),
            title: sub.title,
            language: sub.language,
          ),
      ];

      _player.stream.error.listen((e) {
        if (mounted) setState(() => _error = e);
      });

      await _player.open(Media(api.videoUrl(s, itemId, _sourceId)));

      if (widget.args.startTicks > 0) {
        try {
          if (_player.state.duration == Duration.zero) {
            await _player.stream.duration
                .firstWhere((d) => d > Duration.zero)
                .timeout(const Duration(seconds: 15));
          }
          await _player
              .seek(Duration(microseconds: widget.args.startTicks ~/ 10));
        } catch (_) {}
      }

      try {
        await api.reportStart(s, itemId, _sourceId, _ticks());
      } catch (_) {}
      _started = true;
      _timer = Timer.periodic(const Duration(seconds: 10), (_) => _progress());
      _player.stream.completed.listen((done) {
        if (done) _close();
      });
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start playback: $e');
    }
  }

  Future<void> _progress() async {
    final s = _session;
    if (s == null || !_started || _closing) return;
    try {
      await ref.read(mediaApiProvider).reportProgress(
            s,
            widget.args.itemId,
            _sourceId,
            _ticks(),
            !_player.state.playing,
          );
    } catch (_) {}
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    final s = _session;
    if (s != null && _started) {
      try {
        await ref
            .read(mediaApiProvider)
            .reportStop(s, widget.args.itemId, _sourceId, _ticks());
      } catch (_) {}
    }
    if (!mounted) return;
    ref.invalidate(resumeProvider);
    ref.invalidate(nextUpProvider);
    ref.invalidate(itemProvider);
    ref.invalidate(episodesProvider);
    context.pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player.dispose();
    super.dispose();
  }

  String _label(String id, String? title, String? language) {
    if (id == 'auto') return 'Auto';
    if (id == 'no') return 'Off';
    final parts = <String>[
      if (title != null && title.isNotEmpty) title,
      if (language != null && language.isNotEmpty) language,
    ];
    return parts.isEmpty ? 'Track $id' : parts.join(' · ');
  }

  Widget _audioMenu() {
    return PopupMenuButton<AudioTrack>(
      icon: const Icon(Icons.audiotrack),
      tooltip: 'Audio track',
      onSelected: (t) => _player.setAudioTrack(t),
      itemBuilder: (context) {
        final cur = _player.state.track.audio;
        return _player.state.tracks.audio
            .map((t) => CheckedPopupMenuItem<AudioTrack>(
                  value: t,
                  checked: t.id == cur.id,
                  child: Text(_label(t.id, t.title, t.language)),
                ))
            .toList();
      },
    );
  }

  Widget _subtitleMenu() {
    return PopupMenuButton<SubtitleTrack>(
      icon: const Icon(Icons.subtitles),
      tooltip: 'Subtitles',
      onSelected: (t) => _player.setSubtitleTrack(t),
      itemBuilder: (context) {
        final cur = _player.state.track.subtitle;
        final all = <SubtitleTrack>[..._player.state.tracks.subtitle, ..._extSubs];
        return all
            .map((t) => CheckedPopupMenuItem<SubtitleTrack>(
                  value: t,
                  checked: t.id == cur.id,
                  child: Text(_label(t.id, t.title, t.language)),
                ))
            .toList();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black87,
          leading: BackButton(onPressed: _close),
          title: Text(widget.args.title, overflow: TextOverflow.ellipsis),
          actions: [_audioMenu(), _subtitleMenu()],
        ),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.white)),
                ),
              )
            : Video(controller: _controller),
      ),
    );
  }
}
