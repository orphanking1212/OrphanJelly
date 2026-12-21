/// Geometry, camera and hit testing for the Universe Map.
///
/// The original custom page placed galaxies with a golden-angle spiral and
/// scattered systems along their arms. This file reproduces that layout so the
/// native map feels the same: the same galaxy ordering, styles, tilts and
/// planet orbits.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/universe/universe_engine.dart';
import '../../core/universe/universe_models.dart';
import '../../core/universe/universe_rules.dart';
import 'universe_sprites.dart';

const double kTau = 6.283185307179586;

double smooth(double a, double b, double v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

double _gz(math.Random r) =>
    (r.nextDouble() + r.nextDouble() + r.nextDouble() - 1.5) / 1.5;

class GalaxyNode {
  final Universe universe;
  final int index;
  final int hash;
  final String style;
  final int arms;
  final double x;
  final double y;
  final double r;
  final double phi;
  final double tilt;
  final double om;
  final WorldColors colors;

  GalaxyNode({
    required this.universe,
    required this.index,
    required this.hash,
    required this.style,
    required this.arms,
    required this.x,
    required this.y,
    required this.r,
    required this.phi,
    required this.tilt,
    required this.om,
    required this.colors,
  });

  List<SystemNode>? _systems;
  List<SystemNode> get systems => _systems ??= _layoutSystems(this);
}

class SystemNode {
  final GalaxyNode galaxy;
  final UniverseArc arc;
  final int index;
  final double lx;
  final double ly;
  final double sr;
  final int parent;
  SystemNode({
    required this.galaxy,
    required this.arc,
    required this.index,
    required this.lx,
    required this.ly,
    required this.sr,
    required this.parent,
  });
}

class GalaxyLink {
  final GalaxyNode a;
  final GalaxyNode b;
  final double phase;
  const GalaxyLink(this.a, this.b, this.phase);
}

class PlanetPos {
  final double r;
  final double a;
  final double pr;
  const PlanetPos(this.r, this.a, this.pr);
}

class HitTarget {
  final String kind; // p | s | g
  final GalaxyNode? galaxy;
  final SystemNode? system;
  final int planet;
  const HitTarget({
    required this.kind,
    this.galaxy,
    this.system,
    this.planet = -1,
  });
}

class SkyStar {
  final double x;
  final double y;
  final double z;
  final double hue;
  final double phase;
  const SkyStar(this.x, this.y, this.z, this.hue, this.phase);
}

List<SkyStar> _makeSkyStars() {
  final r = math.Random(7);
  const List<double> hues = [190, 215, 265, 290, 320, 45, 170];
  return List.generate(260, (_) {
    return SkyStar(
      r.nextDouble(),
      r.nextDouble(),
      r.nextDouble() * .9 + .1,
      hues[r.nextInt(hues.length)],
      r.nextDouble() * 6.3,
    );
  });
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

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
  final th = arm * kTau / arms + (windFactors[style] ?? 2.5) * math.log(d / .1);
  return [d * math.cos(th), d * math.sin(th)];
}

List<List<double>> _blobsFor(int hash) {
  final r = math.Random(hash ^ 9);
  return List.generate(5 + hash % 3, (_) {
    final a = r.nextDouble() * kTau;
    final d = .55 * math.sqrt(r.nextDouble());
    return [d * math.cos(a), d * math.sin(a), .14 + .18 * r.nextDouble()];
  });
}

List<double> _candidatePoint(
    String style, math.Random r, List<List<double>> blobs) {
  List<double> disc(double a, double b, [double sy = 1]) {
    final th = r.nextDouble() * kTau;
    final d = a + (b - a) * math.sqrt(r.nextDouble());
    return [d * math.cos(th), d * math.sin(th) * sy];
  }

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
      final a = r.nextDouble() * kTau;
      final d = .9 * math.pow(r.nextDouble(), .8).toDouble();
      return [d * math.cos(a), d * math.sin(a)];
    case 'collision':
      if (r.nextDouble() < .35) {
        final s = r.nextDouble() < .5 ? -1.0 : 1.0;
        final p = disc(0, .28);
        return [s * .4 + p[0], -s * .1 + p[1]];
      }
      final s = r.nextDouble() < .5 ? -1.0 : 1.0;
      final t = .15 + .85 * r.nextDouble();
      return [
        s * (.4 + .5 * t) + .05 * _gz(r),
        s * (-.1 + .6 * t * (1 - .3 * t)) + .05 * _gz(r),
      ];
    default:
      return disc(.2, .9, .7);
  }
}

