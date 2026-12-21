import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/settings_provider.dart';
import 'app_theme.dart';
import 'server_name.dart';

// ====================================================================
// Galaxy backdrop (from the server CSS): soft colour clouds + two star
// layers drifting at different speeds. Clouds are painted once; only the
// stars repaint each frame. Stands still when "reduce motion" is on.
// ====================================================================

class _Cloud {
  final double cx, cy, rx, ry, a; // percentages of the screen
  final int r, g, b;
  const _Cloud(
      this.cx, this.cy, this.rx, this.ry, this.r, this.g, this.b, this.a);
}

// Bottom layer first.
const _clouds = <_Cloud>[
  // big soft clouds
  _Cloud(60, 35, 45, 35, 168, 85, 247, 0.06),
  _Cloud(85, 75, 55, 50, 79, 70, 229, 0.14),
  _Cloud(15, 20, 60, 45, 192, 38, 211, 0.12),
  // wisps
  _Cloud(40, 80, 24, 14, 168, 85, 247, 0.08),
  _Cloud(55, 42, 22, 12, 20, 184, 166, 0.05),
  _Cloud(90, 84, 26, 20, 109, 40, 217, 0.16),
  _Cloud(72, 62, 30, 16, 59, 130, 246, 0.10),
  _Cloud(12, 14, 28, 18, 192, 38, 211, 0.14),
  _Cloud(30, 32, 35, 14, 236, 72, 153, 0.10),
  // bright cores
  _Cloud(64, 30, 10, 8, 45, 212, 191, 0.07),
  _Cloud(78, 70, 12, 9, 56, 189, 248, 0.10),
  _Cloud(22, 24, 14, 10, 244, 114, 182, 0.14),
];

class _CloudPainter extends CustomPainter {
  const _CloudPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: Offset.zero, radius: 0.7);
    for (final c in _clouds) {
      final color = Color.fromRGBO(c.r, c.g, c.b, c.a);
      final clear = Color.fromRGBO(c.r, c.g, c.b, 0);
      canvas.save();
      canvas.translate(size.width * c.cx / 100, size.height * c.cy / 100);
      canvas.scale(size.width * c.rx / 100, size.height * c.ry / 100);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(colors: [color, clear]).createShader(rect),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Star {
  final double x, y, r, a;
  final int cr, cg, cb;
  const _Star(this.x, this.y, this.r, this.cr, this.cg, this.cb, this.a);
}

const _farStars = <_Star>[
  _Star(20, 30, 1, 255, 255, 255, 0.8),
  _Star(120, 80, 1, 233, 213, 255, 0.7),
  _Star(200, 150, 1, 255, 255, 255, 0.6),
  _Star(60, 190, 1, 196, 181, 253, 0.7),
  _Star(170, 20, 1, 255, 255, 255, 0.5),
  _Star(90, 120, 1, 240, 171, 252, 0.6),
];

const _nearStars = <_Star>[
  _Star(50, 100, 1.5, 240, 171, 252, 0.9),
  _Star(300, 260, 2, 255, 255, 255, 0.8),
  _Star(420, 60, 1.5, 196, 181, 253, 0.8),
  _Star(160, 420, 1.5, 255, 255, 255, 0.7),
];

const _loopSeconds = 720.0; // divisible by 240 (far drift) and 360 (near drift)

class _StarPainter extends CustomPainter {
  final AnimationController c;
  final bool still;
  _StarPainter(this.c, this.still) : super(repaint: c);

  void _layer(Canvas canvas, Size size, List<_Star> stars, double tile,
      double shift, double opacity) {
    final p = Paint();
    final start = -(shift % tile);
    for (var tx = start; tx < size.width; tx += tile) {
      for (var ty = start; ty < size.height; ty += tile) {
        for (final s in stars) {
          p.color =
              Color.fromRGBO(s.cr, s.cg, s.cb, (s.a * opacity).clamp(0, 1));
          canvas.drawCircle(Offset(tx + s.x, ty + s.y), s.r, p);
        }
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sec = still ? 0.0 : c.value * _loopSeconds;
    // far: tiny, dim, 240px per 240s
    _layer(canvas, size, _farStars, 240, sec % 240, 0.55);
    // near: a bit bigger, 520px per 360s, soft twinkle every 7s
    final phase = (sec % 14) / 7;
    final tri = phase <= 1 ? phase : 2 - phase;
    final twinkle = 0.25 + 0.25 * tri;
    _layer(canvas, size, _nearStars, 520, (sec % 360) / 360 * 520,
        still ? 0.4 : twinkle);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.still != still;
}

class GalaxyBackdrop extends StatefulWidget {
  final bool reduceMotion;
  const GalaxyBackdrop({super.key, this.reduceMotion = false});
  @override
  State<GalaxyBackdrop> createState() => _GalaxyBackdropState();
}

class _GalaxyBackdropState extends State<GalaxyBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 720),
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
  void didUpdateWidget(covariant GalaxyBackdrop oldWidget) {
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
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _CloudPainter()),
          ),
          RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _StarPainter(_c, _still),
            ),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
// ORPHANFLIX wordmark: heavy type, #c026d3 -> #6d28d9 gradient.
// ====================================================================

class OrphanWordmark extends ConsumerWidget {
  final double size;
  const OrphanWordmark({super.key, this.size = 22});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    String serverName() =>
        ref.watch(serverNameProvider).value?.toUpperCase() ?? 'ORPHANJELLY';
    // Server branding wins; otherwise the name follows the chosen theme.
    final title = settings.useServerTheme
        ? serverName()
        : switch (settings.personalTheme) {
            PersonalThemePreset.orphanStyle => 'ORPHANFLIX',
            PersonalThemePreset.mockflix => 'MOCKFLIX',
            PersonalThemePreset.uwuJapanese => 'UwUFlix',
            PersonalThemePreset.systemPreference => serverName(),
          };
    final tokens = AppThemeTokens.of(context);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        colors: [tokens.wordmarkStart, tokens.wordmarkEnd],
      ).createShader(r),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.2,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ====================================================================
// Requests pill: sky blue -> royal violet, slowly flowing. Opens the
// native Discover & Requests screen.
// ====================================================================

class _Slide extends GradientTransform {
  final double p;
  const _Slide(this.p);
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * p, 0, 0);
}

