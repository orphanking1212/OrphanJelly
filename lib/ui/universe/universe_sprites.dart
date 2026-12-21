/// Procedural art for the Universe Map. Galaxies, stars, planets and the
/// background sky are recorded into pictures once and cached as images.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

const List<String> galaxyStyles = [
  'spiral',
  'barred',
  'elliptical',
  'ring',
  'lenticular',
  'flocculent',
  'irregular',
  'cluster',
  'collision',
  'pinwheel',
  'sombrero',
  'starburst',
  'quasar',
  'ringbar',
  'cartwheel',
];

const Map<String, String> galaxyStyleLabels = {
  'spiral': 'Grand design spiral',
  'barred': 'Barred spiral',
  'elliptical': 'Giant elliptical',
  'ring': 'Ring',
  'lenticular': 'Lenticular',
  'flocculent': 'Flocculent spiral',
  'irregular': 'Irregular dwarf',
  'cluster': 'Globular cluster',
  'collision': 'Colliding pair',
  'pinwheel': 'Pinwheel',
  'sombrero': 'Sombrero',
  'starburst': 'Starburst',
  'quasar': 'Active quasar',
  'ringbar': 'Ringed barred spiral',
  'cartwheel': 'Cartwheel',
};

const Set<String> armedStyles = {
  'spiral',
  'barred',
  'flocculent',
  'pinwheel',
  'starburst',
  'quasar',
  'ringbar',
};

const Map<String, double> windFactors = {
  'spiral': 2.5,
  'pinwheel': 1.9,
  'flocculent': 2,
  'starburst': 1.5,
  'quasar': 2.9,
};

const List<String> starPalette = [
  '#9bb8ff',
  '#cad8ff',
  '#ffffff',
  '#fff1d6',
  '#ffd2a1',
  '#ffad6e',
];

const List<List<Object>> spectralTypes = [
  ['#9bb0ff', 1.25],
  ['#cad7ff', 1.15],
  ['#f8f7ff', 1.05],
  ['#fff4ea', 1.0],
  ['#ffd2a1', .92],
  ['#ffb56c', .85],
  ['#ff8a5c', .75],
];

const Map<String, List<String>> worldPalettes = {
  'terra': ['#1d4f8f', '#2f7d46', '#8a7a4a', '#cfe6ff'],
  'ocean': ['#0b3d78', '#1668a8', '#3aa0c8', '#d8f0ff'],
  'desert': ['#b5793f', '#d9a866', '#8a5530', '#f1c59a'],
  'gas': ['#c9a374', '#efe0c2', '#9a6b45', '#e8cfa6'],
  'jove': ['#b7653f', '#e6b98a', '#7c3f2c', '#f0b990'],
  'ice': ['#6fb7cc', '#a9e0e8', '#4a8fb5', '#bff3ff'],
  'lava': ['#24100c', '#ff6a1a', '#ffc14d', '#ff7a3d'],
  'rock': ['#77726c', '#9b958d', '#55504b', '#b9b3aa'],
};

const List<String> worldKinds = [
  'terra',
  'ocean',
  'desert',
  'gas',
  'jove',
  'ice',
  'lava',
  'rock',
];

const double _tau = 6.283185307179586;

double _gz(math.Random r) =>
    (r.nextDouble() + r.nextDouble() + r.nextDouble() - 1.5) / 1.5;

List<double> armPosition(String style, int arms, int arm, double t) {
  if (style == 'barred' || style == 'ringbar') {
    if (t < .3) {
      return [(arm.isEven ? 1 : -1) * .38 * t / .3, 0];
    }
    final u = (t - .3) / .7;
    final th = arm * math.pi + 2.6 * u;
    final d = .38 + .54 * u;
    return [d * math.cos(th), d * math.sin(th)];
  }
  final d = .1 + .82 * t;
  final th = arm * _tau / arms + (windFactors[style] ?? 2.5) * math.log(d / .1);
  return [d * math.cos(th), d * math.sin(th)];
}

