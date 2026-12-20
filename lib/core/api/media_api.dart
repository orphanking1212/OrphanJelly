import 'package:dio/dio.dart';
import 'jellyfin_api.dart';

const _client =
    'MediaBrowser Client="JellyLinux", Device="Linux Desktop", DeviceId="jellylinux-desktop-1", Version="1.0.0"';

class Person {
  final String id;
  final String name;
  final String role;
  final bool hasImage;
  const Person({
    required this.id,
    required this.name,
    required this.role,
    required this.hasImage,
  });
}

class ExternalSub {
  final int index;
  final String codec;
  final String title;
  final String language;
  const ExternalSub({
    required this.index,
    required this.codec,
    required this.title,
    required this.language,
  });
}

class MediaItem {
  final String id;
  final String name;
  final String type;
  final int? year;
  final String? overview;
  final String? seriesId;
  final String? seriesName;
  final int? indexNumber;
  final int? parentIndexNumber;
  final String? officialRating;
  final double? rating;
  final int runTimeTicks;
  final int positionTicks;
  final bool played;
  final List<String> genres;
  final List<Person> people;
  final String? mediaSourceId;
  final List<ExternalSub> externalSubs;

  const MediaItem({
    required this.id,
    required this.name,
    required this.type,
    this.year,
    this.overview,
    this.seriesId,
    this.seriesName,
    this.indexNumber,
    this.parentIndexNumber,
    this.officialRating,
    this.rating,
    this.runTimeTicks = 0,
    this.positionTicks = 0,
    this.played = false,
    this.genres = const [],
    this.people = const [],
    this.mediaSourceId,
    this.externalSubs = const [],
  });

  double get progress {
    if (runTimeTicks <= 0 || positionTicks <= 0) return 0;
    final v = positionTicks / runTimeTicks;
    return v > 1 ? 1 : v;
  }