List<List<double>> _layoutSystemPoints(GalaxyNode g, int n) {
  final r = math.Random(g.hash ^ 77);
  final out = <List<double>>[];
  if (armedStyles.contains(g.style)) {
    final per = (n / g.arms).ceil();
    for (var j = 0; j < n; j++) {
      final t = ((j % per) + 1) / (per + 1) * .78 + .18;
      out.add(armPosition(g.style, g.arms, (j / per).floor(), t));
    }
    return out;
  }
  final blobs = _blobsFor(g.hash);
  for (var j = 0; j < n; j++) {
    List<double>? best;
    var bestDistance = -1.0;
    for (var c = 0; c < 16; c++) {
      final p = _candidatePoint(g.style, r, blobs);
      var min = out.isEmpty ? 1e9 : 1e9;
      for (final o in out) {
        min = math.min(min, _hypot(p[0] - o[0], p[1] - o[1]));
      }
      if (min > bestDistance) {
        bestDistance = min;
        best = p;
      }
    }
    out.add(best ?? [0, 0]);
  }
  return out;
}

List<SystemNode> _layoutSystems(GalaxyNode g) {
  final arcs = g.universe.arcs.where((a) => a.src != 'all').toList();
  final points = _layoutSystemPoints(g, arcs.length);
  final per = armedStyles.contains(g.style) ? (arcs.length / g.arms).ceil() : 1;
  final list = <SystemNode>[];
  for (var j = 0; j < arcs.length; j++) {
    final p = points[j];
    var parent = -1;
    if (armedStyles.contains(g.style)) {
      parent = j % per != 0 ? j - 1 : -1;
    } else {
      var best = -1;
      var bestDistance = _hypot(p[0], p[1]) * 1.15;
      for (var i = 0; i < j; i++) {
        final d = _hypot(p[0] - points[i][0], p[1] - points[i][1]);
        if (d < bestDistance) {
          bestDistance = d;
          best = i;
        }
      }
      parent = best;
    }
    list.add(SystemNode(
      galaxy: g,
      arc: arcs[j],
      index: j,
      lx: g.r * p[0],
      ly: g.r * p[1],
      sr: (g.r * .075).clamp(4.5, 8.5),
      parent: parent,
    ));
  }
  return list;
}

List<GalaxyNode> buildGalaxies(UniverseEngine engine) {
  final visible = engine.visible.toList()
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
  final maxCount = visible.fold<int>(1, (m, u) => math.max(m, u.count));
  final out = <GalaxyNode>[];
  for (var i = 0; i < visible.length; i++) {
    final u = visible[i];
    final h = hashOf(u.key);
    final angle = i * 2.39996 + (h % 100) / 250;
    final radius = i == 0 ? 0.0 : 200 * math.sqrt(i) + h % 41;
    final style =
        galaxyStyles[(i * 4 + h % galaxyStyles.length) % galaxyStyles.length];
    final arms = switch (style) {
      'barred' || 'ringbar' => 2,
      'flocculent' => 6,
      'pinwheel' => 5,
      _ => math.max(2, math.min(u.arcs.length, 5)),
    };
    final isTheme = universeThemes.any((t) => t.label == u.key);
    out.add(GalaxyNode(
      universe: u,
      index: i,
      hash: h,
      style: style,
      arms: arms,
      x: radius * math.cos(angle),
      y: radius * math.sin(angle) * .86,
      r: 60 + 55 * math.sqrt(u.count / maxCount),
      phi: (h % 628) / 100,
      tilt: .5 + (h % 35) / 100,
      om: (h % 2 == 1 ? 1 : -1) * (.6 + (h % 5) / 10),
      colors: engine.worldOf(isTheme ? u.key : u.name),
    ));
  }
  return out;
}