List<List<double>> blobsFor(int hash) {
  final r = math.Random(hash ^ 9);
  return List.generate(5 + hash % 3, (_) {
    final a = r.nextDouble() * _tau;
    final d = .55 * math.sqrt(r.nextDouble());
    return [
      d * math.cos(a),
      d * math.sin(a),
      .14 + .18 * r.nextDouble(),
    ];
  });
}

List<double> candidatePoint(
    String style, math.Random r, List<List<double>> blobs) {
  List<double> disc(double a, double b, [double sy = 1]) {
    final th = r.nextDouble() * _tau;
    final d = a + (b - a) * math.sqrt(r.nextDouble());
    return [d * math.cos(th), d * math.sin(th) * sy];
  }

  List<double> tail(double s, double t) =>
      [s * (.4 + .5 * t), s * (-.1 + .6 * t * (1 - .3 * t))];

  switch (style) {
    case 'elliptical':
      return disc(.2, .9, .7);
    case 'ring':
      return r.nextDouble() < .12 ? disc(.08, .28) : disc(.62, .72);
    case 'cartwheel':
      return r.nextDouble() < .25 ? disc(.05, .3) : disc(.72, .86);
    case 'lenticular':
      return disc(.18, .92, .5);
    case 'sombrero':
      return disc(.35, .92, .34);
    case 'irregular':
      final b = blobs[(r.nextDouble() * blobs.length).floor()];
      final p = disc(0, b[2] * .9);
      return [b[0] + p[0], b[1] + p[1]];
    case 'cluster':
      final a = r.nextDouble() * _tau;
      final d = .9 * math.pow(r.nextDouble(), .8).toDouble();
      return [d * math.cos(a), d * math.sin(a)];
    case 'collision':
      if (r.nextDouble() < .35) {
        final s = r.nextDouble() < .5 ? -1.0 : 1.0;
        final p = disc(0, .28);
        return [s * .4 + p[0], -s * .1 + p[1]];
      }
      final p = tail(r.nextDouble() < .5 ? -1 : 1, .15 + .85 * r.nextDouble());
      return [p[0] + .05 * _gz(r), p[1] + .05 * _gz(r)];
    default:
      return disc(.2, .9, .7);
  }
}

class GalaxySpriteSpec {
  final String style;
  final int arms;
  final int hash;
  final Color c1;
  final Color c2;
  final Color c3;
  const GalaxySpriteSpec({
    required this.style,
    required this.arms,
    required this.hash,
    required this.c1,
    required this.c2,
    required this.c3,
  });
}

class UniverseSpriteStore {
  final Map<String, ui.Image> _images = <String, ui.Image>{};
  final Set<String> _pending = <String>{};
  final Set<String> _requested = <String>{};
  void Function()? onReady;
  bool _disposed = false;

  ui.Image? image(String key) => _images[key];

  void dispose() {
    _disposed = true;
    for (final img in _images.values) {
      img.dispose();
    }
    _images.clear();
  }

  void request(
    String key,
    ui.Picture Function() build,
    int width,
    int height,
  ) {
    if (_images.containsKey(key) || _pending.contains(key)) return;
    _pending.add(key);
    try {
      final picture = build();
      picture.toImage(width, height).then<void>((image) {
        if (_disposed) {
          image.dispose();
          return;
        }
        _images[key] = image;
        _pending.remove(key);
        _requested.add(key);
        onReady?.call();
      }).catchError((Object _) {
        _pending.remove(key);
      }).whenComplete(picture.dispose);
    } catch (_) {
      _pending.remove(key);
    }
  }

  bool requested(String key) => _requested.contains(key);

  void requestGalaxy(String key, GalaxySpriteSpec spec, int size) {
    request(key, () => buildGalaxyPicture(spec, size), size, size);
  }

