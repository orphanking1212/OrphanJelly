import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'device_levels.dart';

/// Tap shows the controls, double tap seeks and further taps add to it, and a vertical swipe changes
/// brightness (left half) or volume (right half).
class TouchLayer extends StatefulWidget {
  final VoidCallback onTap;
  final void Function(int direction) onSeek;
  const TouchLayer({super.key, required this.onTap, required this.onSeek});

  @override
  State<TouchLayer> createState() => _TouchLayerState();
}

class _TouchLayerState extends State<TouchLayer> {
  /// How far a finger moves before anything changes.
  static const _hold = 28.0;

  /// A finger this fast, in pixels a millisecond, is leaving the app.
  static const _flick = 2.2;

  double _level = .5;
  bool _left = false;
  double _tapX = 0;
  IconData? _icon;
  String _label = '';
  Timer? _hide, _more;

  final Set<int> _fingers = {};
  Offset? _from;
  Duration? _since;
  bool _ignored = false, _engaged = false, _known = false;
  double _early = 0;

  /// Just after a double tap every single tap counts as one more skip.
  bool _skipping = false;

  @override
  void initState() {
    super.initState();
    DeviceLevels.start();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _more?.cancel();
    super.dispose();
  }

  void _show(IconData icon, String label) {
    _hide?.cancel();
    setState(() {
      _icon = icon;
      _label = label;
    });
    _hide = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _icon = null);
    });
  }

  void _skip(double x, double width) {
    widget.onSeek(x > width / 2 ? 1 : -1);
    _more?.cancel();
    _more = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _skipping = false);
    });
    if (!_skipping) setState(() => _skipping = true);
  }

  /// The edges belong to the system: leaving the app, notifications and Back
  /// all start there.
  bool _atEdge(Offset at, Size size) {
    final system = MediaQuery.systemGestureInsetsOf(context);
    final bars = MediaQuery.viewPaddingOf(context);
    double edge(double a, double b, double least) => max(max(a, b), least);
    return at.dy < edge(system.top, bars.top, size.height * .12) ||
        at.dy > size.height - edge(system.bottom, bars.bottom, size.height * .16) ||
        at.dx < edge(system.left, bars.left, 36) ||
        at.dx > size.width - edge(system.right, bars.right, 36);
  }

  void _dragStart(DragStartDetails d, Size size) {
    _from = d.localPosition;
    _since = d.sourceTimeStamp;
    _engaged = false;
    _early = 0;
    _ignored = _fingers.length > 1 || _atEdge(d.localPosition, size);
    if (_ignored) return;
    _left = d.localPosition.dx < size.width / 2;
    // Start from what the phone really has now, not from an old guess.
    _known = false;
    final mine = _from;
    (_left ? DeviceLevels.brightness() : DeviceLevels.volume()).then((v) {
      if (!mounted || _from != mine) return;
      _level = v;
      _known = true;
    });
  }

  void _dragUpdate(DragUpdateDetails d, Size size) {
    final from = _from;
    if (_ignored || from == null) return;
    if (_fingers.length > 1) {
      _ignored = true;
      return;
    }
    if (!_engaged) {
      final way = d.localPosition - from;
      if (way.dy.abs() < _hold) return;
      final ms = _since == null || d.sourceTimeStamp == null
          ? null
          : (d.sourceTimeStamp! - _since!).inMicroseconds / 1000;
      // Slanted or thrown: not somebody setting a level.
      if (way.dx.abs() > way.dy.abs() * .6 ||
          (ms != null && ms > 0 && way.dy.abs() / ms > _flick)) {
        _ignored = true;
        return;
      }
      _engaged = true;
      return;
    }
    // Swiping up by the screen's height goes from 0 to 100%.
    _early += -d.delta.dy / size.height;
    if (!_known) return;
    _change(_early);
    _early = 0;
  }

  void _dragEnd() {
    _from = null;
    _ignored = false;
  }

  void _change(double by) {
    if (_left) {
      // A little below nothing gives the brightness back to the phone.
      _level = (_level + by).clamp(-.15, 1.0);
      if (_level <= -.1) {
        DeviceLevels.freeBrightness();
        _show(Icons.brightness_auto, 'Auto');
        return;
      }
      final v = max(0.0, _level);
      DeviceLevels.setBrightness(v);
      _show(Icons.brightness_6, '${(v * 100).round()}%');
    } else {
      _level = (_level + by).clamp(0.0, 1.0);
      DeviceLevels.setVolume(_level);
      _show(_level == 0 ? Icons.volume_off : Icons.volume_up,
          '${(_level * 100).round()}%');
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Listener(
        onPointerDown: (e) => _fingers.add(e.pointer),
        onPointerUp: (e) => _fingers.remove(e.pointer),
        onPointerCancel: (e) => _fingers.remove(e.pointer),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skipping ? null : widget.onTap,
          onTapUp: _skipping
              ? (d) => _skip(d.localPosition.dx, box.maxWidth)
              : null,
          onDoubleTapDown:
              _skipping ? null : (d) => _tapX = d.localPosition.dx,
          onDoubleTap: _skipping ? null : () => _skip(_tapX, box.maxWidth),
          onVerticalDragStart: (d) => _dragStart(d, box.biggest),
          onVerticalDragUpdate: (d) => _dragUpdate(d, box.biggest),
          onVerticalDragEnd: (_) => _dragEnd(),
          onVerticalDragCancel: _dragEnd,
          child: Center(
            child: _icon == null
                ? null
                : Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_icon, size: 36, color: Colors.white),
                        if (_label.isNotEmpty)
                          Text(_label,
                              style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
