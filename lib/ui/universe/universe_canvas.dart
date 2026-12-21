import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'universe_map_controller.dart';
import 'universe_painter.dart';
import 'universe_sprites.dart';

/// The interactive map surface: renders the painter and translates pointer
/// gestures (drag to pan, wheel/pinch to zoom, tap to descend) into controller
/// calls.
class UniverseMapView extends StatefulWidget {
  final UniverseMapController map;
  final Listenable repaint;
  final ValueChanged<HitTarget?> onTap;
  final VoidCallback onHoverChanged;

  const UniverseMapView({
    super.key,
    required this.map,
    required this.repaint,
    required this.onTap,
    required this.onHoverChanged,
  });

  @override
  State<UniverseMapView> createState() => _UniverseMapViewState();
}

class _UniverseMapViewState extends State<UniverseMapView> {
  Offset _lastFocal = Offset.zero;
  double _lastScale = 1;

  void _hover(Offset local) {
    final map = widget.map;
    final hit = map.hitTest(local);
    final changed = !_sameHit(hit, map.hover);
    if (changed || map.hoverPosition != local) {
      map.hover = hit;
      map.hoverPosition = local;
      widget.onHoverChanged();
    }
  }

  bool _sameHit(HitTarget? a, HitTarget? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return a.kind == b.kind &&
        a.galaxy == b.galaxy &&
        a.system == b.system &&
        a.planet == b.planet;
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      map.setViewport(size);
      return Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            final factor =
                math.exp(-event.scrollDelta.dy * .0016);
            map.zoomAt(event.localPosition, factor);
            _hover(event.localPosition);
          }
        },
        child: MouseRegion(
          cursor: map.hover != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.grab,
          onHover: (e) => _hover(e.localPosition),
          onExit: (_) {
            if (map.hover != null) {
              map.hover = null;
              widget.onHoverChanged();
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              widget.onTap(map.hitTest(details.localPosition));
            },
            onScaleStart: (details) {
              _lastFocal = details.localFocalPoint;
              _lastScale = 1;
              map.hover = null;
            },
            onScaleUpdate: (details) {
              if (details.pointerCount >= 2) {
                final factor = details.scale / _lastScale;
                if (factor.isFinite && factor != 1) {
                  map.zoomAt(details.localFocalPoint, factor);
                }
                _lastScale = details.scale;
                _lastFocal = details.localFocalPoint;
              } else {
                final delta = details.localFocalPoint - _lastFocal;
                if (delta.distanceSquared > 0) {
                  map.panBy(delta);
                }
                _lastFocal = details.localFocalPoint;
              }
            },
            onScaleEnd: (_) {
              _lastFocal = Offset.zero;
              _lastScale = 1;
            },
            child: CustomPaint(
              painter: UniversePainter(map: map, repaint: widget.repaint),
              size: Size.infinite,
            ),
          ),
        ),
      );
    });
  }
}

/// Floating tooltip shown beside the pointer.
class UniverseHoverTip extends StatelessWidget {
  final HitTarget? hit;
  final Offset position;
  final double maxWidth;
  final String? selectedLabel;
  const UniverseHoverTip({
    super.key,
    required this.hit,
    required this.position,
    required this.maxWidth,
    this.selectedLabel,
  });

  @override
  Widget build(BuildContext context) {
    final h = hit;
    if (h == null) return const SizedBox.shrink();
    final String title;
    final String subtitle;
    if (h.kind == 'g') {
      final g = h.galaxy!;
      title = g.universe.name;
      subtitle =
          'Galaxy · ${galaxyStyleLabels[g.style] ?? g.style} · ${g.systems.length} systems';
    } else if (h.kind == 's') {
      final s = h.system!;
      title = s.arc.name;
      subtitle = 'System · ${s.arc.items.length} planets';
    } else {
      final s = h.system!;
      final item = s.arc.items[h.planet];
      title = item.title;
      subtitle = selectedLabel == item.key
          ? 'Click to play'
          : 'Click to select, again to play';
    }
    final left = (position.dx + 14).clamp(8.0, math.max(8.0, maxWidth - 250)).toDouble();
    final top = math.max(8.0, position.dy + 16).toDouble();
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 240),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xF2110A24),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x66B796FF)),
            boxShadow: const [
              BoxShadow(color: Color(0x99000000), blurRadius: 16),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFF5F3FF),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFB8B0D8),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
