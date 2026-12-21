import 'package:flutter_test/flutter_test.dart';

import 'package:orphanjelly/core/universe/universe_engine.dart';
import 'package:orphanjelly/core/universe/universe_models.dart';

UniverseItem movie(
  String name,
  int year, {
  List<String> genres = const ['Action'],
  bool played = false,
}) =>
    UniverseItem(
      id: name,
      name: name,
      type: 'Movie',
      year: year,
      premiereDate: DateTime(year, 6, 1),
      genres: genres,
      played: played,
    );

void main() {
  final ironMan = movie('Iron Man', 2008, genres: ['Action', 'Science Fiction']);
  final ironMan2 =
      movie('Iron Man 2', 2010, genres: ['Action', 'Science Fiction']);
  final ironMan3 =
      movie('Iron Man 3', 2013, genres: ['Action', 'Science Fiction'], played: true);
  final homecoming =
      movie('Spider-Man: Homecoming', 2017, genres: ['Action', 'Science Fiction']);
  final matrix = movie('The Matrix', 1999, genres: ['Science Fiction']);
  final matrix2 = movie('The Matrix Reloaded', 2003, genres: ['Science Fiction']);
  final hangover = movie('The Hangover', 2009, genres: ['Comedy']);
  final anchorman = movie('Anchorman', 2004, genres: ['Comedy']);
  final dumb = movie('Dumb and Dumber', 1994, genres: ['Comedy']);

  UniverseSource source() => UniverseSource(
        boxes: [
          UniverseBox(
            id: 'box1',
            name: 'Iron Man Collection',
            items: [ironMan, ironMan2, ironMan3],
          ),
          UniverseBox(
            id: 'box2',
            name: 'The Matrix Collection',
            items: [matrix, matrix2],
          ),
        ],
        extra: [
          UniverseExtra(
            rule: 'Marvel Universe',
            items: [ironMan, ironMan2, ironMan3, homecoming],
          ),
        ],
        library: [
          ironMan,
          ironMan2,
          ironMan3,
          homecoming,
          matrix,
          matrix2,
          hangover,
          anchorman,
          dumb,
        ],
      );

  test('groups collections into galaxies and merges franchise sweeps', () {
    final engine = UniverseEngine(source(), UniverseOverrides());
    engine.compute();
    final names = engine.model.map((u) => u.name).toSet();
    expect(names, contains('Marvel Universe'));
    expect(names, contains('The Matrix'));
    expect(names, contains('The Laughing Cluster'));

    final marvel = engine.model.firstWhere((u) => u.key == 'Marvel Universe');
    expect(marvel.count, 4);
    expect(marvel.arcs.any((a) => a.name == 'Marvel Cinematic Universe'), isTrue);

    final matrixGalaxy = engine.model.firstWhere((u) => u.key == 'The Matrix');
    expect(matrixGalaxy.count, 2);
    expect(matrixGalaxy.prog, 0);
  });

  test('chronology follows the built-in timeline', () {
    final engine = UniverseEngine(source(), UniverseOverrides());
    engine.compute();
    final marvel = engine.model.firstWhere((u) => u.key == 'Marvel Universe');
    final chrono = engine.chrono(marvel);
    expect(chrono.known, isTrue);
    expect(chrono.table, isTrue);
    final order = chrono.items.map((i) => i.name).toList();
    expect(order.indexOf('Iron Man'), lessThan(order.indexOf('Iron Man 2')));
    expect(order.indexOf('Iron Man 2'), lessThan(order.indexOf('Iron Man 3')));
    expect(order.indexOf('Iron Man 3'),
        lessThan(order.indexOf('Spider-Man: Homecoming')));
  });

  test('custom order, renames, hides and moves are honoured', () {
    final overrides = UniverseOverrides();
    final engine = UniverseEngine(source(), overrides);
    engine.compute();
    final marvel = engine.model.firstWhere((u) => u.key == 'Marvel Universe');
    final chrono = engine.chrono(marvel);
    final last = chrono.items.last.key;
    engine.moveChrono(marvel, chrono.items.length - 1, -1);
    final custom = engine.chrono(marvel);
    expect(custom.custom, isTrue);
    expect(custom.items[chrono.items.length - 2].key, last);

    overrides.names['The Matrix'] = 'Matrix Galaxy';
    overrides.hidden.add('Comedy Cluster');
    engine.compute();
    expect(engine.model.firstWhere((u) => u.key == 'The Matrix').name,
        'Matrix Galaxy');
    expect(engine.visible.any((u) => u.key == 'Comedy Cluster'), isFalse);
  });

  test('stand-alone titles are grouped by genre and decade', () {
    final engine = UniverseEngine(source(), UniverseOverrides());
    engine.compute();
    final comedy = engine.model.firstWhere((u) => u.key == 'Comedy Cluster');
    expect(comedy.count, 3);
    expect(comedy.arcs, isNotEmpty);
  });
}
