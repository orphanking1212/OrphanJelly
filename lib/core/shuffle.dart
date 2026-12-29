/// A new order for the rows of titles at every start, and after a long break.
/// Within one visit the order stays, so nothing moves while somebody looks.
/// The TV and Roku apps do the same (tv/src/shuffle.ts, oj_watch.brs).
library;

import 'dart:math';

class Shuffle {
  static int seed = Random().nextInt(1 << 30);
  static void again() => seed = Random().nextInt(1 << 30);

  static int _score(String id) {
    var h = seed ^ 0x811c9dc5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    // Ids that differ only at the end must still land far apart.
    h ^= h >> 15;
    h = (h * 0x2c1b3c6d) & 0xffffffff;
    return h ^ (h >> 12);
  }

  /// [row] gives every row an order of its own, else the same titles would
  /// follow each other in all of them.
  static List<T> of<T>(Iterable<T> list, String Function(T) id,
      [String row = '']) {
    final scored = [for (final x in list) (_score('$row${id(x)}'), x)];
    scored.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final s in scored) s.$2];
  }
}
