import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

/// Controls drawn over a small video: expand, close, back, play, forward and
/// progress. They show on hover or tap and fade while the video plays.
class PipControls extends StatefulWidget {
  final Player player;
  final Widget video;
  final int seekStep;
  final VoidCallback onToggle;
  final void Function(int seconds) onSeek;
  final VoidCallback onExpand;
  final VoidCallback onClose;
  const PipControls({
    super.key,
    required this.player,
    required this.video,
    required this.seekStep,
    required this.onToggle,
    required this.onSeek,
    required this.onExpand,
    required this.onClose,
  });

  @override
  State<PipControls> createState() => _PipControlsState();
}

class _PipControlsState extends State<PipControls> {
  bool _shown = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _wait() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _shown = false);
    });
  }

  void _show() {
    if (!_shown) setState(() => _shown = true);
    _wait();
  }

  Widget _button(IconData icon, String label, VoidCallback onPressed,
          {double size = 22}) =>
      IconButton(
        icon: Icon(icon, size: size, color: Colors.white),
        tooltip: label,
        visualDensity: VisualDensity.compact,
        onPressed: () {
          _show();
          onPressed();
        },
      );

  @override
  Widget build(BuildContext context) => MouseRegion(
        onHover: (_) => _show(),
        onExit: (_) {
          _hide?.cancel();
          setState(() => _shown = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _shown ? setState(() => _shown = false) : _show(),
          onDoubleTap: widget.onExpand,
          child: StreamBuilder<bool>(
            stream: widget.player.stream.playing,
            initialData: widget.player.state.playing,
            builder: (context, snap) {
              final playing = snap.data ?? false;
              final shown = _shown || !playing;
              return Stack(
                fit: StackFit.expand,
                children: [
                  widget.video,
                  AnimatedOpacity(
                    opacity: shown ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: IgnorePointer(
                      ignoring: !shown,
                      child: ColoredBox(
                        color: Colors.black45,
                        child: Stack(children: [
                          Align(
                            alignment: Alignment.topLeft,
                            child: _button(Icons.open_in_full,
                                'Back to full player', widget.onExpand,
                                size: 18),
                          ),
                          Align(
                            alignment: Alignment.topRight,
                            child: _button(Icons.close, 'Close', widget.onClose,
                                size: 20),
                          ),
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _button(
                                    Icons.fast_rewind_rounded,
                                    'Back ${widget.seekStep}s',
                                    () => widget.onSeek(-widget.seekStep)),
                                _button(
                                    playing ? Icons.pause : Icons.play_arrow,
                                    playing ? 'Pause' : 'Play',
                                    widget.onToggle,
                                    size: 34),
                                _button(
                                    Icons.fast_forward_rounded,
                                    'Forward ${widget.seekStep}s',
                                    () => widget.onSeek(widget.seekStep)),
                              ],
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: StreamBuilder<Duration>(
                      stream: widget.player.stream.position,
                      initialData: widget.player.state.position,
                      builder: (context, pos) {
                        final total =
                            widget.player.state.duration.inMilliseconds;
                        return LinearProgressIndicator(
                          minHeight: 3,
                          backgroundColor: Colors.white24,
                          value: total <= 0
                              ? 0
                              : ((pos.data?.inMilliseconds ?? 0) / total)
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
}