  void prepareBasics() {
    // Stars and moons are painted procedurally by the map painter; planets
    // use higher-resolution cached textures so close-ups stay crisp.
    for (var i = 0; i < worldKinds.length; i++) {
      final kind = worldKinds[i];
      for (var v = 0; v < 4; v++) {
        request(
            'tex:$kind:$v', () => buildTexturePicture(kind, v, 256), 256, 256);
      }
    }
    request('sky', () => buildSkyPicture(1024), 1024, 1024);
  }
}

// ---------------------------------------------------------------------------
// Canvas helpers
// ---------------------------------------------------------------------------

void _soft(
  Canvas x,
  double px,
  double py,
  double rad,
  Color col,
  double a, {
  double sy = 1,
  double rot = 0,
  BlendMode blend = BlendMode.srcOver,
}) {
  x.save();
  x.translate(px, py);
  if (rot != 0) x.rotate(rot);
  if (sy != 1) x.scale(1, sy);
  final paint = Paint()
    ..blendMode = blend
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
  x.drawCircle(Offset.zero, rad, paint);
  x.restore();
}

ui.Picture _record(int size, void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  draw(canvas);
  return recorder.endRecording();
}

// ---------------------------------------------------------------------------
// Galaxy sprites
// ---------------------------------------------------------------------------

