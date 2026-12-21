import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'app_theme.dart';
import 'orphan_widgets.dart';

/// Paints the backdrop that belongs to the active personal/server theme.
class AppBackdrop extends StatelessWidget {
  final AppThemeTokens tokens;
  final bool reduceMotion;

  const AppBackdrop({
    super.key,
    required this.tokens,
    this.reduceMotion = false,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: switch (tokens.backdrop) {
        AppBackdropKind.galaxy => GalaxyBackdrop(reduceMotion: reduceMotion),
        AppBackdropKind.sakura =>
          _SakuraBackdrop(tokens: tokens, reduceMotion: reduceMotion),
        AppBackdropKind.mockflix => _MockflixBackdrop(tokens: tokens),
        AppBackdropKind.system => _SystemBackdrop(tokens: tokens),
      },
    );
  }
}

class _SystemBackdrop extends StatelessWidget {
  final AppThemeTokens tokens;
  const _SystemBackdrop({required this.tokens});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.85, -0.9),
              radius: 1.25,
              colors: [
                scheme.primary.withValues(
                  alpha: tokens.isLight ? 0.11 : 0.18,
                ),
                scheme.primary.withValues(alpha: 0),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.9, 0.95),
              radius: 1.2,
              colors: [
                scheme.secondary.withValues(
                  alpha: tokens.isLight ? 0.08 : 0.12,
                ),
                scheme.secondary.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MockflixBackdrop extends StatelessWidget {
  final AppThemeTokens tokens;
  const _MockflixBackdrop({required this.tokens});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF1B0608),
                tokens.background,
                tokens.background,
              ],
              stops: const [0, 0.42, 1],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.7, -1.0),
              radius: 0.9,
              colors: [
                const Color(0xFFE50914).withValues(alpha: 0.22),
                const Color(0xFFE50914).withValues(alpha: 0),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.28),
                Colors.black.withValues(alpha: 0),
                Colors.black.withValues(alpha: 0.35),
              ],
              stops: const [0, 0.35, 1],
            ),
          ),
        ),
      ],
    );
  }
}

class _Petal {
  final double x, y, size, speed, sway, phase, opacity;

  const _Petal(
    this.x,
    this.y,
    this.size,
    this.speed,
    this.sway,
    this.phase,
    this.opacity,
  );
}

const _sakuraPetals = <_Petal>[
  _Petal(0.07, 0.08, 1.0, 0.55, 0.9, 0.3, 0.55),
  _Petal(0.19, 0.55, 0.7, 0.42, 1.3, 1.8, 0.42),
  _Petal(0.31, 0.22, 1.2, 0.62, 0.8, 2.7, 0.48),
  _Petal(0.43, 0.78, 0.8, 0.38, 1.1, 0.9, 0.38),
  _Petal(0.53, 0.12, 0.65, 0.5, 1.5, 3.6, 0.45),
  _Petal(0.62, 0.47, 1.1, 0.57, 0.7, 4.4, 0.5),
  _Petal(0.71, 0.86, 0.75, 0.44, 1.2, 5.1, 0.36),
  _Petal(0.82, 0.28, 1.05, 0.6, 1.0, 5.9, 0.46),
  _Petal(0.93, 0.64, 0.8, 0.48, 1.4, 0.1, 0.4),
  _Petal(0.12, 0.92, 0.6, 0.36, 1.1, 2.1, 0.34),
  _Petal(0.26, 0.34, 0.55, 0.5, 1.6, 3.0, 0.3),
  _Petal(0.48, 0.62, 0.95, 0.53, 0.9, 4.0, 0.4),
  _Petal(0.68, 0.05, 0.55, 0.46, 1.3, 4.8, 0.34),
  _Petal(0.88, 0.48, 0.65, 0.4, 1.2, 5.5, 0.32),
  _Petal(0.38, 0.92, 0.7, 0.35, 1.5, 1.2, 0.3),
  _Petal(0.58, 0.74, 0.5, 0.43, 1.0, 2.4, 0.32),
  _Petal(0.77, 0.18, 0.55, 0.52, 1.4, 3.3, 0.3),
  _Petal(0.04, 0.44, 0.5, 0.39, 1.1, 4.2, 0.28),
];

