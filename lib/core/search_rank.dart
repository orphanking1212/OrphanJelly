/// How close a title is to what somebody typed, mistakes included. The TV
/// apps (tv/src/match.ts) and the Roku (oj_search.brs) follow the same steps;
/// test/search.json checks all three.
library;

const _from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿ', _to = 'aaaaaaceeeeiiiinoooooouuuuyy';
const _numbers = {
  'one': '1', 'two': '2', 'three': '3', 'four': '4', 'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9', 'ten': '10',
  'eleven': '11', 'twelve': '12', 'ii': '2', 'iii': '3', 'iv': '4', 'vi': '6', 'vii': '7', 'viii': '8', 'ix': '9',
};
const _small = {'the', 'a', 'an', 'of', 'and'};

/// Lower case words without accents or signs; "Two", "II" and "2" are the same word.
List<String> searchWords(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final i = _from.indexOf(c);
    if ((r >= 48 && r <= 57) || (r >= 97 && r <= 122)) {
      b.write(c);
    } else if (i >= 0) {
      b.write(_to[i]);
    } else if (c == '&') {
      b.write(' and ');
    } else if (c == "'" || c == '’' || c == '·') {
      continue;
    } else if (r < 128 || (r >= 0x2000 && r <= 0x206F) || (r >= 0x3000 && r <= 0x303F)) {
      b.write(' ');
    } else {
      b.write(c); // other scripts (Cyrillic, CJK...) are kept as they are
    }
  }
  return [for (final w in b.toString().split(' ')) if (w.isNotEmpty) _numbers[w] ?? w];
}

List<String> _plain(List<String> w) => w.length > 1 && const {'the', 'a', 'an'}.contains(w.first) ? w.sublist(1) : w;

int _min(int a, int b) => a < b ? a : b;

/// Wrong, missing, extra and swapped letters between two words, or more than [max].
int mistakes(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var before = <int>[], last = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, i);
    var best = i;
    for (var j = 1; j <= b.length; j++) {
      var d = _min(_min(last[j] + 1, row[j - 1] + 1), last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) d = _min(d, before[j - 2] + 1);
      row[j] = d;
      if (d < best) best = d;
    }
    if (best > max) return max + 1;
    before = last;
    last = row;
  }
  return last[b.length];
}

int _allowed(int length) => length < 4 ? 0 : length < 8 ? 1 : 2;
final _digits = RegExp(r'^\d+$');

int _wordScore(String q, String t) {
  if (q == t) return 100;
  if (t.startsWith(q)) return 90;
  final max = _allowed(q.length);
  if (max > 0 && !_digits.hasMatch(q)) {
    final d = mistakes(q, t, max);
    if (d <= max) return 85 - d * 10;
    if (t.length > q.length && mistakes(q, t.substring(0, q.length), max) <= max) return 60;
  }
  return q.length >= 3 && t.contains(q) ? 50 : 0;
}

/// 100 for the title itself down to 0 for something else.
int scoreWords(List<String> typed, List<String> titled, {int? year}) {
  final q = _plain(typed), t = _plain(titled);
  if (q.isEmpty || t.isEmpty) return 0;
  final qs = q.join(' '), ts = t.join(' '), qc = q.join(), tc = t.join();
  if (qs == ts) return 100;
  if (qc == tc) return 97;
  if (ts.startsWith(qs)) return 90;
  if (qc.length >= 3 && tc.startsWith(qc)) return 86;
  if (' $ts'.contains(' $qs')) return 80;
  var sum = 0, weight = 0, missed = 0;
  for (final w in q) {
    var best = 0;
    for (final x in t) {
      final s = _wordScore(w, x);
      if (s > best) best = s;
    }
    if (best == 0 && year != null && w == '$year') best = 100;
    if (best == 0 && _small.contains(w)) continue;
    if (best == 0) missed++;
    sum += best * w.length;
    weight += w.length;
  }
  final mean = weight == 0 ? 0 : sum / weight;
  double score = missed == 0 && weight > 0 ? 35 + mean * 0.4 : missed == 1 && q.length >= 3 ? 15 + mean * 0.25 : 0;
  final max = _allowed(qc.length);
  if (qc.length >= 5 && score < 55) {
    if (mistakes(qc, tc, max) <= max) {
      score = 55;
    } else if (score < 45 && tc.length > qc.length && mistakes(qc, tc.substring(0, qc.length), max) <= max) {
      score = 45;
    }
  }
  if (score < 40 && qc.length >= 4 && tc.contains(qc)) score = 40;
  if (score < 38 && q.length == 1 && qc.length >= 3 && [for (final w in t) w[0]].join().startsWith(qc)) score = 38;
  return score.floor();
}

/// How closely [title] matches [query]: 100 (exact) down to 0 (not at all).
int searchScore(String query, String title, {int? year}) => scoreWords(searchWords(query), searchWords(title), year: year);

/// Sorts [items] by how close their title is to [query]; ties go to the
/// shorter title when [preferShorter], and keep their order otherwise. With
/// [onlyMatches], titles that fit far worse than the best one are left out.
List<T> rankByRelevance<T>(
  String query,
  List<T> items,
  String Function(T) title, {
  int Function(T)? bonus,
  int? Function(T)? year,
  List<String> Function(T)? genres,
  bool preferShorter = false,
  bool onlyMatches = false,
}) {
  final q = searchWords(query);
  final genre = q.length == 1 && q.first.length >= 4 ? q.first : null;
  final scored = <({T item, int score, int len, int idx})>[];
  for (var i = 0; i < items.length; i++) {
    final words = searchWords(title(items[i]));
    var score = scoreWords(q, words, year: year?.call(items[i]));
    if (score < 30 && genre != null && (genres?.call(items[i]) ?? const []).any((g) => searchWords(g).join().startsWith(genre))) score = 30;
    if (score == 0 && onlyMatches) continue;
    scored.add((item: items[i], score: score + (bonus?.call(items[i]) ?? 0), len: words.length, idx: i));
  }
  scored.sort((a, b) {
    final c = b.score.compareTo(a.score);
    if (c != 0) return c;
    final l = preferShorter ? a.len.compareTo(b.len) : 0;
    return l != 0 ? l : a.idx.compareTo(b.idx);
  });
  final floor = onlyMatches && scored.isNotEmpty ? scored.first.score - 50 : -1000;
  return [for (final e in scored) if (e.score >= floor) e.item];
}