ui.Picture buildGalaxyPicture(GalaxySpriteSpec spec, int size) {
  return _record(size, (x) {
    final s = size / 256.0;
    x.scale(s, s);
    final r = math.Random(spec.hash);
    final c1 = spec.c1;
    final c2 = spec.c2;
    final c3 = spec.c3;
    final style = spec.style;
    final arms = spec.arms;
    final q = (size / 448).clamp(.5, 1.0);

    int count(num n) => math.max(1, (n * q).round());

    double xOf(double u) => 128 + u * 100;

    void glow(double u, double v, double rad, Color col, double a,
            [double sy = 1, double rot = 0]) =>
        _soft(x, xOf(u), xOf(v), rad, col, a, sy: sy, rot: rot);

    void stars(int n, List<double> Function(int) fn,
        {List<Color> colors = const [
          Color(0xFF9BB8FF),
          Color(0xFFCAD8FF),
          Color(0xFFFFFFFF),
          Color(0xFFFFF1D6),
          Color(0xFFFFD2A1),
          Color(0xFFFFAD6E),
        ],
        double sz = .9}) {
      final paint = Paint();
      for (var i = 0; i < n; i++) {
        final p = fn(i);
        final d = r.nextDouble();
        paint.color =
            colors[(r.nextDouble() * colors.length).floor() % colors.length]
                .withValues(alpha: .25 + .7 * d * d);
        final w = d > .985 ? sz * 2.2 : sz * (.35 + .65 * r.nextDouble());
        x.drawRect(
          Rect.fromLTWH(xOf(p[0]) - w / 2, xOf(p[1]) - w / 2, w, w),
          paint,
        );
      }
    }

    void knots(int n, List<double> Function(int) fn) {
      for (var i = 0; i < n; i++) {
        final p = fn(i);
        _soft(
            x,
            xOf(p[0]),
            xOf(p[1]),
            2 + 4 * r.nextDouble(),
            r.nextDouble() < .6
                ? const Color(0xFFFF5C9D)
                : const Color(0xFF6FB4FF),
            .55);
      }
    }

    void dust(int n, List<double> Function(int) fn, double a) {
      for (var i = 0; i < n; i++) {
        final p = fn(i);
        _soft(x, xOf(p[0]), xOf(p[1]), 1.5 + 4 * r.nextDouble(), Colors.black,
            a * r.nextDouble(),
            blend: BlendMode.dstOut);
      }
    }

    List<double> Function() ringPoint(double d, double w) => () {
          final a = r.nextDouble() * _tau;
          final q = d + w * _gz(r);
          return [q * math.cos(a), q * math.sin(a)];
        };

    void core(double rad, [double sy = 1, double rot = 0]) {
      glow(0, 0, rad * 2.2, const Color(0xFFFFB45E), .3, sy, rot);
      glow(0, 0, rad, const Color(0xFFFFE2AE), .8, sy, rot);
      glow(0, 0, rad * .4, Colors.white, 1, sy, rot);
    }

    glow(0, 0, 126, c2, .55);
    glow(0, 0, 96, c1, .16);

    if (armedStyles.contains(style)) {
      final flocculent = style == 'flocculent';
      List<double> Function(int) arm(double j, [double off = 0]) => (i) {
            var t = .02 + .98 * math.pow(r.nextDouble(), .9);
            if (flocculent) {
              t = ((t * 9).floor() + .3 + .7 * r.nextDouble()) / 9;
            }
            final p = armPosition(style, arms, i % arms, t);
            final w = j * (.4 + t);
            return [
              p[0] + w * _gz(r) + off * p[1],
              p[1] + w * _gz(r) - off * p[0],
            ];
          };

      for (var i = 0; i < count(arms * 46); i++) {
        final p = arm(.05)(i);
        _soft(
          x,
          xOf(p[0]),
          xOf(p[1]),
          5 + 7 * r.nextDouble(),
          i % 3 != 0 ? c1 : const Color(0xFF7FA6FF),
          .11,
        );
      }
      stars(count(1600), (_) {
        final th = r.nextDouble() * _tau;
        final d = .95 * math.sqrt(r.nextDouble());
        return [d * math.cos(th), d * math.sin(th)];
      }, colors: const [
        Color(0xFFFFD9A8),
        Color(0xFFFFECCC),
        Color(0xFFC9D4FF),
      ], sz: .6);
      stars(count(arms * 520), arm(.085));
      stars(count(arms * 130), arm(.035),
          colors: const [
            Color(0xFF9BB8FF),
            Color(0xFFCFE0FF),
            Color(0xFFFFFFFF),
          ],
          sz: 1.1);
      dust(count(arms * 120), arm(.03, .09), .7);
      knots(style == 'starburst' ? count(110) : count(arms * 11), arm(.04));
      if (style == 'ringbar') {
        final rp = ringPoint(.4, .05);
        stars(count(900), (_) => rp());
        final rp2 = ringPoint(.4, .03);
        knots(count(26), (_) => rp2());
      }
      if (style == 'barred' || style == 'ringbar') {
        glow(0, 0, 48, const Color(0xFFFFD9A0), .7, .24);
        stars(count(500), (_) => [.4 * _gz(r), .06 * _gz(r)],
            colors: const [Color(0xFFFFE2B0), Color(0xFFFFCF8A)]);
      }
      core(style == 'pinwheel' ? 11 : 18);
      if (style == 'starburst') {
        glow(0, 0, 42, const Color(0xFFFF6F91), .5);
        knots(count(50), (_) {
          final th = r.nextDouble() * _tau;
          final d = .3 * math.sqrt(r.nextDouble());
          return [d * math.cos(th), d * math.sin(th)];
        });
      }
      if (style == 'quasar') {
        for (final s in [-1.0, 1.0]) {
          glow(0, s * .55, 62, const Color(0xFF8FD0FF), .6, .07, 1.5708);
          glow(0, s * 1.05, 11, const Color(0xFFD6EFFF), .7);
        }
        glow(0, 0, 26, Colors.white, 1);
      }
    } else if (style == 'elliptical') {
      glow(0, 0, 112, const Color(0xFFD99A5B), .4, .7);
      core(26, .7);
      stars(count(2600), (_) => [.42 * _gz(r) * 1.9, .3 * _gz(r) * 1.9],
          colors: const [
            Color(0xFFFFE0B5),
            Color(0xFFFFC98F),
            Color(0xFFFFF1DC),
          ],
          sz: .7);
      for (var i = 0; i < count(34); i++) {
        final th = r.nextDouble() * _tau;
        final d = .5 + .5 * math.sqrt(r.nextDouble());
        _soft(x, xOf(d * math.cos(th)), xOf(d * math.sin(th) * .7), 2.4,
            const Color(0xFFFFE9C8), .8);
      }
    } else if (style == 'ring' || style == 'cartwheel') {
      final wheel = style == 'cartwheel';
      final d = wheel ? .79 : .66;
      final rp = ringPoint(d, .09);
      stars(count(2300), (_) => rp());
      final rp2 = ringPoint(d, .03);
      stars(count(500), (_) => rp2(),
          colors: const [
            Color(0xFF9BB8FF),
            Color(0xFFFFFFFF),
          ],
          sz: 1.2);
      final rp3 = ringPoint(d, .04);
      knots(count(55), (_) => rp3());
      core(wheel ? 9 : 17);
      if (wheel) {
        final rp4 = ringPoint(.24, .06);
        stars(count(600), (_) => rp4(), colors: const [
          Color(0xFFFFD9A0),
          Color(0xFFFFECCC),
        ]);
        for (var i = 0; i < count(9); i++) {
          final a = i * _tau / 9 + r.nextDouble() * .4;
          stars(count(75), (_) {
            final q = .24 + .55 * r.nextDouble();
            final b = a + q * .7;
            return [
              q * math.cos(b) + .015 * _gz(r),
              q * math.sin(b) + .015 * _gz(r),
            ];
          }, colors: const [Color(0xFFC9D4FF)], sz: .7);
        }
      } else {
        stars(count(350), (_) {
          final th = r.nextDouble() * _tau;
          final dd = .15 + .4 * math.sqrt(r.nextDouble());
          return [dd * math.cos(th), dd * math.sin(th)];
        }, colors: const [Color(0xFFFFD9A8)], sz: .6);
      }
    } else if (style == 'lenticular' || style == 'sombrero') {
      final sombrero = style == 'sombrero';
      final sy = sombrero ? .3 : .45;
      glow(0, 0, 110, const Color(0xFFE0A96D), .3, sy);
      stars(count(2400), (_) {
        final th = r.nextDouble() * _tau;
        final d = .05 + .93 * math.sqrt(r.nextDouble());
        return [d * math.cos(th), d * math.sin(th) * sy];
      }, colors: const [
        Color(0xFFFFE0B5),
        Color(0xFFFFF1DC),
        Color(0xFFC9D4FF),
      ], sz: .6);
      core(sombrero ? 30 : 20, sombrero ? .75 : .6);
      x.save();
      final erase = Paint()
        ..blendMode = BlendMode.dstOut
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < (sombrero ? 4 : 2); i++) {
        erase
          ..color = Colors.black.withValues(alpha: sombrero ? .6 : .35)
          ..strokeWidth = sombrero ? 3.2 - i * .6 : 2;
        final rad = (sombrero ? 86 : 66) - i * 7;
        x.drawOval(
          Rect.fromCenter(
            center: Offset(128, 131.0 + i),
            width: rad * 2,
            height: rad * 2 * sy * .55,
          ),
          erase,
        );
      }
      x.restore();
      if (sombrero) {
        stars(count(400), (_) {
          final a = r.nextDouble() * _tau;
          return [.9 * math.cos(a), .27 * math.sin(a)];
        }, colors: const [Color(0xFFFFD9A8)], sz: .7);
      }
    } else if (style == 'irregular') {
      final blobs = blobsFor(spec.hash);
      for (final b in blobs) {
        _soft(x, xOf(b[0]), xOf(b[1]), b[2] * 130, c1, .3);
        stars(count(420), (_) {
          final th = r.nextDouble() * _tau;
          final d = b[2] * math.sqrt(r.nextDouble());
          return [b[0] + d * math.cos(th), b[1] + d * math.sin(th)];
        });
      }
      knots(count(48), (_) => candidatePoint(style, r, blobs));
      dust(count(120), (_) => candidatePoint(style, r, blobs), .6);
    } else if (style == 'cluster') {
      glow(0, 0, 70, const Color(0xFFFFD9A0), .45);
      stars(count(4200), (_) {
        final a = r.nextDouble() * _tau;
        final d = .95 * math.pow(r.nextDouble(), 2).toDouble();
        return [d * math.cos(a), d * math.sin(a)];
      }, sz: .8);
      core(12);
    } else {
      for (final s in [-1.0, 1.0]) {
        glow(s * .4, -s * .1, 50, c1, .4);
        stars(count(700), (_) {
          return [
            s * .4 + .17 * _gz(r),
            -s * .1 + .12 * _gz(r),
          ];
        });
        glow(s * .4, -s * .1, 15, const Color(0xFFFFE2AE), .95);
        for (var i = 0; i < count(60); i++) {
          final t = r.nextDouble();
          final p = [
            s * (.4 + .5 * t),
            s * (-.1 + .6 * t * (1 - .3 * t)),
          ];
          _soft(x, xOf(p[0]), xOf(p[1]), 4 + 7 * r.nextDouble(),
              const Color(0xFF7FA6FF), .13);
        }
        stars(count(800), (_) {
          final t = r.nextDouble();
          return [
            s * (.4 + .5 * t) + .06 * _gz(r),
            s * (-.1 + .6 * t * (1 - .3 * t)) + .06 * _gz(r),
          ];
        });
      }
      stars(count(260), (_) {
        final q = r.nextDouble();
        return [-.4 + .8 * q + .05 * _gz(r), .1 - .2 * q + .05 * _gz(r)];
      });
      knots(count(40), (_) => [.18 * _gz(r), .12 * _gz(r)]);
    }

    // Unused but keeps the palette meaningful when a future style needs it.
    assert(c3.a > 0);
  });
}