class RequestsPill extends ConsumerStatefulWidget {
  const RequestsPill({super.key});
  @override
  ConsumerState<RequestsPill> createState() => _RequestsPillState();
}

class _RequestsPillState extends ConsumerState<RequestsPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  bool _hover = false;

  void _syncMotion(AppSettings? settings) {
    final active = settings ?? const AppSettings();
    final visible = AppThemeData.followsServerBranding(active);
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!visible || still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion(ref.read(settingsProvider).value);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _open() {
    context.push('/requests');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (previous, next) {
      _syncMotion(next.value);
    });
    // The legacy pill belongs to server-branded OrphanStyle only. Other themes
    // use the built-in Stream / Requests tabs instead.
    if (!AppThemeData.followsServerBranding(settings)) {
      return const SizedBox.shrink();
    }
    final tokens = AppThemeTokens.of(context);
    return Center(
      key: const Key('requests-pill'),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => AnimatedScale(
            scale: _hover ? 1.05 : 1.0,
            duration: const Duration(milliseconds: 180),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: tokens.pillColors,
                  tileMode: TileMode.mirror,
                  transform: _Slide(_c.value),
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        tokens.pillGlowA.withValues(alpha: _hover ? 0.6 : 0.45),
                    blurRadius: _hover ? 26 : 18,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color:
                        tokens.pillGlowB.withValues(alpha: _hover ? 0.5 : 0.3),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _open,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                    child: Text(
                      'REQUESTS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ====================================================================
// Section titles: light pink-purple fading to light violet.
// ====================================================================

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        colors: [tokens.sectionStart, tokens.sectionEnd],
      ).createShader(r),
      child: Text(
        text,
        style: Theme.of(context)
            .textTheme
            .titleLarge
            ?.copyWith(color: Colors.white),
      ),
    );
  }
}

// ====================================================================
// Poster hover: 3px purple outline drawn INSIDE the tile edge, so
// nothing can clip it (same idea as the CSS "tile highlight fix").
// ====================================================================

class HoverOutline extends StatefulWidget {
  final double width, height;
  final Widget child;
  final bool focused;
  const HoverOutline({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.focused = false,
  });

  @override
  State<HoverOutline> createState() => _HoverOutlineState();
}

class _HoverOutlineState extends State<HoverOutline> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _hover || widget.focused
                        ? tokens.hoverOutline
                        : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ====================================================================
// App bar title: wordmark, optionally followed by a page label.
// ====================================================================

class OrphanTitle extends StatelessWidget {
  final String? label;
  const OrphanTitle({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    if (label == null) {
      return OrphanWordmark(size: narrow ? 18 : 22);
    }
    if (narrow) {
      return Text(
        label!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context)
            .textTheme
            .titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
      );
    }
    return Row(
      children: [
        const OrphanWordmark(),
        const SizedBox(width: 16),
        Flexible(child: Text(label!, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}
