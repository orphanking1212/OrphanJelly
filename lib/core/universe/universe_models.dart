/// Data model for the Universe Map: Jellyfin collections, playlists and
/// library items are grouped into galaxies (universes), stars (systems) and
/// planets (titles). Kept free of Flutter imports so the grouping engine can
/// be unit-tested without a widget tree.
library;

class UniverseItem {
  final String id;
  final String name;
  final String type;
  final int? year;
  final DateTime? premiereDate;
  final List<String> genres;
  final bool played;
  final String? seriesName;
  final int? indexNumber;
  final int? parentIndexNumber;
  final String? locationType;
  final Map<String, String> providerIds;

  const UniverseItem({
    required this.id,
    required this.name,
    required this.type,
    this.year,
    this.premiereDate,
    this.genres = const [],
    this.played = false,
    this.seriesName,
    this.indexNumber,
    this.parentIndexNumber,
    this.locationType,
    this.providerIds = const {},
  });

  int get releaseYear => premiereDate?.year ?? year ?? 0;

  bool get isSeries => type == 'Series';

  /// The name shown in the panel and on the map. Episodes carry their series.
  String get title {
    final s = seriesName;
    if (s == null || s.isEmpty) return name;
    return '$s: $name';
  }

  /// Stable identity used for de-duplication across collections and playlists.
  String get key => id.isNotEmpty ? id : name;

  factory UniverseItem.fromJson(Map<String, dynamic> j) {
    final ud = (j['UserData'] as Map<String, dynamic>?) ?? const {};
    final ids = <String, String>{};
    final rawIds = (j['ProviderIds'] as Map?) ?? const {};
    rawIds.forEach((k, v) {
      if (v != null) ids['$k'] = '$v';
    });
    final premiere = j['PremiereDate'] as String?;
    return UniverseItem(
      id: (j['Id'] ?? '') as String,
      name: (j['Name'] ?? 'Unknown') as String,
      type: (j['Type'] ?? '') as String,
      year: (j['ProductionYear'] as num?)?.toInt(),
      premiereDate: premiere == null ? null : DateTime.tryParse(premiere),
      genres: ((j['Genres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      played: (ud['Played'] as bool?) ?? false,
      seriesName: j['SeriesName'] as String?,
      indexNumber: (j['IndexNumber'] as num?)?.toInt(),
      parentIndexNumber: (j['ParentIndexNumber'] as num?)?.toInt(),
      locationType: j['LocationType'] as String?,
      providerIds: ids,
    );
  }
}

class UniverseBox {
  final String id;
  final String name;
  final List<UniverseItem> items;
  const UniverseBox({
    required this.id,
    required this.name,
    required this.items,
  });
}

class UniversePlaylist {
  final String id;
  final String name;
  final List<UniverseItem> items;
  const UniversePlaylist({
    required this.id,
    required this.name,
    required this.items,
  });
}

/// Items swept from the library by a built-in franchise rule.
class UniverseExtra {
  final String rule;
  final List<UniverseItem> items;
  const UniverseExtra({required this.rule, required this.items});
}

class UniverseSource {
  final List<UniverseBox> boxes;
  final List<UniversePlaylist> playlists;
  final List<UniverseExtra> extra;
  final List<UniverseItem> library;
  const UniverseSource({
    this.boxes = const [],
    this.playlists = const [],
    this.extra = const [],
    this.library = const [],
  });

  bool get isEmpty =>
      boxes.isEmpty && playlists.isEmpty && extra.isEmpty && library.isEmpty;
}

/// One "system" (star) inside a galaxy. The arc may come from a collection,
/// a playlist, a franchise sweep or a generated grouping.
class UniverseArc {
  final String key;
  String home;
  final String src; // box | list | all
  String name;
  List<UniverseItem> items;
  final Set<String> boxes;

  UniverseArc({
    required this.key,
    required this.home,
    required this.src,
    required this.name,
    required this.items,
    Set<String>? boxes,
  }) : boxes = boxes ?? <String>{};
}

class Universe {
  final String key;
  final List<UniverseArc> arcs = <UniverseArc>[];
  int count = 0;
  String name = '';
  bool hidden = false;
  double prog = 0;
  String hay = '';

  Universe(this.key);
}

class ChronoResult {
  final List<UniverseItem> items;
  final String source;
  final String base;
  final Set<String> loose;
  final bool custom;
  final bool known;
  final bool table;

  const ChronoResult({
    required this.items,
    required this.source,
    required this.base,
    required this.loose,
    required this.custom,
    required this.known,
    required this.table,
  });
}

/// User tweaks, stored both locally and in the server's display preferences.
class UniverseOverrides {
  Map<String, String> names;
  Set<String> hidden;
  Map<String, String> moves;
  Map<String, List<String>> chrono;
  bool solo;

  UniverseOverrides({
    Map<String, String>? names,
    Set<String>? hidden,
    Map<String, String>? moves,
    Map<String, List<String>>? chrono,
    this.solo = true,
  })  : names = names ?? <String, String>{},
        hidden = hidden ?? <String>{},
        moves = moves ?? <String, String>{},
        chrono = chrono ?? <String, List<String>>{};

  Map<String, dynamic> toJson() => {
        'names': names,
        'hidden': {for (final k in hidden) k: 1},
        'moves': moves,
        'chrono': chrono,
        'solo': solo,
      };

  factory UniverseOverrides.fromJson(Map<String, dynamic>? j) {
    if (j == null) return UniverseOverrides();
    final names = <String, String>{};
    final hidden = <String>{};
    final moves = <String, String>{};
    final chrono = <String, List<String>>{};

    final rawNames = j['names'];
    if (rawNames is Map) {
      rawNames.forEach((k, v) {
        if (v != null) names['$k'] = '$v';
      });
    }
    final rawHidden = j['hidden'];
    if (rawHidden is Map) {
      rawHidden.forEach((k, v) {
        if (v == true || v == 1) hidden.add('$k');
      });
    } else if (rawHidden is List) {
      for (final v in rawHidden) {
        hidden.add('$v');
      }
    }
    final rawMoves = j['moves'];
    if (rawMoves is Map) {
      rawMoves.forEach((k, v) {
        if (v != null) moves['$k'] = '$v';
      });
    }
    final rawChrono = j['chrono'];
    if (rawChrono is Map) {
      rawChrono.forEach((k, v) {
        if (v is List) chrono['$k'] = v.map((e) => '$e').toList();
      });
    }
    return UniverseOverrides(
      names: names,
      hidden: hidden,
      moves: moves,
      chrono: chrono,
      solo: j['solo'] != false,
    );
  }
}

class WorldColors {
  final int primary;
  final int deep;
  final int accent;
  const WorldColors(this.primary, this.deep, this.accent);
}
