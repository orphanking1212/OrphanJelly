import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:orphanjelly/core/universe/universe_engine.dart';
import 'package:orphanjelly/core/universe/universe_models.dart';
import 'package:orphanjelly/ui/universe/universe_canvas.dart';
import 'package:orphanjelly/ui/universe/universe_map_controller.dart';
import 'package:orphanjelly/ui/universe/universe_sprites.dart';

UniverseItem _movie(String name, int year, {bool played = false}) =>
    UniverseItem(
      id: name,
      name: name,
      type: 'Movie',
      year: year,
      premiereDate: DateTime(year, 6, 1),
      genres: const ['Science Fiction', 'Action'],
      played: played,
    );

UniverseSource _source() => UniverseSource(
      boxes: [
        UniverseBox(
          id: 'b1',
          name: 'Iron Man Collection',
          items: [
            _movie('Iron Man', 2008),
            _movie('Iron Man 2', 2010),
            _movie('Iron Man 3', 2013, played: true),
          ],
        ),
        UniverseBox(
          id: 'b2',
          name: 'The Matrix Collection',
          items: [
            _movie('The Matrix', 1999),
            _movie('The Matrix Reloaded', 2003),
          ],
        ),
      ],
      library: [
        _movie('Iron Man', 2008),
        _movie('Iron Man 2', 2010),
        _movie('Iron Man 3', 2013, played: true),
        _movie('Spider-Man', 2002),
        _movie('Spider-Man 2', 2004),
      ],
    );

void main() {
  test('every procedural galaxy style renders a picture', () {
    for (final style in galaxyStyles) {
      final spec = GalaxySpriteSpec(
        style: style,
        arms: 4,
        hash: style.hashCode,
        c1: const Color(0xFF0891B2),
        c2: const Color(0xFF04202B),
        c3: const Color(0xFF67E8F9),
      );
      final picture = buildGalaxyPicture(spec, 256);
      picture.dispose();
    }
    for (var i = 0; i < spectralTypes.length; i++) {
      buildSunPicture(i, 64).dispose();
    }
    for (final kind in worldKinds) {
      buildTexturePicture(kind, 0, 80).dispose();
    }
    buildShadePicture(80).dispose();
    buildSkyPicture(256).dispose();
  });

  testWidgets('map lays out galaxies, hit tests and repaints', (tester) async {
    final engine = UniverseEngine(_source(), UniverseOverrides())..compute();
    final sprites = UniverseSpriteStore();
    addTearDown(sprites.dispose);
    final map = UniverseMapController(engine: engine, sprites: sprites);
    expect(map.galaxies, isNotEmpty);
    expect(map.links, isNotEmpty);

    HitTarget? tapped;
    await tester.binding.setSurfaceSize(const Size(800, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repaint = ValueNotifier<int>(0);
    addTearDown(repaint.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UniverseMapView(
          map: map,
          repaint: repaint,
          onTap: (hit) => tapped = hit,
          onHoverChanged: () {},
        ),
      ),
    ));
    await tester.pump();

    expect(map.size.width, greaterThan(0));
    final galaxy = map.galaxies.first;
    final center = map.worldToScreen(galaxy.x, galaxy.y);
    final hit = map.hitTest(center);
    expect(hit, isNotNull);

    map.selectGalaxy(galaxy);
    expect(map.selGalaxy, galaxy);
    map.tick(.016);
    repaint.value++;
    await tester.pump();

    await tester.tapAt(center);
    await tester.pump();
    expect(tapped, isNotNull);

    // Zooming and panning keep the camera finite.
    map.zoomAt(const Offset(400, 300), 2);
    map.panBy(const Offset(20, -10));
    expect(map.camZ.isFinite, isTrue);
    expect(map.camX.isFinite, isTrue);

    map.up();
    expect(map.selGalaxy, isNull);
    map.resetView();
    map.tick(.016);
    await tester.pump();
  });

  testWidgets('deep zoom stays bounded and renders without overlays',
      (tester) async {
    final engine = UniverseEngine(_source(), UniverseOverrides())..compute();
    final sprites = UniverseSpriteStore();
    addTearDown(sprites.dispose);
    final map = UniverseMapController(engine: engine, sprites: sprites);
    await tester.binding.setSurfaceSize(const Size(800, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repaint = ValueNotifier<int>(0);
    addTearDown(repaint.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UniverseMapView(
          map: map,
          repaint: repaint,
          onTap: (_) {},
          onHoverChanged: () {},
        ),
      ),
    ));
    await tester.pump();

    final galaxy = map.galaxies.first;
    final system = galaxy.systems.firstWhere((s) => s.arc.items.isNotEmpty);
    map.selectPlanet(system, 0);
    for (var i = 0; i < 20; i++) {
      map.tick(.5);
    }
    final selected = map.selectionPosition();
    expect(selected.$1.isFinite, isTrue);
    expect(selected.$2.isFinite, isTrue);
    expect(selected.$3, lessThanOrEqualTo(900));

    // Push past the close-zoom cap and make sure the focused planet is still
    // centered, hit-testable and painted without throwing.
    map.zoomAt(map.center, 100);
    expect(map.camZ, lessThanOrEqualTo(900.0));
    repaint.value++;
    await tester.pump();
    expect(tester.takeException(), isNull);

    final hit = map.hitTest(map.center);
    expect(hit?.kind, 'p');
    expect(hit?.planet, 0);

    // Orbiting and repainting at extreme zoom remains stable.
    map.selectPlanet(system, 0);
    for (var i = 0; i < 10; i++) {
      map.tick(.1);
      repaint.value++;
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
    expect(map.camZ.isFinite, isTrue);
    expect(map.camX.isFinite, isTrue);
    expect(map.camY.isFinite, isTrue);
  });
}
