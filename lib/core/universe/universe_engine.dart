/// The grouping engine behind the Universe Map. Turns collections, playlists
/// and the raw library into galaxies, systems and chronological order.
library;

import 'dart:math' as math;

import 'universe_models.dart';
import 'universe_rules.dart';

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    for (final e in this) {
      return e;
    }
    return null;
  }
}

class _PlainBox {
  final UniverseBox box;
  final List<String> tokens;
  _PlainBox(this.box, this.tokens);
}

class _Candidate {
  final Universe universe;
  final UniverseArc? arc;
  final List<String> tokens;
  _Candidate(this.universe, this.arc, this.tokens);
}

class UniverseEngine {
  UniverseSource source;
  UniverseOverrides overrides;
  final List<Universe> model = <Universe>[];

  UniverseEngine(this.source, this.overrides);

  List<Universe> get visible =>
      model.where((u) => !u.hidden).toList(growable: false);

  Universe? universeFor(String key) {
    for (final u in model) {
      if (u.key == key) return u;
    }
    return null;
  }

  Universe _add(Map<String, Universe> unis, String key) =>
      unis.putIfAbsent(key, () => Universe(key));

  String _findKey(Map<String, Universe> unis, String key) {
    final target = toks(key).join(' ');
    for (final k in unis.keys) {
      if (toks(k).join(' ') == target) return k;
    }
    return key;
  }

  SharedRule? _sharedOf(UniverseBox box) {
    for (final r in sharedRules) {
      if (hitName(r, box.name)) return r;
    }
    SharedRule? best;
    var bestScore = 0.0;
    for (final r in sharedRules) {
      if (box.items.isEmpty) continue;
      final score = box.items.where((i) => hitItem(r, i)).length /
          box.items.length;
      if (score >= .6 && score > bestScore) {
        bestScore = score;
        best = r;
      }
    }
    return best;
  }

  /// The dominant genre, used for stand-alone titles.
  String themeOf(List<UniverseItem> items) {
    final scores = <double>[];
    for (final theme in universeThemes) {
      var score = 0.0;
      for (final item in items) {
        final genres = item.genres;
        final hit = (genres.any(theme.genres.contains) ? 1 : 0) +
            (genres.isNotEmpty && theme.genres.contains(genres.first) ? .5 : 0);
        final weight = switch (theme.id) {
          'anim' => 1.8,
          'horror' => 1.3,
          'doc' => 1.5,
          _ => 1.0,
        };
        score += hit * weight;
      }
      scores.add(score);
    }
    final max = scores.reduce(math.max);
    final index = max > 0 ? scores.indexOf(max) : universeThemes.length - 1;
    return universeThemes[index].label;
  }

  WorldColors worldOf(String name) {
    for (final theme in universeThemes) {
      if (theme.label == name) return _hexColors(theme.colors);
    }
    for (final rule in worldRules) {
      if (rule.re.hasMatch(name)) return _hexColors(rule.colors);
    }
    final h = hashOf(name) % 360;
    return WorldColors(
      _hsl(h.toDouble(), 80, 52),
      _hsl(((h + 50) % 360).toDouble(), 70, 18),
      _hsl(((h + 330) % 360).toDouble(), 90, 76),
    );
  }

  static WorldColors _hexColors(List<String> colors) => WorldColors(
        _hex(colors[0]),
        _hex(colors[1]),
        _hex(colors[2]),
      );

  static int _hex(String s) =>
      0xFF000000 | int.parse(s.replaceFirst('#', ''), radix: 16);

  static int _hsl(double h, double s, double l) {
    final sat = s / 100;
    final light = l / 100;
    final c = (1 - (2 * light - 1).abs()) * sat;
    final x = c * (1 - ((h / 60) % 2 - 1).abs());
    final m = light - c / 2;
    double r, g, b;
    if (h < 60) {
      r = c;
      g = x;
      b = 0;
    } else if (h < 120) {
      r = x;
      g = c;
      b = 0;
    } else if (h < 180) {
      r = 0;
      g = c;
      b = x;
    } else if (h < 240) {
      r = 0;
      g = x;
      b = c;
    } else if (h < 300) {
      r = x;
      g = 0;
      b = c;
    } else {
      r = c;
      g = 0;
      b = x;
    }
    int channel(double v) => ((v + m) * 255).round().clamp(0, 255);
    return 0xFF000000 |
        (channel(r) << 16) |
        (channel(g) << 8) |
        channel(b);
  }