class _SakuraBackdrop extends StatefulWidget {
  final AppThemeTokens tokens;
  final bool reduceMotion;

  const _SakuraBackdrop({required this.tokens, required this.reduceMotion});

  @override
  State<_SakuraBackdrop> createState() => _SakuraBackdropState();
}

class _SakuraBackdropState extends State<_SakuraBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 90),
  );
  bool _still = false;

  void _syncMotion() {
    _still = widget.reduceMotion ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (_still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _SakuraBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reduceMotion != widget.reduceMotion) _syncMotion();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFF0F6),
                Color(0xFFFFF7F1),
                Color(0xFFFFEAF2),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.8, -0.9),
              radius: 1.1,
              colors: [
                const Color(0xFFFFC1D9).withValues(alpha: 0.38),
                const Color(0xFFFFC1D9).withValues(alpha: 0),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.9, 0.9),
              radius: 1.0,
              colors: [
                const Color(0xFFF8BBD0).withValues(alpha: 0.3),
                const Color(0xFFF8BBD0).withValues(alpha: 0),
              ],
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _SakuraPainter(_c, _still),
          ),
        ),
      ],
    );
  }
}

class _SakuraPainter extends CustomPainter {
  final AnimationController c;
  final bool still;

  _SakuraPainter(this.c, this.still) : super(repaint: c);

  @override
  void paint(Canvas canvas, Size size) {
    final progress = still ? 0.0 : c.value;
    final minSide = math.min(size.width, size.height);
    if (minSide <= 0) return;

    // A few quiet twigs with blossoms framing the top corners.
    _drawBlossomCluster(
      canvas,
      Offset(size.width * 0.94, size.height * 0.06),
      minSide * 0.08,
      const Color(0xFFF48FB1),
    );
    _drawBlossomCluster(
      canvas,
      Offset(size.width * 0.03, size.height * 0.9),
      minSide * 0.06,
      const Color(0xFFFFB7CE),
    );

    for (final petal in _sakuraPetals) {
      final y = ((petal.y + progress * petal.speed) % 1.16) - 0.08;
      final x = petal.x +
          math.sin((progress * math.pi * 2 * petal.sway) + petal.phase) * 0.035;
      final offset = Offset(x * size.width, y * size.height);
      final angle = petal.phase +
          progress * math.pi * 2 * petal.speed * 1.6 +
          math.sin(progress * math.pi * 2 + petal.phase) * 0.35;
      final w = minSide * 0.007 * petal.size;
      final h = minSide * 0.015 * petal.size;

      canvas.save();
      canvas.translate(offset.dx, offset.dy);
      canvas.rotate(angle);
      final paint = Paint()
        ..color = const Color(0xFFFF8FB5).withValues(alpha: petal.opacity);
      final path = Path()
        ..moveTo(0, -h)
        ..quadraticBezierTo(w, -h * 0.25, 0, h)
        ..quadraticBezierTo(-w, -h * 0.25, 0, -h)
        ..close();
      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  void _drawBlossomCluster(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final paint = Paint()..color = color.withValues(alpha: 0.28);
    final core = Paint()
      ..color = const Color(0xFFFFE082).withValues(alpha: 0.45);
    for (var i = 0; i < 5; i++) {
      final angle = (math.pi * 2 / 5) * i - math.pi / 2;
      final petalCenter =
          center + Offset(math.cos(angle), math.sin(angle)) * radius * 0.48;
      canvas.drawCircle(petalCenter, radius * 0.4, paint);
    }
    canvas.drawCircle(center, radius * 0.16, core);
  }

  @override
  bool shouldRepaint(covariant _SakuraPainter old) => old.still != still;
}
