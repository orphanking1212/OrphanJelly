/// Paints the Universe Map: sky, grid, galaxies, systems, planets and labels.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/universe/universe_models.dart';
import '../../core/universe/universe_rules.dart';
import 'universe_map_controller.dart';
import 'universe_sprites.dart';

class _Label {
  final Offset pos;
  final String text;
  final double size;
  final double priority;
  final double alpha;
  final Color color;
  final bool mono;
  _Label({
    required this.pos,
    required this.text,
    required this.size,
    required this.priority,
    required this.alpha,
    required this.color,
    required this.mono,
  });
}

typedef _Neb = ({
  Color color,
  double x,
  double y,
  double size,
  double sy,
  double alpha,
});

const List<_Neb> _nebula = [
  (color: Color(0xFF4338CA), x: .16, y: .22, size: .64, sy: .86, alpha: .075),
  (color: Color(0xFF1D4ED8), x: .80, y: .34, size: .58, sy: .70, alpha: .065),
  (color: Color(0xFF0F766E), x: .38, y: .82, size: .54, sy: .78, alpha: .055),
  (color: Color(0xFF5B21B6), x: .74, y: .84, size: .52, sy: .85, alpha: .060),
  (color: Color(0xFF9D174D), x: .52, y: .10, size: .44, sy: .62, alpha: .040),
  (color: Color(0xFF92400E), x: .10, y: .68, size: .38, sy: .55, alpha: .028),
  (color: Color(0xFF1E1B4B), x: .90, y: .58, size: .62, sy: .72, alpha: .050),
];

class UniversePainter extends CustomPainter {
  final UniverseMapController map;
  /// True for the copy of the sky painted behind the side panel.
  final bool backdropOnly;
  UniversePainter(
      {required this.map,
      required Listenable repaint,
      this.backdropOnly = false})
      : super(repaint: repaint);

  /// Width of the side panel beside the map (0 when there is none), so both
  /// painters draw one continuous sky.
  static double panelInset = 0;

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  static double _wrap(double v, double m) => ((v % m) + m) % m;

