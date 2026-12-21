// Relevance ranking for search results.
//
// Jellyfin returns matches in alphabetical order, so a movie can sit behind dozens of
// episodes. These helpers score how close a title is to what was typed:
//   100 exact title        80 title starts with the text   60 every typed word starts a title word
//    40 title contains it   30 every typed word appears     10 matched on something else
// Leading "The / A / An" is ignored, punctuation and accents are folded.

String _norm(String input) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    if ((r >= 48 && r <= 57) || (r >= 97 && r <= 122)) {
      b.write(ch);
    } else if (ch == "'" || ch == '\u2019') {
      // don't -> dont
    } else if (r < 128) {
      b.write(' ');
    } else {
      final i = from.indexOf(ch);
      if (i >= 0) {
        b.write(to[i]);
      } else if ((r >= 0x2000 && r <= 0x206F) || (r >= 0x3000 && r <= 0x303F)) {
        b.write(' ');
      } else {
        b.write(ch); // other scripts (Cyrillic, CJK...) are kept as they are
      }
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// How closely [title] matches [query]: 100 (exact) down to 10 (loose).
int searchScore(String query, String title) {
  final q = _norm(query);
  if (q.isEmpty) return 0;
  final t = _norm(title);
  final t2 = t.replaceFirst(RegExp(r'^(the|a|an) '), '');
  if (t == q || t2 == q) return 100;
  if (t.startsWith(q) || t2.startsWith(q)) return 80;
  final qWords = q.split(' ');
  final tWords = t.split(' ');
  if (qWords.every((qw) => tWords.any((w) => w.startsWith(qw)))) return 60;
  if (t.contains(q)) return 40;
  if (qWords.every(t.contains)) return 30;
  return 10;
}

/// Sorts [items] by how close their title is to [query]. Equal scores keep the
/// original order, or put the shorter (closer) title first when [preferShorter].
List<T> rankByRelevance<T>(
  String query,
  List<T> items,
  String Function(T) title, {
  int Function(T)? bonus,
  bool preferShorter = false,
}) {
  final scored = <({T item, int score, int len, int idx})>[];
  for (var i = 0; i < items.length; i++) {
    final name = title(items[i]);
    scored.add((
      item: items[i],
      score: searchScore(query, name) + (bonus?.call(items[i]) ?? 0),
      len: _norm(name).length,
      idx: i,
    ));
  }
  scored.sort((a, b) {
    final c = b.score.compareTo(a.score);
    if (c != 0) return c;
    if (preferShorter) {
      final l = a.len.compareTo(b.len);
      if (l != 0) return l;
    }
    return a.idx.compareTo(b.idx);
  });
  return [for (final e in scored) e.item];
}