// ---------------------------------------------------------------------------
// Stars
// ---------------------------------------------------------------------------

ui.Picture buildSunPicture(int index, int size) {
  return _record(size, (x) {
    final s = size / 128.0;
    x.scale(s, s);
    final color = Color(int.parse(
            (spectralTypes[index][0] as String).replaceFirst('#', ''),
            radix: 16) |
        0xFF000000);
    _soft(x, 64, 64, 62, color, .2);
    _soft(x, 64, 64, 30, color, .55);
    for (final a in [0.0, 1.5708, .7854, 2.3562]) {
      _soft(x, 64, 64, a % 1.5708 != 0 ? 34 : 62, color, .7, sy: .025, rot: a);
    }
    _soft(x, 64, 64, 17, color, 1);
    _soft(x, 64, 64, 10, Colors.white, 1);
  });
}

// ---------------------------------------------------------------------------
// Planets
// ---------------------------------------------------------------------------

ui.Picture buildTexturePicture(String kind, int variant, int size) {
  return _record(size, (x) {
    final s = size / 160.0;
    x.scale(s, s);
    final palette = worldPalettes[kind]!;
    final a = Color(
        int.parse(palette[0].replaceFirst('#', ''), radix: 16) | 0xFF000000);
    final b = Color(
        int.parse(palette[1].replaceFirst('#', ''), radix: 16) | 0xFF000000);
    final d = Color(
        int.parse(palette[2].replaceFirst('#', ''), radix: 16) | 0xFF000000);
    final r = math.Random(hashString('$kind$variant'));
    x.save();
    x.clipPath(Path()
      ..addOval(Rect.fromCircle(center: const Offset(80, 80), radius: 80)));
    x.drawRect(const Rect.fromLTWH(0, 0, 160, 160), Paint()..color = a);

    void blot(int n, Color col, double lo, double hi, double alpha,
        [double sy = 1]) {
      for (var i = 0; i < n; i++) {
        _soft(
          x,
          r.nextDouble() * 160,
          r.nextDouble() * 160,
          lo + (hi - lo) * r.nextDouble(),
          col,
          alpha,
          sy: sy,
          rot: sy < 1 ? 0 : r.nextDouble() * 3,
        );
      }
    }

    if (kind == 'gas' || kind == 'jove' || kind == 'ice') {
      final softBands = kind == 'ice';
      var py = 0.0;
      while (py < 160) {
        final hh = 3 + r.nextDouble() * (softBands ? 22 : 13);
        x.drawPath(
          () {
            final path = Path()..moveTo(0, py);
            for (var px = 0.0; px <= 160; px += 8) {
              path.lineTo(px, py + math.sin(px / 17 + py) * 2);
            }
            for (var px = 160.0; px >= 0; px -= 8) {
              path.lineTo(px, py + hh + math.sin(px / 13 + py) * 2.5);
            }
            path.close();
            return path;
          }(),
          Paint()
            ..color = (r.nextDouble() < .5 ? b : d).withValues(
                alpha: (softBands ? .12 : .35) +
                    r.nextDouble() * (softBands ? .2 : .5)),
        );
        py += hh;
      }
      blot(40, b, 3, 14, .3, .25);
      if (kind == 'jove') {
        _soft(x, 104, 100, 20, const Color(0xFFB8432C), .95, sy: .55);
      }
      if (kind == 'ice') {
        for (var i = 0; i < 22; i++) {
          var px = r.nextDouble() * 160;
          var py2 = r.nextDouble() * 160;
          final crack = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .5 + r.nextDouble() * 1.1
            ..color =
                Colors.white.withValues(alpha: .10 + r.nextDouble() * .12);
          final path = Path()..moveTo(px, py2);
          for (var n = 0; n < 5; n++) {
            px += (r.nextDouble() - .5) * 20;
            py2 += (r.nextDouble() - .5) * 20;
            path.lineTo(px, py2);
          }
          x.drawPath(path, crack);
        }
      } else {
        // Storm ovals layered through the cloud bands.
        for (var i = 0; i < 7; i++) {
          _soft(
            x,
            20 + r.nextDouble() * 120,
            20 + r.nextDouble() * 120,
            3 + r.nextDouble() * 9,
            r.nextBool() ? Colors.white : d,
            .10 + r.nextDouble() * .12,
            sy: .35,
          );
        }
      }
    } else if (kind == 'lava') {
      blot(60, const Color(0xFF4A2418), 5, 22, .6);
      final crack = Paint()
        ..color = b
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 26; i++) {
        var px = r.nextDouble() * 160;
        var py = r.nextDouble() * 160;
        crack
          ..color = b.withValues(alpha: .85)
          ..strokeWidth = .6 + r.nextDouble() * 1.8;
        final path = Path()..moveTo(px, py);
        for (var n = 0; n < 6; n++) {
          px += (r.nextDouble() - .5) * 24;
          py += (r.nextDouble() - .5) * 24;
          path.lineTo(px, py);
        }
        x.drawPath(path, crack);
      }
      blot(14, d, 2, 7, .7);
    } else {
      if (kind != 'rock') {
        final land = kind == 'ocean' ? 14 : 60;
        for (var i = 0; i < 9; i++) {
          final px = r.nextDouble() * 160;
          final py = r.nextDouble() * 160;
          for (var n = 0; n < land / 5; n++) {
            _soft(
              x,
              px + _gz(r) * 34,
              py + _gz(r) * 26,
              4 + r.nextDouble() * 12,
              r.nextDouble() < .65 ? b : d,
              .92,
            );
          }
        }
      }
      blot(120, d, 1, 5, .3);
      blot(60, b, 1, 6, .2);
      if (kind == 'rock' || kind == 'desert') {
        for (var i = 0; i < 34; i++) {
          final px = r.nextDouble() * 160;
          final py = r.nextDouble() * 160;
          final q = 1.5 + r.nextDouble() * r.nextDouble() * 13;
          x.drawCircle(Offset(px, py), q,
              Paint()..color = const Color(0xFF1D1712).withValues(alpha: .45));
          x.drawArc(
            Rect.fromCircle(center: Offset(px, py), radius: q),
            .2,
            2.4,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = const Color(0xFFE8DDCC),
          );
        }
      }
      if (kind == 'terra' || kind == 'ocean') {
        blot(34, Colors.white, 5, 18, .55, .32);
        _soft(x, 80, 2, 36, const Color(0xFFF4FBFF), 1, sy: .4);
        _soft(x, 80, 158, 30, const Color(0xFFF4FBFF), 1, sy: .4);
      }
    }
    // Fine surface mottling so textures hold up at close zoom.
    for (var i = 0; i < 110; i++) {
      final px = r.nextDouble() * 160;
      final py = r.nextDouble() * 160;
      _soft(
        x,
        px,
        py,
        1.0 + r.nextDouble() * 3.6,
        r.nextDouble() < .5 ? Colors.white : Colors.black,
        .035 + r.nextDouble() * .05,
      );
    }
    x.restore();
  });
}