double layoutExtent(List<GalaxyNode> galaxies) {
  var ext = 300.0;
  for (final g in galaxies) {
    ext = math.max(ext, _hypot(g.x, g.y) + g.r * 1.3);
  }
  return ext;
}

List<GalaxyLink> buildLinks(List<GalaxyNode> galaxies) {
  final links = <GalaxyLink>[];
  final seen = <String>{};
  void add(int i, int j) {
    if (i == j) return;
    final key = i < j ? '$i-$j' : '$j-$i';
    if (!seen.add(key)) return;
    links.add(GalaxyLink(
      galaxies[i],
      galaxies[j],
      ((galaxies[i].hash + galaxies[j].hash) % 1000) / 1000,
    ));
  }

  for (var i = 0; i < galaxies.length; i++) {
    var nearest = -1;
    var nearestDistance = double.infinity;
    var earlier = -1;
    var earlierDistance = double.infinity;
    for (var j = 0; j < galaxies.length; j++) {
      if (j == i) continue;
      final d = math.pow(galaxies[j].x - galaxies[i].x, 2) +
          math.pow(galaxies[j].y - galaxies[i].y, 2);
      if (d < nearestDistance) {
        nearestDistance = d.toDouble();
        nearest = j;
      }
      if (j < i && d < earlierDistance) {
        earlierDistance = d.toDouble();
        earlier = j;
      }
    }
    if (earlier >= 0) add(i, earlier);
    if (nearest >= 0) add(i, nearest);
  }
  return links;
}

double galaxyTilt(GalaxyNode g, double screenRadius) =>
    g.tilt + (1 - g.tilt) * smooth(30, 150, screenRadius);

Offset galaxyWorld(
    GalaxyNode g, double lx, double ly, double screenRadius, double time) {
  final te = galaxyTilt(g, screenRadius);
  final a = g.phi + time * g.om * .012;
  final c = math.cos(a);
  final s = math.sin(a);
  final yy = ly * te;
  return Offset(g.x + lx * c - yy * s, g.y + lx * s + yy * c);
}

PlanetPos planetPos(SystemNode s, int j, int m, double orbitTime) {
  final k = (m / 6).ceil();
  final kk = j ~/ 6;
  final i = j % 6;
  final c = math.min(6, m - kk * 6);
  final rk = k > 1 ? .34 + .6 * kk / (k - 1) : .55;
  final a = kTau * i / c +
      kk * .9 +
      orbitTime * (kk % 2 == 1 ? -1 : 1) * .08 / (1 + kk * .5);
  final pr = s.sr * math.min(.11, k > 1 ? .27 / (k - 1) : .2);
  return PlanetPos(s.sr * rk, a, pr);
}

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------

class UniverseMapController {
  UniverseMapController({
    required this.engine,
    required this.sprites,
    this.reduceMotion = false,
  }) {
    rebuild();
    sprites.prepareBasics();
  }

  UniverseEngine engine;
  final UniverseSpriteStore sprites;
  final bool reduceMotion;

  List<GalaxyNode> galaxies = <GalaxyNode>[];
  List<GalaxyLink> links = <GalaxyLink>[];
  final List<SkyStar> skyStars = _makeSkyStars();
  double ext = 1000;
  double fitZ = .3;

  Size size = Size.zero;
  bool _sized = false;

  double camX = 0;
  double camY = 0;
  double camZ = .3;
  double targetX = 0;
  double targetY = 0;
  double targetZ = .3;
  bool follow = false;

  double time = 0;
  double orbit = 0;

  GalaxyNode? selGalaxy;
  SystemNode? selSystem;
  int? selPlanet;
  bool timelineView = false;

  HitTarget? hover;
  Offset hoverPosition = Offset.zero;

