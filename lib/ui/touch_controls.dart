import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

/// Tap shows the controls, double tap seeks, and a vertical swipe changes
/// brightness (left half) or volume (right half).
class TouchLayer extends StatefulWidget {
  final VoidCallback onTap;
  final void Function(int direction) onSeek;
  const TouchLayer({super.key, required this.onTap, required this.onSeek});

  @override
  State<TouchLayer> createState() => _TouchLayerState();
}

class _TouchLayerState extends State<TouchLayer> {
  double _brightness = .5;
  double _volume = .5;
  bool _left = false;
  double _tapX = 0;
  IconData? _icon;
  String _label = '';
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    VolumeController.instance.showSystemUI = false;
    _read();
  }

  Future<void> _read() async {
    try {
      _brightness = await ScreenBrightness.instance.application;
      _volume = await VolumeController.instance.getVolume();
    } catch (_) {}
  }

  @override
  void dispose() {
    _hide?.cancel();
    // Hand brightness back to the phone when leaving the player.
    ScreenBrightness.instance
        .resetApplicationScreenBrightness()
        .catchError((_) {});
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

  void _drag(double change) {
    if (_left) {
      _brightness = (_brightness + change).clamp(0.0, 1.0);
      ScreenBrightness.instance
          .setApplicationScreenBrightness(_brightness)
          .catchError((_) {});
      _show(Icons.brightness_6, '${(_brightness * 100).round()}%');
    } else {
      _volume = (_volume + change).clamp(0.0, 1.0);
      VolumeController.instance.setVolume(_volume).catchError((_) {});
      _show(Icons.volume_up, '${(_volume * 100).round()}%');
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTapDown: (d) => _tapX = d.localPosition.dx,
        onDoubleTap: () {
          final forward = _tapX > size.maxWidth / 2;
          widget.onSeek(forward ? 1 : -1);
          _show(forward ? Icons.fast_forward : Icons.fast_rewind, '');
        },
        onVerticalDragStart: (d) {
          _left = d.localPosition.dx < size.maxWidth / 2;
          _read();
        },
        // Swiping up by the screen's height goes from 0 to 100%.
        onVerticalDragUpdate: (d) => _drag(-d.delta.dy / size.maxHeight),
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
    );
  }
}