  // -------------------------------------------------------------------------
  // Compute
  // -------------------------------------------------------------------------

  void compute() {
    model.clear();
    final unis = <String, Universe>{};
    final plain = <_PlainBox>[];

    for (final box in source.boxes) {
      if (box.items.isEmpty) continue;
      final rule = _sharedOf(box);
      if (rule != null) {
        _add(unis, rule.name).arcs.add(UniverseArc(
          key: 'b:${box.id}',
          home: rule.name,
          src: 'box',
          name: cleanName(box.name),
          items: [...box.items],
        ));
      } else {
        plain.add(_PlainBox(box, toks(box.name)));
      }
    }

    // Group similarly named collections ("Iron Man Collection" and
    // "Iron Man Trilogy") into one galaxy.
    final parent = List<int>.generate(plain.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    for (var i = 0; i < plain.length; i++) {
      for (var j = i + 1; j < plain.length; j++) {
        if (related(plain[i].tokens, plain[j].tokens)) {
          parent[find(i)] = find(j);
        }
      }
    }

    final groups = <int, List<_PlainBox>>{};
    for (var i = 0; i < plain.length; i++) {
      groups.putIfAbsent(find(i), () => []).add(plain[i]);
    }

    for (final group in groups.values) {
      final sorted = [...group]
        ..sort((a, b) => a.tokens.length.compareTo(b.tokens.length));
      final key = cleanName(sorted.first.box.name);
      final multi = group.length > 1;
      for (final entry in group) {
        final home = _findKey(unis, key);
        _add(unis, home).arcs.add(UniverseArc(
          key: 'b:${entry.box.id}',
          home: home,
          src: 'box',
          name: multi
              ? arcName(entry.box.name, key)
              : cleanName(entry.box.name),
          items: [...entry.box.items],
        ));
      }
    }

    // Franchise sweeps: every title the built-in rules recognise, even when
    // the server has no collection for it.
    for (final extra in source.extra) {
      final seen = <String>{};
      for (final u in unis.values) {
        for (final a in u.arcs) {
          for (final i in a.items) {
            seen.add(i.key);
          }
        }
      }
      final rest = extra.items.where((i) => !seen.contains(i.key)).toList()
        ..sort(byDate);
      if (rest.isEmpty) continue;
      final existing = unis[extra.rule]
          ?.arcs
          .where((a) => a.key == 's:${extra.rule}')
          .firstOrNull;
      if (existing != null) {
        existing.items = [...existing.items, ...rest]..sort(byDate);
      } else {
        _add(unis, extra.rule).arcs.add(UniverseArc(
          key: 's:${extra.rule}',
          home: extra.rule,
          src: 'box',
          name: 'Other titles',
          items: rest,
        ));
      }
    }

    if (overrides.solo && source.library.isNotEmpty) {
      _addStandAlone(unis);
    }

    // Tiny genre galaxies collapse into Drama Drift so the map has no
    // one-title galaxies.
    for (final theme in universeThemes) {
      final u = unis[theme.label];
      if (u == null || theme.id == 'drama') continue;
      final total =
          u.arcs.fold<int>(0, (count, arc) => count + arc.items.length);
      if (total >= 3) continue;
      final drama = _add(unis, 'Drama Drift');
      for (final arc in [...u.arcs]) {
        final existing = drama.arcs
            .where((x) =>
                x.name == arc.name && x.src == 'box' && x.key.startsWith('x'))
            .firstOrNull;
        if (existing != null && arc.key.startsWith('x')) {
          existing.items = [...existing.items, ...arc.items]..sort(byDate);
        } else {
          drama.arcs.add(arc);
        }
      }
      unis.remove(theme.label);
    }

    for (final playlist in source.playlists) {
      final index = playlist.name.indexOf(kArcSeparator);
      final universeName =
          index < 0 ? playlist.name : playlist.name.substring(0, index).trim();
      final arcTitle = index < 0
          ? 'Main'
          : playlist.name
              .substring(index + kArcSeparator.length)
              .trim();
      final target = toks(universeName).join(' ');
      final key =
          unis.keys.where((k) => toks(k).join(' ') == target).firstOrNull ??
              universeName;
      _add(unis, key).arcs.add(UniverseArc(
        key: 'p:${playlist.id}',
        home: key,
        src: 'list',
        name: arcTitle,
        items: [...playlist.items],
      ));
    }

    for (final u in unis.values.toList()) {
      for (final arc in [...u.arcs]) {
        final target = overrides.moves[arc.key];
        if (target != null && target != u.key) {
          u.arcs.remove(arc);
          _add(unis, target).arcs.add(arc);
        }
      }
    }

    // Reorganise franchises into continuities (MCU phases, Star Wars eras...).
    for (final u in unis.values) {
      final table = continuityTables[u.key];
      if (table == null) continue;
      final old = u.arcs.where((a) => a.src == 'box').toList();
      if (old.isEmpty) continue;
      final keep = u.arcs.where((a) => !old.contains(a)).toList();
      final organisation = <String, ({UniverseItem item, Set<String> boxes})>{};
      for (final arc in old) {
        for (final item in arc.items) {
          final entry = organisation.putIfAbsent(
              item.key, () => (item: item, boxes: <String>{}));
          if (arc.key.startsWith('b:')) entry.boxes.add(arc.key.substring(2));
        }
      }
      final output = <String,
          ({List<UniverseItem> items, Set<String> boxes})>{};
      organisation.forEach((_, entry) {
        final n = norm(entry.item.name);
        final y = yearOf(entry.item);
        final rule =
            table.firstWhere((r) => r.test(n, entry.item, y), orElse: () => table.last);
        final out = output.putIfAbsent(
            rule.name, () => (items: <UniverseItem>[], boxes: <String>{}));
        out.items.add(entry.item);
        out.boxes.addAll(entry.boxes);
      });
      u.arcs
        ..clear()
        ..addAll(keep);
      output.forEach((name, out) {
        u.arcs.add(UniverseArc(
          key: 'u:${u.key}:$name',
          home: u.key,
          src: 'box',
          name: name,
          items: [...out.items]..sort(byDate),
          boxes: out.boxes,
        ));
      });
    }

    for (final u in unis.values) {
      if (u.arcs.isEmpty) continue;
      final boxArcs = u.arcs.where((a) => a.src == 'box').toList();
      final isTheme = universeThemes.any((t) => t.label == u.key);
      if (boxArcs.length > 1 && !isTheme) {
        final seen = <String>{};
        final items = <UniverseItem>[];
        for (final arc in boxArcs) {
          for (final item in arc.items) {
            if (seen.add(item.key)) items.add(item);
          }
        }
        u.arcs.add(UniverseArc(
          key: 'all',
          home: u.key,
          src: 'all',
          name: 'Everything, release order',
          items: items..sort(byDate),
        ));
      }

      int firstYear(UniverseArc arc) {
        var min = 9999;
        for (final item in arc.items) {
          final y = yearOf(item);
          if (y > 0 && y < min) min = y;
        }
        return min;
      }

      int rank(UniverseArc arc) =>
          arc.src == 'box' ? 0 : (arc.src == 'all' ? 1 : 2);

      u.arcs.sort((a, b) {
        final r = rank(a) - rank(b);
        return r != 0 ? r : firstYear(a) - firstYear(b);
      });

      final ids = <String, UniverseItem>{};
      for (final arc in u.arcs) {
        if (arc.src == 'all') continue;
        for (final item in arc.items) {
          ids[item.key] = item;
        }
      }

      final galaxy = galaxyNames[u.key];
      for (final arc in u.arcs) {
        final renamed = systemNames['${u.key}|${arc.name}'];
        if (renamed != null) {
          arc.name = renamed;
        } else if (arc.name == 'Other titles') {
          arc.name = 'Tales of ${galaxy ?? u.key}';
        } else if (arc.name == 'Original') {
          arc.name = galaxy ?? u.key;
        } else if (arc.name == u.key && galaxy != null) {
          arc.name = galaxy;
        }
      }

      u.count = ids.length;
      u.name = overrides.names[u.key] ?? galaxyNames[u.key] ?? u.key;
      u.hidden = overrides.hidden.contains(u.key);
      u.prog = u.count == 0
          ? 0
          : ids.values.where((i) => i.played).length / u.count;
      u.hay = ('${u.name} '
              '${u.arcs.map((a) => '${a.name} ${a.items.map((i) => i.title).join(' ')}').join(' ')}')
          .toLowerCase();
      model.add(u);
    }
  }

  void _addStandAlone(Map<String, Universe> unis) {
    final seen = <String>{};
    for (final u in unis.values) {
      for (final a in u.arcs) {
        for (final i in a.items) {
          seen.add(i.key);
        }
      }
    }

    final candidates = <_Candidate>[];
    for (final u in unis.values) {
      if (!universeThemes.any((t) => t.label == u.key)) {
        candidates.add(_Candidate(
          u,
          null,
          toks(galaxyNames[u.key] ?? u.key).where((w) => w != 'the').toList(),
        ));
      }
      for (final arc in u.arcs) {
        if (arc.key.startsWith('b')) {
          candidates.add(_Candidate(
            u,
            arc,
            toks(arc.name).where((w) => w != 'the').toList(),
          ));
        }
      }
    }

    final glued = <String>{};
    final sequence = RegExp(r'^(\d+|ii|iii|iv|v|vi|part|chapter)$');

    for (final item in source.library) {
      if (seen.contains(item.key)) continue;
      final tokens = toks(item.name).where((w) => w != 'the').toList();
      _Candidate? best;
      var bestLength = -1;
      var bestArc = -1;
      for (final candidate in candidates) {
        final ct = candidate.tokens;
        if (ct.isEmpty || ct.length > tokens.length) continue;
        var matches = true;
        for (var j = 0; j < ct.length; j++) {
          if (ct[j] != tokens[j]) {
            matches = false;
            break;
          }
        }
        if (!matches) continue;
        if (isApart(tokens.join(' '))) continue;
        if (!(ct.length >= 2 ||
            tokens.length == ct.length ||
            sequence.hasMatch(tokens[ct.length]))) {
          continue;
        }
        final arcScore = candidate.arc != null ? 1 : 0;
        if (ct.length > bestLength ||
            (ct.length == bestLength && arcScore > bestArc)) {
          best = candidate;
          bestLength = ct.length;
          bestArc = arcScore;
        }
      }
      if (best == null) continue;

      var arc = best.arc;
      if (arc == null) {
        final key = 's:${best.universe.key}';
        arc = best.universe.arcs.where((a) => a.key == key).firstOrNull;
        if (arc == null) {
          arc = UniverseArc(
            key: key,
            home: best.universe.key,
            src: 'box',
            name: 'Other titles',
            items: <UniverseItem>[],
          );
          best.universe.arcs.add(arc);
        }
      }
      arc.items.add(item);
      arc.items.sort(byDate);
      glued.add(item.key);
    }

    final rest = source.library
        .where((i) => !seen.contains(i.key) && !glued.contains(i.key))
        .map((i) => (
              item: i,
              tokens: toks(i.name).where((w) => w != 'the').toList(),
            ))
        .toList();

    final parent = List<int>.generate(rest.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    for (var i = 0; i < rest.length; i++) {
      for (var j = i + 1; j < rest.length; j++) {
        if (related(rest[i].tokens, rest[j].tokens)) {
          parent[find(i)] = find(j);
        }
      }
    }

    final families = <int, List<({UniverseItem item, List<String> tokens})>>{};
    for (var i = 0; i < rest.length; i++) {
      families.putIfAbsent(find(i), () => []).add(rest[i]);
    }
    final familySeen = <String>{};
    for (final family in families.values) {
      if (family.length < 2) continue;
      final items = family.map((r) => r.item).toList();
      final sorted = [...family]
        ..sort((a, b) => a.tokens.length.compareTo(b.tokens.length));
      final name = cleanName(sorted.first.item.name);
      final home = _findKey(unis, name);
      for (final item in items) {
        familySeen.add(item.key);
      }
      _add(unis, home).arcs.add(UniverseArc(
        key: 'f:$name',
        home: home,
        src: 'box',
        name: name,
        items: items..sort(byDate),
      ));
    }

    for (final key in glued) {
      seen.add(key);
    }
    for (final key in familySeen) {
      seen.add(key);
    }

    final groups = <String, List<UniverseItem>>{};
    for (final item in source.library) {
      if (seen.contains(item.key)) continue;
      final theme = themeOf([item]);
      final type = item.type == 'Series' ? 'shows' : 'movies';
      final decade = (yearOf(item) ~/ 10) * 10;
      final key = '$theme|$type|$decade';
      groups.putIfAbsent(key, () => []).add(item);
    }

    final merged = <String, List<UniverseItem>>{};
    groups.forEach((key, items) {
      final parts = key.split('|');
      final target =
          items.length >= 4 ? key : '${parts[0]}|${parts[1]}|mix';
      merged.putIfAbsent(target, () => []).addAll(items);
    });

    merged.forEach((key, items) {
      final parts = key.split('|');
      final theme = parts[0];
      final type = parts[1];
      final decade = parts[2];
      final year = decade == 'mix' ? 0 : int.tryParse(decade) ?? 0;
      final era = year == 0
          ? 0
          : (year < 1990 ? 1 : math.min(5, (year - 1970) ~/ 10));
      var name = voiceName(theme, type == 'shows', era) ?? theme;
      if (year != 0 && year < 1980) name = '$name · ${year}s';
      final home = _findKey(unis, theme);
      _add(unis, home).arcs.add(UniverseArc(
        key: 'x:$key',
        home: home,
        src: 'box',
        name: name,
        items: [...items]..sort(byDate),
      ));
    });
  }

  // -------------------------------------------------------------------------
  // Chronology
  // -------------------------------------------------------------------------

  ChronoResult chrono(Universe universe) {
    final unique = <String, UniverseItem>{};
    for (final arc in universe.arcs) {
      for (final item in arc.items) {
        unique.putIfAbsent(item.key, () => item);
      }
    }
    final all = unique.values.toList();
    final loose = <String>{};
    var sourceLabel = 'release order';
    var table = false;
    int Function(UniverseItem)? rank;

    final playlist = universe.arcs
        .where((a) =>
            a.src == 'list' &&
            RegExp(r'chrono|timeline|in.?universe', caseSensitive: false)
                .hasMatch(a.name))
        .firstOrNull;
    if (playlist != null) {
      final order = <String, int>{};
      for (var j = 0; j < playlist.items.length; j++) {
        order[playlist.items[j].key] = j;
      }
      rank = (i) => order[i.key] ?? -1;
      sourceLabel = 'playlist "${playlist.name}"';
    } else {
      ChronoTable? best;
      var bestScore = 1;
      for (final candidate in chronoTables) {
        final score = all
                .where((i) => candidate.matches(norm(i.name)))
                .length +
            (candidate.name == universe.key ? 99 : 0);
        if (score > bestScore) {
          bestScore = score;
          best = candidate;
        }
      }
      if (best != null) {
        final chosen = best;
        rank = (i) {
          final n = norm(i.name);
          return chosen.patterns.indexWhere((r) => r.hasMatch(n));
        };
        sourceLabel = 'built-in ${chosen.name} timeline';
        table = true;
      }
    }

    var auto = [...all]..sort(byDate);
    if (rank != null) {
      final ranks = <String, int>{};
      for (final item in all) {
        ranks[item.key] = rank(item);
      }
      final known = all.where((i) => (ranks[i.key] ?? -1) >= 0).toList()
        ..sort((a, b) {
          final c = ranks[a.key]!.compareTo(ranks[b.key]!);
          return c != 0 ? c : byDate(a, b);
        });
      final rest = all.where((i) => (ranks[i.key] ?? -1) < 0).toList()
        ..sort(byDate);
      auto = [...known, ...rest];
      for (final item in rest) {
        loose.add(item.key);
      }
    }

    final saved = overrides.chrono[universe.key];
    if (saved != null && saved.isNotEmpty) {
      final order = <String, int>{};
      for (var j = 0; j < saved.length; j++) {
        order[saved[j]] = j;
      }
      final known = auto.where((i) => order.containsKey(i.key)).toList()
        ..sort((a, b) => order[a.key]!.compareTo(order[b.key]!));
      final rest = auto.where((i) => !order.containsKey(i.key)).toList();
      return ChronoResult(
        items: [...known, ...rest],
        source: 'your custom order',
        base: sourceLabel,
        loose: <String>{},
        custom: true,
        known: true,
        table: table,
      );
    }

    return ChronoResult(
      items: auto,
      source: sourceLabel,
      base: sourceLabel,
      loose: loose,
      custom: false,
      known: rank != null,
      table: table,
    );
  }

  /// Records a new custom order after the user moves a timeline entry.
  void moveChrono(Universe universe, int from, int delta) {
    final current = chrono(universe).items.toList();
    final to = from + delta;
    if (to < 0 || to >= current.length) return;
    final swapped = current[from];
    current[from] = current[to];
    current[to] = swapped;
    overrides.chrono[universe.key] = current.map((i) => i.key).toList();
  }

  void resetChrono(Universe universe) {
    overrides.chrono.remove(universe.key);
  }
}