  void rebuild() {
    galaxies = buildGalaxies(engine);
    ext = layoutExtent(galaxies);
    links = buildLinks(galaxies);
    if (size != Size.zero) {
      fitZ = math.min(size.width, size.height) / (2 * ext * 1.08);
    }
    // Keep a selection pointing at the rebuilt node with the same key.
    final key = selGalaxy?.universe.key;
    if (key != null) {
      final match = galaxies.where((g) => g.universe.key == key).firstOrNull;
      if (match == null) {
        selGalaxy = null;
        selSystem = null;
        selPlanet = null;
      } else {
        selGalaxy = match;
        final arcKey = selSystem?.arc.key;
        if (arcKey != null) {
          final sys =
              match.systems.where((s) => s.arc.key == arcKey).firstOrNull;
          selSystem = sys;
          if (sys == null) selPlanet = null;
        }
      }
    }
  }

  void setViewport(Size value) {
    final first = !_sized;
    final oldFit = fitZ;
    size = value;
    if (value.isEmpty) return;
    fitZ = math.min(value.width, value.height) / (2 * ext * 1.08);
    if (first) {
      camX = targetX = 0;
      camY = targetY = 0;
      camZ = targetZ = fitZ;
      _sized = true;
    } else if ((camZ - oldFit).abs() < .001) {
      camZ = targetZ = fitZ;
      camX = targetX = 0;
      camY = targetY = 0;
    }
  }

  Offset worldToScreen(double wx, double wy) => Offset(
        size.width / 2 + (wx - camX) * camZ,
        size.height / 2 + (wy - camY) * camZ,
      );

  Offset get center => Offset(size.width / 2, size.height / 2);

  // ---- selection ----

  void selectGalaxy(GalaxyNode? g) {
    selGalaxy = g;
    selSystem = null;
    selPlanet = null;
    timelineView = false;
    _focusSelection();
  }

  void selectSystem(SystemNode s) {
    selGalaxy = s.galaxy;
    selSystem = s;
    selPlanet = null;
    timelineView = false;
    _focusSelection();
  }

  void selectPlanet(SystemNode s, int p) {
    selGalaxy = s.galaxy;
    selSystem = s;
    selPlanet = p;
    timelineView = false;
    _focusSelection();
  }

  void openTimeline() {
    if (selGalaxy == null) return;
    timelineView = true;
    selSystem = null;
    selPlanet = null;
    _focusSelection();
  }

  void closeTimeline() {
    timelineView = false;
    _focusSelection();
  }

  void up() {
    if (timelineView) {
      timelineView = false;
    } else if (selPlanet != null) {
      selPlanet = null;
    } else if (selSystem != null) {
      selSystem = null;
    } else {
      selGalaxy = null;
    }
    _focusSelection();
  }

  void resetView() {
    selGalaxy = null;
    selSystem = null;
    selPlanet = null;
    timelineView = false;
    follow = true;
    targetX = 0;
    targetY = 0;
    targetZ = fitZ;
  }

  void _focusSelection() {
    follow = true;
    final pos = selectionPosition();
    targetX = pos.$1;
    targetY = pos.$2;
    targetZ = pos.$3;
  }

  /// (worldX, worldY, zoom) for the current selection.
  (double, double, double) selectionPosition() {
    final g = selGalaxy;
    final m = math.min(size.width, size.height);
    if (g == null) return (0, 0, fitZ);
    if (selSystem == null) return (g.x, g.y, m * .44 / g.r);
    final s = selSystem!;
    final w = galaxyWorld(g, s.lx, s.ly, 1e9, time);
    if (selPlanet == null) {
      return (w.dx, w.dy, m * .4 / (s.sr * 1.1));
    }
    final o = planetPos(s, selPlanet!, s.arc.items.length, orbit);
    return (
      w.dx + math.cos(o.a) * o.r,
      w.dy + math.sin(o.a) * o.r,
      math.min(900, m * .13 / o.pr),
    );
  }

  // ---- camera ----