  static void _soft(
    Canvas canvas,
    double px,
    double py,
    double rad,
    Color col,
    double a, {
    double sy = 1,
    double rot = 0,
  }) {
    canvas.save();
    canvas.translate(px, py);
    if (rot != 0) canvas.rotate(rot);
    if (sy != 1) canvas.scale(1, sy);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        rad,
        [
          col.withValues(alpha: a),
          col.withValues(alpha: a),
          col.withValues(alpha: 0),
        ],
        [0, .35, 1],
      );
    canvas.drawCircle(Offset.zero, rad, paint);
    canvas.restore();
  }

  static Color _hex(String s) =>
      Color(0xFF000000 | int.parse(s.replaceFirst('#', ''), radix: 16));

  // -------------------------------------------------------------------------
  // Paint
  // -------------------------------------------------------------------------

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    // The sky spans the panel and the map as one picture.
    final inset = panelInset;
    final mapW = backdropOnly && map.size.width > 0 ? map.size.width : w;
    final skyW = mapW + inset;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (!backdropOnly) canvas.translate(-inset, 0);

    // Deep-space gradient base.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, skyW, h),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(skyW * .52, h * .42),
          math.max(skyW, h) * .82,
          const [Color(0xFF08051C), Color(0xFF03020E), Color(0xFF010007)],
          const [0, .52, 1],
        ),
    );

    _drawBackdrop(canvas, skyW, h);
    canvas.restore();
    if (backdropOnly) return;
    _drawGrid(canvas, w, h);
    _drawRings(canvas, w, h);
    _drawLinks(canvas);

    final selected = map.selGalaxy;
    final labels = <_Label>[];

    for (final g in map.galaxies) {
      if (g == selected) continue;
      _drawGalaxy(canvas, g, selected == null ? 1 : .45, labels);
    }
    if (selected != null) _drawGalaxy(canvas, selected, 1, labels);

    _drawLabels(canvas, labels, w, h);
    _drawHud(canvas, w, h);
  }

  void _drawBackdrop(Canvas canvas, double w, double h) {
    final ox = map.camX * map.camZ;
    final oy = map.camY * map.camZ;

    // Tiled deep-sky star field.
    final sky = map.sprites.image('sky');
    if (sky == null) {
      map.sprites.request('sky', () => buildSkyPicture(1024), 1024, 1024);
    } else {
      final sx = _wrap(ox * .012, 1024);
      final sy = _wrap(oy * .012, 1024);
      final paint = Paint();
      for (var x = -sx; x < w; x += 1024) {
        for (var y = -sy; y < h; y += 1024) {
          canvas.drawImage(sky, Offset(x, y), paint);
        }
      }
    }

    // Layered nebula gas, gently stretched and blended additively so the
    // colours glow like emission clouds instead of flat purple patches.
    for (final n in _nebula) {
      final r = math.max(w, h) * n.size;
      final ry = r * n.sy;
      final cx = _wrap(n.x * w - ox * .028, w + 2 * r) - r;
      final cy = _wrap(n.y * h - oy * .028, h + 2 * ry) - ry;
      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(1, n.sy);
      final cloud = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          Offset.zero,
          r,
          [
            n.color.withValues(alpha: n.alpha),
            n.color.withValues(alpha: n.alpha * .55),
            n.color.withValues(alpha: n.alpha * .14),
            n.color.withValues(alpha: 0),
          ],
          const [0, .28, .64, 1],
        );
      canvas.drawCircle(Offset.zero, r, cloud);
      // Brighter inner filament for more organic cloud structure.
      canvas.scale(.46, .34);
      final core = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          Offset.zero,
          r,
          [
            Color.lerp(n.color, Colors.white, .35)!
                .withValues(alpha: n.alpha * .32),
            n.color.withValues(alpha: 0),
          ],
        );
      canvas.drawCircle(Offset.zero, r, core);
      canvas.restore();
    }

    // Twinkling foreground stars, a few with subtle diffraction spikes.
    final t = map.time;
    final starPaint = Paint();
    for (final s in map.skyStars) {
      final x = _wrap(s.x * w - ox * s.z * .05, w);
      final y = _wrap(s.y * h - oy * s.z * .05, h);
      final twinkle =
          map.reduceMotion ? 1.0 : .62 + .38 * math.sin(t / .9 * s.z + s.phase);
      final light = s.z > .8 ? .92 : .76;
      final col = HSLColor.fromAHSL(1, s.hue, .55, light).toColor();
      final sz = s.z * 1.5;
      if (s.z > .83) {
        final halo = Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            Offset(x + sz / 2, y + sz / 2),
            sz * 3.2,
            [
              col.withValues(alpha: .34 * twinkle),
              col.withValues(alpha: 0),
            ],
          );
        canvas.drawCircle(Offset(x + sz / 2, y + sz / 2), sz * 3.2, halo);
      }
      starPaint.color = col.withValues(alpha: (twinkle * .92).clamp(0.0, 1.0));
      canvas.drawRect(Rect.fromLTWH(x, y, sz, sz), starPaint);
      if (s.z > .945) {
        final ray = sz * 4.6;
        final cx = x + sz / 2;
        final cy = y + sz / 2;
        final rayH = Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
            Offset(cx - ray, cy),
            Offset(cx + ray, cy),
            [
              col.withValues(alpha: 0),
              col.withValues(alpha: .38 * twinkle),
              col.withValues(alpha: 0),
            ],
            const [0, .5, 1],
          );
        canvas.drawRect(Rect.fromLTWH(cx - ray, cy - .35, ray * 2, .7), rayH);
        final rayV = Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
            Offset(cx, cy - ray),
            Offset(cx, cy + ray),
            [
              col.withValues(alpha: 0),
              col.withValues(alpha: .32 * twinkle),
              col.withValues(alpha: 0),
            ],
            const [0, .5, 1],
          );
        canvas.drawRect(Rect.fromLTWH(cx - .35, cy - ray, .7, ray * 2), rayV);
      }
    }

    // Deep-space vignette to sink the frame edges into darkness.
    final vig = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * .5, h * .45),
        math.max(w, h) * .78,
        const [
          Color(0x00000000),
          Color(0x00000000),
          Color(0x8C000000),
        ],
        const [0, .55, 1],
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), vig);
  }

  void _drawGrid(Canvas canvas, double w, double h) {
    if (map.camZ <= 0) return;
    // The navigation grid dissolves once we leave the map overview.
    final fade = 1 - smooth(26, 64, map.camZ / map.fitZ);
    if (fade < .02) return;
    var sp = 250.0;
    final want = 120 / map.camZ;
    while (sp < want) {
      sp *= 2;
    }
    while (sp / 2 >= want) {
      sp /= 2;
    }
    final halfW = (w / 2) / map.camZ;
    final halfH = (h / 2) / map.camZ;
    final i0 = ((map.camX - halfW) / sp).floor();
    final i1 = ((map.camX + halfW) / sp).ceil();
    final j0 = ((map.camY - halfH) / sp).floor();
    final j1 = ((map.camY + halfH) / sp).ceil();
    if ((i1 - i0) > 200 || (j1 - j0) > 200) return;

    final line = Paint()
      ..color = const Color(0xFF96AFFF).withValues(alpha: .06 * fade)
      ..strokeWidth = 1;
    for (var i = i0; i <= i1; i++) {
      final x = w / 2 + (i * sp - map.camX) * map.camZ;
      canvas.drawLine(Offset(x, 0), Offset(x, h), line);
    }
    for (var j = j0; j <= j1; j++) {
      final y = h / 2 + (j * sp - map.camY) * map.camZ;
      canvas.drawLine(Offset(0, y), Offset(w, y), line);
    }

    for (var i = i0; i <= i1; i++) {
      final x = w / 2 + (i * sp - map.camX) * map.camZ;
      if (x > 0 && x < w) {
        final letter = String.fromCharCode(65 + ((i % 26) + 26) % 26);
        _drawText(
            canvas, letter, Offset(x + 4, 54), 10, const Color(0xFFAABEFF),
            mono: true, alpha: .34 * fade);
      }
    }
    for (var j = j0; j <= j1; j++) {
      final y = h / 2 + (j * sp - map.camY) * map.camZ;
      if (y > 70 && y < h) {
        final n = ((j % 99) + 99) % 99;
        _drawText(canvas, '$n', Offset(6, y - 14), 10, const Color(0xFFAABEFF),
            mono: true, alpha: .34 * fade);
      }
    }
  }

  void _drawText(
      Canvas canvas, String text, Offset topLeft, double size, Color color,
      {bool mono = false, bool bold = false, double alpha = 1}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color.withValues(alpha: color.a * alpha),
          fontSize: size,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          letterSpacing: mono ? 1.4 : 0,
          fontFamily: mono ? 'monospace' : null,
          shadows: const [
            Shadow(color: Color(0xCC000000), blurRadius: 5),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    tp.paint(canvas, topLeft);
  }

  void _drawRings(Canvas canvas, double w, double h) {
    final a = 1 - smooth(2.5, 6, map.camZ / map.fitZ);
    if (a < .02) return;
    final c = map.center;
    final sx = c.dx - map.camX * map.camZ;
    final sy = c.dy - map.camY * map.camZ;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFB796FF).withValues(alpha: .22 * a);
    const names = [
      ('CORE WORLDS', .34),
      ('MID RIM', .67),
      ('OUTER RIM', 1.0),
    ];
    for (final (name, f) in names) {
      final r = map.ext * f * map.camZ;
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(sx, sy), width: r * 2, height: r * 2 * .86),
        paint,
      );
      final ty = sy - r * .86 - 20;
      if (ty > 60 && sx > 20 && sx < w - 20) {
        final tp = TextPainter(
          text: TextSpan(
            text: name,
            style: TextStyle(
              color: const Color(0xFFAABEFF).withValues(alpha: .5 * a),
              fontSize: 10,
              letterSpacing: 3,
              fontFamily: 'monospace',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(sx - tp.width / 2, ty));
      }
    }
  }

  void _drawLinks(Canvas canvas) {
    final a = 1 - smooth(3, 8, map.camZ / map.fitZ);
    if (a < .02) return;
    final paint = Paint()..strokeWidth = 1;
    final dot = Paint();
    for (final link in map.links) {
      final ax = map.size.width / 2 + (link.a.x - map.camX) * map.camZ;
      final ay = map.size.height / 2 + (link.a.y - map.camY) * map.camZ;
      final bx = map.size.width / 2 + (link.b.x - map.camX) * map.camZ;
      final by = map.size.height / 2 + (link.b.y - map.camY) * map.camZ;
      final selG = map.selGalaxy;
      final base =
          selG == null ? .2 : (link.a == selG || link.b == selG ? .55 : .08);
      final al = base * a;
      paint.color =
          const Color(0xFF7DC8FF).withValues(alpha: al.clamp(0.0, 1.0));
      canvas.drawLine(Offset(ax, ay), Offset(bx, by), paint);
      if (!map.reduceMotion) {
        final f = (map.time * .04 + link.phase) % 1;
        dot.color = const Color(0xFFBEE6FF)
            .withValues(alpha: math.min(1.0, al * 3).toDouble());
        canvas.drawRect(
          Rect.fromLTWH(ax + (bx - ax) * f - 1, ay + (by - ay) * f - 1, 2, 2),
          dot,
        );
      }
    }
  }

  void _drawGalaxy(
      Canvas canvas, GalaxyNode g, double am, List<_Label> labels) {
    final c = map.worldToScreen(g.x, g.y);
    final rs = g.r * map.camZ;
    final mg = rs * 1.4;
    if (c.dx + mg < 0 ||
        c.dx - mg > map.size.width ||
        c.dy + mg < 0 ||
        c.dy - mg > map.size.height) {
      return;
    }
    final te = galaxyTilt(g, rs);
    final rot = g.phi + map.time * g.om * .012;
    final isSel = map.selGalaxy == g;
    final ih = map.hover?.kind == 'g' && map.hover?.galaxy == g;
    final c1 = Color(g.colors.primary);
    final c2 = Color(g.colors.deep);
    final c3 = Color(g.colors.accent);

    if (rs < 2500) {
      final imgKey = 'gal:${g.universe.key}';
      final image = map.sprites.image(imgKey);
      final alpha = am * (1 - .72 * smooth(120, 400, rs)) * (ih ? 1 : .9);
      if (image != null) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(rot);
        canvas.scale(1, te);
        final S = rs * 2.56;
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: S, height: S),
          Paint()
            ..color = Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0)),
        );
        canvas.restore();
      } else {
        map.sprites.requestGalaxy(
          imgKey,
          GalaxySpriteSpec(
            style: g.style,
            arms: g.arms,
            hash: g.hash,
            c1: c1,
            c2: c2,
            c3: c3,
          ),
          512,
        );
        _soft(canvas, c.dx, c.dy, rs * 1.1, c1, .35 * alpha);
        _soft(canvas, c.dx, c.dy, rs * .4, c3, .55 * alpha);
      }
    }

    final d = smooth(34, 80, rs) * am;
    if (d > .02) _drawSystems(canvas, g, rs, d, labels);

    if (rs > 8 || isSel || ih) {
      final name = g.universe.name.toUpperCase();
      final pos = rs > 90
          ? Offset(c.dx, c.dy - rs * te - 6)
          : Offset(c.dx, c.dy + rs * te * .62 + 12);
      labels.add(_Label(
        pos: pos,
        text: name,
        size: rs > 60 ? 13 : 11,
        priority: rs + (isSel ? 1e5 : 0) + (ih ? 5e4 : 0),
        alpha: am,
        color: c3,
        mono: true,
      ));
    }
  }

  void _drawSystems(
      Canvas canvas, GalaxyNode g, double rs, double d, List<_Label> labels) {
    final systems = g.systems;
    final z = map.camZ;
    final c = map.worldToScreen(g.x, g.y);

    final positions = <Offset>[];
    for (final s in systems) {
      final w = galaxyWorld(g, s.lx, s.ly, rs, map.time);
      positions.add(map.worldToScreen(w.dx, w.dy));
    }

    // Constellation guide lines belong to the galactic overview only; they
    // dissolve away as the camera dives into a system.
    final lineA = .34 * d * (1 - smooth(260, 700, rs));
    if (lineA > .02) {
      final linePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color =
            const Color(0xFF7DC8FF).withValues(alpha: lineA.clamp(0.0, 1.0));
      for (var i = 0; i < systems.length; i++) {
        final s = systems[i];
        final a = positions[i];
        final b = s.parent < 0 ? c : positions[s.parent];
        _dashedLine(canvas, b, a, linePaint);
      }
    }

    for (var i = 0; i < systems.length; i++) {
      final s = systems[i];
      final pos = positions[i];
      final r = s.sr * z;
      if (pos.dx < -r - 60 ||
          pos.dx > map.size.width + r + 60 ||
          pos.dy < -r - 60 ||
          pos.dy > map.size.height + r + 60) {
        continue;
      }
      final isSel = map.selSystem == s;
      final hv = map.hover?.kind == 's' && map.hover?.system == s;
      _drawStar(canvas, s, pos, r, d * (isSel || hv ? 1 : .9));

      final pd = smooth(14, 34, r) * d;
      if (pd > .02) _drawPlanets(canvas, s, pos, r, pd, labels);

      if (r > 9 || isSel || hv) {
        labels.add(_Label(
          pos: Offset(pos.dx, r >= 30 ? pos.dy - r - 4 : pos.dy + r + 12),
          text: s.arc.name,
          size: 12,
          priority: r * 3 + (isSel ? 1e5 : 0) + (hv ? 5e4 : 0),
          alpha: d,
          color: const Color(0xFFEDE9FE),
          mono: false,
        ));
      }
    }
  }

  double _starRadius(double r, int h, int starIndex) {
    final scale = spectralTypes[starIndex][1] as double;
    final pulse =
        map.reduceMotion ? 1.0 : 1 + .025 * math.sin(map.time * 1.5 + h);
    return math.max(1.6, r * .155) * scale * pulse;
  }

  void _paintStarDisc(Canvas canvas, Offset pos, double radius, Color color,
      double alpha, int seed,
      {required bool detailed}) {
    final light = Color.lerp(color, Colors.white, .78)!;
    final mid = Color.lerp(color, Colors.white, .18)!;
    final dark = Color.lerp(color, const Color(0xFF12061F), .52)!;
    final sphere = Paint()
      ..shader = ui.Gradient.radial(
        pos - Offset(radius * .18, radius * .20),
        radius * 1.35,
        [Colors.white, light, mid, color, dark],
        const [0, .22, .48, .78, 1.0],
      );
    canvas.drawCircle(pos, radius, sphere);
    if (!detailed) return;

    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: pos, radius: radius * .985)));
    final rand = math.Random(seed);
    final granule = Paint()..blendMode = BlendMode.plus;
    final t = map.reduceMotion ? 0.0 : map.time;
    for (var k = 0; k < 70; k++) {
      final ang =
          rand.nextDouble() * kTau + t * (.01 + .012 * rand.nextDouble());
      final dist = math.sqrt(rand.nextDouble()) * radius * .95;
      final gp = pos + Offset(math.cos(ang) * dist, math.sin(ang) * dist);
      final gr = radius * (.04 + rand.nextDouble() * .10);
      final bright = rand.nextBool();
      final tone = bright ? const Color(0xFFFFF4D6) : const Color(0xFF2A103F);
      granule.shader = ui.Gradient.radial(
        gp,
        gr,
        [
          tone.withValues(alpha: (bright ? .14 : .12) * alpha),
          tone.withValues(alpha: 0),
        ],
      );
      canvas.drawCircle(gp, gr, granule);
    }
    final spotPaint = Paint()
      ..color = const Color(0xFF150622).withValues(alpha: .42 * alpha);
    for (var k = 0; k < 3 + seed % 3; k++) {
      final ang = rand.nextDouble() * kTau;
      final dist = radius * (.18 + rand.nextDouble() * .55);
      final sp = pos + Offset(math.cos(ang) * dist, math.sin(ang) * dist * .72);
      final w = radius * (.06 + rand.nextDouble() * .10);
      canvas.drawOval(
        Rect.fromCenter(
            center: sp, width: w, height: w * (.55 + rand.nextDouble() * .3)),
        spotPaint,
      );
    }
    canvas.restore();

    // Chromospheric limb and a few prominences.
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * .035)
      ..color = light.withValues(alpha: .42 * alpha)
      ..maskFilter =
          MaskFilter.blur(BlurStyle.normal, math.max(.6, radius * .04));
    canvas.drawCircle(pos, radius * 1.005, rim);
    final prom = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * .03)
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(color, const Color(0xFFFF7A45), .45)!
          .withValues(alpha: .30 * alpha);
    final baseAng = map.reduceMotion ? .4 : .4 + t * .03;
    for (var k = 0; k < 3; k++) {
      final a0 = baseAng + k * 2.3 + (seed % 7) * .17;
      final rr = radius * (1.05 + .05 * k);
      canvas.drawArc(Rect.fromCircle(center: pos, radius: rr), a0, .5 + .18 * k,
          false, prom);
    }
  }

  void _drawStar(Canvas canvas, SystemNode s, Offset pos, double r, double a) {
    final h = hashOf('${s.galaxy.universe.key}${s.arc.name}');
    final i = h % 7;
    final color = _hex(spectralTypes[i][0] as String);
    final starR = _starRadius(r, h, i);
    final glowA = a.clamp(0.0, 1.0);

    // Corona kept proportionate to the photosphere so close-ups never get a
    // screen-wide translucent wash over the selected planet.
    final coronaR = starR * 2.3;
    final corona = Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(
        pos,
        coronaR,
        [
          color.withValues(alpha: .30 * glowA),
          color.withValues(alpha: .12 * glowA),
          color.withValues(alpha: .025 * glowA),
          color.withValues(alpha: 0),
        ],
        const [0, .32, .66, 1],
      );
    canvas.drawCircle(pos, coronaR, corona);

    // Subtle four-point diffraction spikes on distant stars only.
    final spikeFade = 1 - smooth(46, 110, r);
    if (spikeFade > .02) {
      final ray = starR * 6.5;
      for (final angle in const [0.0, math.pi / 2]) {
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(angle);
        final p = Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
            Offset(-ray, 0),
            Offset(ray, 0),
            [
              color.withValues(alpha: 0),
              color.withValues(alpha: .36 * glowA * spikeFade),
              color.withValues(alpha: 0),
            ],
            const [0, .5, 1],
          );
        canvas.drawRect(Rect.fromLTWH(-ray, -.55, ray * 2, 1.1), p);
        canvas.restore();
      }
    }

    _paintStarDisc(canvas, pos, starR, color, glowA, h, detailed: r > 46);

    if (h % 5 == 0 && r > 12) {
      final b = (map.reduceMotion ? 0.0 : map.time * .32) + h;
      final compPos =
          pos + Offset(math.cos(b) * r * .34, math.sin(b) * r * .16);
      final compColor = _hex(spectralTypes[(i + 3) % 7][0] as String);
      final cr = starR * .46;
      final halo = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          compPos,
          cr * 2.2,
          [
            compColor.withValues(alpha: .24 * glowA),
            compColor.withValues(alpha: 0),
          ],
        );
      canvas.drawCircle(compPos, cr * 2.2, halo);
      _paintStarDisc(canvas, compPos, cr, compColor, glowA, h ^ 91,
          detailed: false);
    }

    // Optional asteroid/debris belt for some systems.
    if (r > 30 && h % 3 == 0) {
      final rand = math.Random(h);
      final paint = Paint();
      for (var n = 0; n < 150; n++) {
        final b = rand.nextDouble() * kTau + map.time * .02;
        final d = r * (.29 + .07 * rand.nextDouble());
        final w = math.min(2.2, r * .004 + rand.nextDouble());
        paint.color = const Color(0xFFB9A58C)
            .withValues(alpha: glowA * (.22 + .48 * rand.nextDouble()));
        canvas.drawRect(
          Rect.fromLTWH(
              pos.dx + math.cos(b) * d, pos.dy + math.sin(b) * d, w, w),
          paint,
        );
      }
    }
  }

  void _drawPlanets(Canvas canvas, SystemNode s, Offset star, double r,
      double pd, List<_Label> labels) {
    final items = s.arc.items;
    final m = items.length;
    if (m == 0) return;
    final k = (m / 6).ceil();

    // Orbit guides dissolve as we approach the system so close-ups read as
    // real space rather than a diagram.
    final orbitAid = (1 - smooth(45, 110, r)) * pd;
    if (orbitAid > .02) {
      final orbitPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF9BB8FF).withValues(alpha: .13 * orbitAid);
      for (var kk = 0; kk < k; kk++) {
        final rk = k > 1 ? .34 + .6 * kk / (k - 1) : .55;
        canvas.drawCircle(star, r * rk, orbitPaint);
      }
    }

    var nextUnwatched = items.indexWhere((i) => !i.played);
    for (var j = 0; j < m; j++) {
      final o = planetPos(s, j, m, map.orbit);
      final px = star.dx + math.cos(o.a) * o.r * map.camZ;
      final py = star.dy + math.sin(o.a) * o.r * map.camZ;
      final pr = o.pr * map.camZ;
      if (px < -pr - 30 ||
          px > map.size.width + pr + 30 ||
          py < -pr - 30 ||
          py > map.size.height + pr + 30) {
        continue;
      }
      final isP = map.selSystem == s && map.selPlanet == j;
      final hv = map.hover?.kind == 'p' &&
          map.hover?.system == s &&
          map.hover?.planet == j;
      final light = math.atan2(star.dy - py, star.dx - px);
      _drawPlanet(
          canvas, Offset(px, py), math.max(pr, 1.5), items[j], j, light, pd);
      final item = items[j];
      // Ring/status markers belong to the small planet view; they disappear
      // before the planet fills the viewport so no outline sits over it.
      final markerAid = 1 - smooth(30, 60, pr);
      if (hv && pr > 16 && !isP && markerAid > .02) {
        canvas.drawCircle(
          Offset(px, py),
          pr + 5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Colors.white
                .withValues(alpha: (.32 * pd * markerAid).clamp(0.0, 1.0)),
        );
      }
      if (item.played && pr > 4 && markerAid > .02) {
        canvas.drawCircle(
          Offset(px, py),
          pr + 2.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF5DD000)
                .withValues(alpha: markerAid.clamp(0.0, 1.0)),
        );
      }
      if (j == nextUnwatched &&
          pr > 4 &&
          !map.reduceMotion &&
          markerAid > .02) {
        final pu = .5 + .5 * math.sin(map.time * 3);
        canvas.drawCircle(
          Offset(px, py),
          pr + 3 + pu * 3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(
                alpha: ((.35 + .4 * pu) * markerAid).clamp(0.0, 1.0)),
        );
      }
      // The play glyph is a small-scale affordance; it fades away before the
      // planet becomes a large close-up so it never covers the surface.
      final glyphAid = (pr >= 18 || ((isP || hv) && pr > 10))
          ? (isP ? 1.0 : (hv ? .88 : .5)) * (1 - smooth(36, 66, pr))
          : 0.0;
      if (glyphAid > .02) {
        _glyph(canvas, Offset(px, py), math.min(pr * .42, 15.0), glyphAid);
      }
      if (pr >= 15 || isP || hv) {
        final t = item.title;
        final short = t.length > 24 ? '${t.substring(0, 23)}…' : t;
        labels.add(_Label(
          pos: Offset(px, py + pr + 12),
          text: short,
          size: 11,
          priority: pr + (isP ? 1e5 : 0) + (hv ? 5e4 : 0),
          alpha: pd,
          color: Colors.white,
          mono: false,
        ));
      }
    }
  }

  void _drawPlanet(Canvas canvas, Offset p, double r, UniverseItem item, int j,
      double light, double alpha) {
    final h = hashOf('${item.key}$j');
    final kind = worldKinds[h % worldKinds.length];
    final palette = worldPalettes[kind]!;
    final tint = _hex(palette[3]);
    final a = alpha.clamp(0.0, 1.0);
    if (r < 3.2) {
      canvas.drawCircle(
        p,
        math.max(1.0, r),
        Paint()..color = tint.withValues(alpha: a),
      );
      return;
    }
    final giant = kind == 'gas' || kind == 'jove' || kind == 'ice';
    final ringed = giant && ((h >> 4) & 1) == 0 && r > 5;
    final tilt = (((h >> 6) % 9) - 4) * .09;
    final atmosphere = kind == 'terra' ||
        kind == 'ocean' ||
        kind == 'ice' ||
        kind == 'gas' ||
        kind == 'jove';
    final lightDir = Offset(math.cos(light), math.sin(light));

    void rings(double from, double to) {
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(tilt);
      const bands = [
        (1.42, .075, .20, .25),
        (1.50, .11, .34, .5),
        (1.60, .075, .55, .8),
        (1.72, .135, .46, .65),
        (1.86, .065, .26, .4),
        (1.97, .04, .12, .3),
      ];
      for (final (q, w, o, inner) in bands) {
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * w
          ..color = Color.lerp(tint, Colors.white, inner * .5)!
              .withValues(alpha: (a * o).clamp(0.0, 1.0));
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset.zero, width: r * q * 2, height: r * q * 2 * .30),
          from,
          to - from,
          false,
          paint,
        );
      }
      canvas.restore();
    }

    void moons(bool front) {
      if (r < 11) return;
      final count = (h >> 8) % 3;
      for (var m = 0; m < count; m++) {
        final b =
            (map.reduceMotion ? 0.0 : map.time * (.5 - m * .17)) + h + m * 2.4;
        if ((math.sin(b) > 0) != front) continue;
        final mx = p.dx + math.cos(b) * r * (1.75 + m * .55);
        final my = p.dy + math.sin(b) * r * (.5 + m * .15);
        final mr = r * (.13 - m * .03);
        final mp = Offset(mx, my);
        const moonCol = Color(0xFF8C857C);
        final lit = Color.lerp(moonCol, Colors.white, .32)!;
        final dark = Color.lerp(moonCol, const Color(0xFF050308), .78)!;
        final halo = Paint()
          ..shader = ui.Gradient.radial(
            mp,
            mr * 1.4,
            [moonCol.withValues(alpha: .12 * a), moonCol.withValues(alpha: 0)],
          );
        canvas.drawCircle(mp, mr * 1.4, halo);
        final sphere = Paint()
          ..shader = ui.Gradient.radial(
            mp + lightDir * mr * .42,
            mr * 1.45,
            [
              lit.withValues(alpha: a),
              moonCol.withValues(alpha: a),
              dark.withValues(alpha: a),
            ],
            const [0, .5, 1],
          );
        canvas.drawCircle(mp, mr, sphere);
      }
    }

    moons(false);
    if (ringed) rings(math.pi, kTau);

    // Atmospheric halo / volcanic glow outside the disc.
    if (atmosphere && r > 4) {
      final haloR = r * 1.34;
      final halo = Paint()
        ..shader = ui.Gradient.radial(
          p,
          haloR,
          [
            tint.withValues(alpha: 0),
            tint.withValues(alpha: .10 * a),
            tint.withValues(alpha: .24 * a),
            tint.withValues(alpha: 0),
          ],
          const [.56, .72, .84, 1],
        );
      canvas.drawCircle(p, haloR, halo);
    } else if (kind == 'lava' && r > 4) {
      final halo = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          p,
          r * 1.30,
          [
            const Color(0xFFFF5A12).withValues(alpha: .24 * a),
            const Color(0x00FF5A12),
          ],
          const [.7, 1],
        );
      canvas.drawCircle(p, r * 1.30, halo);
    }

    final tex = map.sprites.image('tex:$kind:${(h >> 12) % 4}');
    final rect = Rect.fromCircle(center: p, radius: r);

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(tilt);
    final local =
        Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 2);
    if (tex != null) {
      canvas.drawImageRect(
        tex,
        Rect.fromLTWH(0, 0, tex.width.toDouble(), tex.height.toDouble()),
        local,
        Paint()..color = Colors.white.withValues(alpha: a),
      );
    } else {
      final base = _hex(palette[0]);
      canvas.drawRect(
        local,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            r,
            [
              Color.lerp(base, Colors.white, .15)!,
              base,
              Color.lerp(base, Colors.black, .4)!,
            ],
            const [0, .7, 1],
          ),
      );
    }
    canvas.restore();

    // Spherical day/night terminator driven by the star direction.
    final highlight = p + lightDir * r * .42;
    final shade = Paint()
      ..shader = ui.Gradient.radial(
        highlight,
        r * 1.75,
        [
          Colors.white.withValues(alpha: .10 * a),
          Colors.white.withValues(alpha: 0),
          const Color(0xFF02010A).withValues(alpha: .34 * a),
          const Color(0xFF010005).withValues(alpha: .90 * a),
        ],
        const [0, .36, .72, 1],
      );
    canvas.drawRect(rect, shade);

    // Sunlit atmospheric limb and ocean/terra glint.
    if (atmosphere) {
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, r * .06)
        ..strokeCap = StrokeCap.round
        ..color =
            Color.lerp(tint, Colors.white, .35)!.withValues(alpha: .42 * a)
        ..maskFilter =
            MaskFilter.blur(BlurStyle.normal, math.max(.5, r * .035));
      canvas.drawArc(rect, light - 1.25, 2.5, false, rim);
    }
    if (kind == 'ocean' || kind == 'terra') {
      final glint = Paint()
        ..shader = ui.Gradient.radial(
          p + lightDir * r * .52,
          r * .26,
          [
            Colors.white.withValues(alpha: .22 * a),
            Colors.white.withValues(alpha: 0),
          ],
        );
      canvas.drawCircle(p + lightDir * r * .52, r * .26, glint);
    }
    if (kind == 'lava') {
      final glow = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          p,
          r,
          [
            const Color(0xFFFF7A2E).withValues(alpha: .08 * a),
            const Color(0x00FF7A2E),
          ],
          const [.4, 1],
        );
      canvas.drawRect(rect, glow);
    }
    canvas.restore();

    if (ringed) rings(0, math.pi);
    moons(true);
  }

  void _drawLabels(Canvas canvas, List<_Label> labels, double w, double h) {
    labels.sort((a, b) => b.priority.compareTo(a.priority));
    final limit = math.min(labels.length, 140);
    final used = <Rect>[];
    for (var i = 0; i < limit; i++) {
      final l = labels[i];
      TextPainter tp;
      try {
        tp = TextPainter(
          text: TextSpan(
            text: l.text,
            style: TextStyle(
              color: l.color.withValues(alpha: (l.alpha.clamp(0.0, 1.0))),
              fontSize: l.size,
              fontWeight: l.mono ? FontWeight.w600 : FontWeight.w400,
              letterSpacing: l.mono ? 2 : 0,
              fontFamily: l.mono ? 'monospace' : null,
              shadows: const [
                Shadow(color: Color(0xCC000000), blurRadius: 5),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
      } catch (_) {
        continue;
      }
      final x = l.pos.dx - tp.width / 2;
      final y = l.pos.dy - tp.height / 2;
      final box = Rect.fromLTWH(x - 4, y - 2, tp.width + 8, tp.height + 4);
      if (box.left < 0 || box.right > w || box.top < 50 || box.bottom > h - 8) {
        continue;
      }
      if (used.any((u) => u.overlaps(box))) continue;
      used.add(box);
      tp.paint(canvas, Offset(x, y));
    }
  }

  void _drawHud(Canvas canvas, double w, double h) {
    final level = map.selPlanet != null
        ? 'PLANET'
        : map.selSystem != null
            ? 'SYSTEM'
            : map.selGalaxy != null
                ? 'GALAXY'
                : 'UNIVERSE';
    final text = '$level · ${map.galaxies.length} GALAXIES';
    _drawText(canvas, text, Offset(14, h - 34), 10, const Color(0x73AABEFF),
        mono: true);
  }

  void _glyph(Canvas canvas, Offset p, double r, double a) {
    final rr = r * 1.4;
    canvas.drawCircle(
      p,
      rr,
      Paint()..color = const Color(0x990B0718).withValues(alpha: .7 * a),
    );
    canvas.drawCircle(
      p,
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFE9D5FF)
            .withValues(alpha: (a * .55).clamp(0.0, 1.0)),
    );
    final path = Path()
      ..moveTo(p.dx - r * .45, p.dy - r * .65)
      ..lineTo(p.dx + r * .8, p.dy)
      ..lineTo(p.dx - r * .45, p.dy + r * .65)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = Colors.white.withValues(alpha: a.clamp(0.0, 1.0)),
    );
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      final end = math.min(d + 3, total);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
      d += 9;
    }
  }

  @override
  bool shouldRepaint(covariant UniversePainter oldDelegate) => false;
}