ui.Picture buildShadePicture(int size) {
  return _record(size, (x) {
    final s = size / 160.0;
    x.scale(s, s);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(122, 70),
        128,
        [
          Colors.white.withValues(alpha: .2),
          Colors.transparent,
          const Color(0x8800000A),
          const Color(0xF500000A),
        ],
        [0, .32, .62, 1],
      );
    x.drawCircle(const Offset(80, 80), 80.5, paint);
  });
}

// ---------------------------------------------------------------------------
// Sky
// ---------------------------------------------------------------------------

ui.Picture buildSkyPicture(int size) {
  return _record(size, (x) {
    final s = size / 1024.0;
    x.scale(s, s);
    final r = math.Random(4242);
    const colors = [
      Color(0xFF9BB8FF),
      Color(0xFFCAD8FF),
      Color(0xFFFFFFFF),
      Color(0xFFFFF1D6),
      Color(0xFFFFD2A1),
      Color(0xFFFFAD6E),
    ];
    double band(double px) => 512 + math.sin(px / 1024 * _tau) * 150;

    for (var i = 0; i < 110; i++) {
      final px = r.nextDouble() * 1024;
      _soft(
          x,
          px,
          band(px) + _gz(r) * 90,
          30 + r.nextDouble() * 70,
          r.nextDouble() < .5
              ? const Color(0xFF3B2F6B)
              : const Color(0xFF6B4A3A),
          .09);
    }
    final paint = Paint();
    for (var i = 0; i < 5200; i++) {
      final px = r.nextDouble() * 1024;
      paint.color =
          colors[(r.nextDouble() * colors.length).floor() % colors.length]
              .withValues(alpha: .1 + .45 * r.nextDouble());
      final y = (band(px) + _gz(r) * 170 + 1024) % 1024;
      x.drawRect(Rect.fromLTWH(px, y, .8, .8), paint);
    }
    for (var i = 0; i < 1400; i++) {
      paint.color =
          colors[(r.nextDouble() * colors.length).floor() % colors.length]
              .withValues(alpha: .15 + .7 * r.nextDouble() * r.nextDouble());
      final w = .6 + r.nextDouble() * r.nextDouble() * 1.6;
      x.drawRect(
          Rect.fromLTWH(r.nextDouble() * 1024, r.nextDouble() * 1024, w, w),
          paint);
    }
    for (var i = 0; i < 70; i++) {
      final px = r.nextDouble() * 1024;
      _soft(x, px, band(px) + _gz(r) * 50, 8 + r.nextDouble() * 30,
          Colors.black, .35,
          sy: .45, rot: r.nextDouble());
    }
    for (var i = 0; i < 26; i++) {
      final px = r.nextDouble() * 1024;
      final py = r.nextDouble() * 1024;
      _soft(x, px, py, 5 + r.nextDouble() * 9, const Color(0xFFB9C4FF), .3,
          sy: .3, rot: r.nextDouble() * 3);
      _soft(x, px, py, 2, const Color(0xFFFFF1D6), .8);
    }
  });
}

int hashString(String s) {
  var h = 7;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return h;
}