  void zoomAt(Offset local, double factor) {
    if (size.isEmpty) return;
    final z2 = (camZ * factor).clamp(fitZ * .4, 900.0);
    final c = center;
    final wx = (local.dx - c.dx) / camZ + camX;
    final wy = (local.dy - c.dy) / camZ + camY;
    camZ = z2;
    camX = wx - (local.dx - c.dx) / z2;
    camY = wy - (local.dy - c.dy) / z2;
    targetX = camX;
    targetY = camY;
    targetZ = camZ;
    follow = false;
  }

  void panBy(Offset delta) {
    if (camZ <= 0) return;
    camX -= delta.dx / camZ;
    camY -= delta.dy / camZ;
    targetX = camX;
    targetY = camY;
    targetZ = camZ;
    follow = false;
  }

  void tick(double dt) {
    if (!reduceMotion) {
      time += dt;
      if (selPlanet == null) orbit += dt;
    }
    if (!follow) return;
    // Matches the original page: keep tracking the selection as galaxies
    // rotate and planets orbit, otherwise deep zoom drifts off target.
    final pos = selectionPosition();
    targetX = pos.$1;
    targetY = pos.$2;
    targetZ = pos.$3;
    final ep = 1 - math.exp(-dt * 8);
    final ez = 1 - math.exp(-dt * 3.2);
    camX += (targetX - camX) * ep;
    camY += (targetY - camY) * ep;
    if (camZ > 0 && targetZ > 0) {
      camZ *= math.pow(targetZ / camZ, ez);
    }
  }

  // ---- hit testing ----

  Offset? systemScreen(SystemNode s, double screenRadius) {
    final g = s.galaxy;
    final w = galaxyWorld(g, s.lx, s.ly, screenRadius, time);
    return worldToScreen(w.dx, w.dy);
  }

  Offset? planetScreen(SystemNode s, int j, double screenRadius) {
    final base = systemScreen(s, screenRadius);
    if (base == null) return null;
    final o = planetPos(s, j, s.arc.items.length, orbit);
    return Offset(
      base.dx + math.cos(o.a) * o.r * camZ,
      base.dy + math.sin(o.a) * o.r * camZ,
    );
  }

  HitTarget? hitTest(Offset p) {
    // Planets first, then systems, then whole galaxies.
    for (final g in galaxies) {
      final rs = g.r * camZ;
      final d = smooth(34, 80, rs);
      if (d <= .02) continue;
      for (final s in g.systems) {
        final star = systemScreen(s, rs);
        if (star == null) continue;
        final r = s.sr * camZ;
        final pd = smooth(14, 34, r);
        if (pd <= .02) continue;
        final m = s.arc.items.length;
        for (var j = 0; j < m; j++) {
          final o = planetPos(s, j, m, orbit);
          final px = star.dx + math.cos(o.a) * o.r * camZ;
          final py = star.dy + math.sin(o.a) * o.r * camZ;
          final pr = o.pr * camZ;
          final hit = math.max(pr + 8, 16.0);
          if (_hypot(p.dx - px, p.dy - py) <= hit) {
            return HitTarget(kind: 'p', galaxy: g, system: s, planet: j);
          }
        }
      }
    }
    for (final g in galaxies) {
      final rs = g.r * camZ;
      final d = smooth(34, 80, rs);
      if (d <= .02) continue;
      for (final s in g.systems) {
        final star = systemScreen(s, rs);
        if (star == null) continue;
        final r = s.sr * camZ;
        final pd = smooth(14, 34, r);
        final hit = math.max(13.0, pd > .3 ? r * .2 : r * 1.2);
        if (_hypot(p.dx - star.dx, p.dy - star.dy) <= hit) {
          return HitTarget(kind: 's', galaxy: g, system: s);
        }
      }
    }
    HitTarget? best;
    var bestDistance = double.infinity;
    for (final g in galaxies) {
      final c = worldToScreen(g.x, g.y);
      final rs = g.r * camZ;
      final hit = math.max(16.0, rs * .8);
      final d = _hypot(p.dx - c.dx, p.dy - c.dy);
      if (d <= hit && d < bestDistance) {
        bestDistance = d;
        best = HitTarget(kind: 'g', galaxy: g);
      }
    }
    return best;
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    for (final e in this) {
      return e;
    }
    return null;
  }
}