  factory MediaItem.fromJson(Map<String, dynamic> j) {
    final ud =
        (j['UserData'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

    final sources = (j['MediaSources'] as List?) ?? const [];
    Map<String, dynamic>? src;
    if (sources.isNotEmpty) src = sources.first as Map<String, dynamic>;

    final subs = <ExternalSub>[];
    final streams = (src?['MediaStreams'] as List?) ?? const [];
    for (final raw in streams) {
      final st = raw as Map<String, dynamic>;
      if (st['Type'] == 'Subtitle' && st['IsExternal'] == true) {
        subs.add(ExternalSub(
          index: st['Index'] as int,
          codec: (st['Codec'] ?? 'srt') as String,
          title: (st['DisplayTitle'] ?? st['Title'] ?? 'External') as String,
          language: (st['Language'] ?? '') as String,
        ));
      }
    }

    final people = <Person>[];
    for (final raw in (j['People'] as List?) ?? const []) {
      final p = raw as Map<String, dynamic>;
      if (p['Type'] != 'Actor') continue;
      if (people.length >= 20) break;
      people.add(Person(
        id: p['Id'] as String,
        name: (p['Name'] ?? '') as String,
        role: (p['Role'] ?? '') as String,
        hasImage: p['PrimaryImageTag'] != null,
      ));
    }

    return MediaItem(
      id: j['Id'] as String,
      name: (j['Name'] ?? 'Unknown') as String,
      type: (j['Type'] ?? '') as String,
      year: j['ProductionYear'] as int?,
      overview: j['Overview'] as String?,
      seriesId: j['SeriesId'] as String?,
      seriesName: j['SeriesName'] as String?,
      indexNumber: j['IndexNumber'] as int?,
      parentIndexNumber: j['ParentIndexNumber'] as int?,
      officialRating: j['OfficialRating'] as String?,
      rating: (j['CommunityRating'] as num?)?.toDouble(),
      runTimeTicks: (j['RunTimeTicks'] as num?)?.toInt() ?? 0,
      positionTicks: (ud['PlaybackPositionTicks'] as num?)?.toInt() ?? 0,
      played: (ud['Played'] as bool?) ?? false,
      genres: ((j['Genres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      people: people,
      mediaSourceId: src?['Id'] as String?,
      externalSubs: subs,
    );
  }
}

class MediaPage {
  final List<MediaItem> items;
  final int total;
  const MediaPage({required this.items, required this.total});
}

class PlayArgs {
  final String itemId;
  final String title;
  final int startTicks;
  const PlayArgs({
    required this.itemId,
    required this.title,
    required this.startTicks,
  });
}

String imageUrl(Session s, String id, {int maxHeight = 400}) =>
    '${s.baseUrl}/Items/$id/Images/Primary?maxHeight=$maxHeight&quality=90&api_key=${s.token}';

class MediaApi {
  Dio _dio(Session s, {int timeout = 20}) => Dio(BaseOptions(
        baseUrl: s.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: Duration(seconds: timeout),
        headers: {'Authorization': '$_client, Token="${s.token}"'},
      ));

  List<MediaItem> _parse(dynamic data) {
    final list = data is Map ? (data['Items'] as List) : (data as List);
    return list
        .map((e) => MediaItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MediaPage> libraryItems(
    Session s,
    String parentId, {
    int startIndex = 0,
    int limit = 60,
    String search = '',
  }) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'parentId': parentId,
      'userId': s.userId,
      'sortBy': 'SortName',
      'sortOrder': 'Ascending',
      'startIndex': startIndex,
      'limit': limit,
      'fields': 'PrimaryImageAspectRatio',
      if (search.isNotEmpty) 'searchTerm': search,
    });
    final d = r.data as Map<String, dynamic>;
    final items = _parse(d);
    return MediaPage(
      items: items,
      total: (d['TotalRecordCount'] as num?)?.toInt() ?? items.length,
    );
  }

  Future<List<MediaItem>> resume(Session s) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'userId': s.userId,
      'recursive': true,
      'filters': 'IsResumable',
      'mediaTypes': 'Video',
      'includeItemTypes': 'Movie,Episode',
      'sortBy': 'DatePlayed',
      'sortOrder': 'Descending',
      'limit': 12,
      'fields': 'PrimaryImageAspectRatio',
    });
    return _parse(r.data);
  }

  Future<List<MediaItem>> nextUp(Session s) async {
    final r = await _dio(s).get('/Shows/NextUp', queryParameters: {
      'userId': s.userId,
      'limit': 12,
      'fields': 'PrimaryImageAspectRatio',
    });
    return _parse(r.data);
  }

  Future<List<MediaItem>> latest(Session s, String parentId) async {
    final r = await _dio(s).get('/Items/Latest', queryParameters: {
      'userId': s.userId,
      'parentId': parentId,
      'limit': 16,
      'fields': 'PrimaryImageAspectRatio',
    });
    return _parse(r.data);
  }

  Future<MediaItem> item(Session s, String id) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'ids': id,
      'userId': s.userId,
      'fields': 'Overview,People,Genres,MediaSources,MediaStreams',
    });
    final list = _parse(r.data);
    if (list.isEmpty) throw StateError('Item not found');
    return list.first;
  }

  Future<List<MediaItem>> seasons(Session s, String seriesId) async {
    final r = await _dio(s).get('/Shows/$seriesId/Seasons',
        queryParameters: {'userId': s.userId});
    return _parse(r.data);
  }

  Future<List<MediaItem>> episodes(
      Session s, String seriesId, String seasonId) async {
    final r = await _dio(s).get('/Shows/$seriesId/Episodes', queryParameters: {
      'userId': s.userId,
      'seasonId': seasonId,
      'fields': 'Overview',
    });
    return _parse(r.data);
  }

  /// true = token ok, false = token rejected (401). Other errors are thrown.
  Future<bool> validate(Session s) async {
    try {
      await _dio(s, timeout: 8).get('/Users/Me');
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return false;
      rethrow;
    }
  }

  String videoUrl(Session s, String itemId, String sourceId) =>
      '${s.baseUrl}/Videos/$itemId/stream?static=true&mediaSourceId=$sourceId&api_key=${s.token}';

  String subtitleUrl(
      Session s, String itemId, String sourceId, ExternalSub sub) {
    final fmt = switch (sub.codec.toLowerCase()) {
      'ass' => 'ass',
      'ssa' => 'ssa',
      'webvtt' || 'vtt' => 'vtt',
      _ => 'srt',
    };
    return '${s.baseUrl}/Videos/$itemId/$sourceId/Subtitles/${sub.index}/Stream.$fmt?api_key=${s.token}';
  }

  Map<String, dynamic> _playBody(
          String itemId, String sourceId, int ticks, bool paused) =>
      {
        'ItemId': itemId,
        'MediaSourceId': sourceId,
        'PositionTicks': ticks,
        'IsPaused': paused,
        'PlayMethod': 'DirectPlay',
        'CanSeek': true,
      };

  Future<void> reportStart(
      Session s, String itemId, String sourceId, int ticks) async {
    await _dio(s, timeout: 8)
        .post('/Sessions/Playing', data: _playBody(itemId, sourceId, ticks, false));
  }

  Future<void> reportProgress(Session s, String itemId, String sourceId,
      int ticks, bool paused) async {
    await _dio(s, timeout: 8).post('/Sessions/Playing/Progress',
        data: _playBody(itemId, sourceId, ticks, paused));
  }

  Future<void> reportStop(
      Session s, String itemId, String sourceId, int ticks) async {
    await _dio(s, timeout: 8).post('/Sessions/Playing/Stopped',
        data: _playBody(itemId, sourceId, ticks, false));
  }
}
