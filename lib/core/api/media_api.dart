import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../browser.dart';
import '../kids.dart';
import 'device_identity.dart';
import '../playback/auto_quality.dart' show heightFor;
import '../search_rank.dart';
import '../shuffle.dart';
import 'jellyfin_api.dart';
import 'retry.dart';

String get _client => DeviceIdentity.authHeader;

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

/// An audio or subtitle stream inside a media file (server stream index).
class StreamInfo {
  final int index;
  final String title;
  final String language;
  final String codec;
  final bool isExternal;
  final bool isDefault;
  const StreamInfo({
    required this.index,
    required this.title,
    required this.language,
    required this.codec,
    required this.isExternal,
    required this.isDefault,
  });
}

/// The files this browser plays by itself; the server converts the rest.
List<Map<String, String>> _browserFiles() {
  final hevc = browserPlays('video/mp4; codecs="hvc1.2.4.L153.B0"');
  final av1 = browserPlays('video/mp4; codecs="av01.0.08M.10"');
  final audio = [
    'aac', 'mp3', 'flac', 'opus',
    if (browserPlays('audio/mp4; codecs="ac-3"')) 'ac3',
    if (browserPlays('audio/mp4; codecs="ec-3"')) 'eac3',
  ].join(',');
  return [
    {
      'Type': 'Video',
      'Container': 'mp4,m4v',
      'VideoCodec': ['h264', if (hevc) 'hevc', if (av1) 'av1'].join(','),
      'AudioCodec': audio,
    },
    if (browserPlays('video/webm; codecs="vp9"'))
      {
        'Type': 'Video',
        'Container': 'webm',
        'VideoCodec': 'vp8,vp9,av1',
        'AudioCodec': 'opus,vorbis',
      },
  ];
}

const _browserLimits = [
  {
    'Type': 'Video',
    'Codec': 'h264',
    'Conditions': [
      {
        'Condition': 'LessThanEqual',
        'Property': 'VideoBitDepth',
        'Value': '8',
        'IsRequired': false,
      },
    ],
  },
  {
    // Browsers always play a file's first sound track.
    'Type': 'VideoAudio',
    'Conditions': [
      {
        'Condition': 'Equals',
        'Property': 'IsSecondaryAudio',
        'Value': 'false',
        'IsRequired': false,
      },
    ],
  },
];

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
  final bool favorite;
  final List<String> genres;
  final List<Person> people;
  final String? mediaSourceId;

  /// Bits per second of the file, 0 when unknown.
  final int bitrate;
  final List<ExternalSub> externalSubs;
  final List<StreamInfo> audioStreams;
  final List<StreamInfo> subtitleStreams;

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
    this.favorite = false,
    this.genres = const [],
    this.people = const [],
    this.mediaSourceId,
    this.bitrate = 0,
    this.externalSubs = const [],
    this.audioStreams = const [],
    this.subtitleStreams = const [],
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
    final audio = <StreamInfo>[];
    final allSubs = <StreamInfo>[];
    final streams = (src?['MediaStreams'] as List?) ?? const [];
    for (final raw in streams) {
      final st = raw as Map<String, dynamic>;
      final type = st['Type'];
      if (type == 'Audio' || type == 'Subtitle') {
        final info = StreamInfo(
          index: st['Index'] as int,
          title: (st['DisplayTitle'] ??
              st['Title'] ??
              st['Language'] ??
              'Track ${st['Index']}') as String,
          language: (st['Language'] ?? '') as String,
          codec: (st['Codec'] ?? '') as String,
          isExternal: st['IsExternal'] == true,
          isDefault: st['IsDefault'] == true,
        );
        if (type == 'Audio') {
          audio.add(info);
        } else {
          allSubs.add(info);
        }
      }
      if (type == 'Subtitle' && st['IsExternal'] == true) {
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
      favorite: (ud['IsFavorite'] as bool?) ?? false,
      genres: ((j['Genres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      people: people,
      mediaSourceId: src?['Id'] as String?,
      bitrate: (src?['Bitrate'] as num?)?.toInt() ?? 0,
      externalSubs: subs,
      audioStreams: audio,
      subtitleStreams: allSubs,
    );
  }
}

class MediaPage {
  final List<MediaItem> items;
  final int total;

  /// How many the server sent, before kids mode took some out.
  final int sent;
  MediaPage({required this.items, required this.total, int? sent}) : sent = sent ?? items.length;
}

/// One entry in an explicit playback queue (used by the Universe Map's
/// in-universe playback, where series are expanded into episodes).
class PlayQueueEntry {
  final String id;
  final String title;
  final int startTicks;
  const PlayQueueEntry({
    required this.id,
    required this.title,
    this.startTicks = 0,
  });
}

class PlayArgs {
  final String itemId;
  final String title;
  final int startTicks;

  /// Optional ordered queue. When present, finishing an item advances to the
  /// next queue entry before falling back to episode autoplay.
  final List<PlayQueueEntry> queue;
  final int queueIndex;
  const PlayArgs({
    required this.itemId,
    required this.title,
    required this.startTicks,
    this.queue = const [],
    this.queueIndex = 0,
  });
}

/// What the server decided: play the original file, or transcode.
class PlaybackDecision {
  final String url;
  final bool transcoding;
  final String playSessionId;
  final String sourceId;
  const PlaybackDecision({
    required this.url,
    required this.transcoding,
    required this.playSessionId,
    required this.sourceId,
  });
}

String imageUrl(Session s, String id, {int maxHeight = 400}) =>
    '${s.baseUrl}/Items/$id/Images/Primary?maxHeight=$maxHeight&quality=90&api_key=${s.token}';

class MediaApi {
  /// Stream search ordered by closeness to [term], typing mistakes included.
  /// Titles come from [titles]; episodes are only known to the server, and
  /// follow after, so they can never push a movie off the list.
  Future<List<MediaItem>> searchRanked(
      Session s, String term, Future<List<MediaItem>> titles) async {
    Future<List<MediaItem>> fetch(String types, int limit) async {
      final r = await _dio(s).get('/Items', queryParameters: {
        'userId': s.userId,
        'searchTerm': term,
        'recursive': true,
        'includeItemTypes': types,
        'limit': limit,
        'fields': 'PrimaryImageAspectRatio,Genres',
      });
      return _parse(r.data);
    }

    final results = await Future.wait([
      titles.catchError((_) => fetch('Movie,Series,BoxSet', 60)),
      fetch('Episode', 30).catchError((_) => <MediaItem>[]),
    ]);
    final found = rankByRelevance<MediaItem>(
      term,
      results[0],
      (m) => m.name,
      bonus: (m) => m.type == 'BoxSet' ? -5 : 0,
      year: (m) => m.year,
      genres: (m) => m.genres,
      preferShorter: true,
      onlyMatches: true,
    );
    final episodes =
        rankByRelevance<MediaItem>(term, results[1], (m) => m.name);
    return [...found.take(80), ...episodes.take(6)];
  }

  /// Every movie, show and collection, for searching while somebody types.
  Future<List<MediaItem>> allTitles(Session s,
      {String types = 'Movie,Series,BoxSet', String? parentId}) async {
    final r = await _dio(s, timeout: 90).get('/Items', queryParameters: {
      'userId': s.userId,
      'recursive': true,
      'includeItemTypes': types,
      if (parentId != null) 'parentId': parentId,
      'sortBy': 'SortName',
      'sortOrder': 'Ascending',
      'fields': 'PrimaryImageAspectRatio,Genres',
    });
    return _parse(r.data);
  }

  Future<List<MediaItem>> similar(Session s, String id, {int limit = 12}) async {
    final r = await _dio(s).get('/Items/$id/Similar', queryParameters: {
      'userId': s.userId,
      'limit': limit,
      'fields': 'PrimaryImageAspectRatio',
    });
    return _parse(r.data);
  }

  /// Titles like the ones watched last, best first, filled up with the highest
  /// rated unwatched ones; and those like the very last one, with its name.
  Future<({List<MediaItem> forYou, List<MediaItem> because, String last})>
      recommendations(Session s) async {
    Future<List<MediaItem>> list(Map<String, dynamic> q) async =>
        _parse((await _dio(s).get('/Items', queryParameters: {
          'userId': s.userId,
          'recursive': true,
          'sortOrder': 'Descending',
          'limit': 20,
          'fields': 'PrimaryImageAspectRatio',
          ...q,
        }))
            .data);
    final both = await Future.wait([
      list({'includeItemTypes': 'Movie,Episode', 'filters': 'IsPlayed', 'sortBy': 'DatePlayed'}),
      // A wide choice, so that every start can show something else.
      list({'includeItemTypes': 'Movie,Series', 'filters': 'IsUnplayed', 'sortBy': 'CommunityRating', 'limit': 120}),
    ]);
    final seeds = <String, String>{};
    for (final i in both[0]) {
      seeds.putIfAbsent(i.seriesId ?? i.id, () => i.seriesName ?? i.name);
    }
    bool fresh(MediaItem i) =>
        !seeds.containsKey(i.id) && !i.played && i.positionTicks == 0 &&
        const {'Movie', 'Series'}.contains(i.type);
    // The last one watched, and three others of the last twenty.
    final from = [
      ...seeds.keys.take(1),
      ...Shuffle.of(seeds.keys.skip(1), (id) => id).take(3),
    ];
    final like = await Future.wait([
      for (final id in from)
        similar(s, id, limit: 30).catchError((_) => <MediaItem>[]),
    ]);
    final points = <String, int>{}, items = <String, MediaItem>{};
    for (final l in like) {
      for (final (n, i) in l.where(fresh).indexed) {
        items[i.id] = i;
        points[i.id] = (points[i.id] ?? 0) + 30 - n;
      }
    }
    final close = items.values.toList()
      ..sort((a, b) => points[b.id]!.compareTo(points[a.id]!));
    String id(MediaItem i) => i.id;
    final forYou = Shuffle.of([
      ...Shuffle.of(close.take(36), id).take(11),
      ...Shuffle.of(
          both[1].where((i) => fresh(i) && !items.containsKey(i.id)), id),
    ].take(16), id, 'for you');
    final because = like.isEmpty
        ? <MediaItem>[]
        : Shuffle.of(like.first.where(fresh), id, 'because').take(12).toList();
    return (
      forYou: forYou,
      because: because.length < 3 ? <MediaItem>[] : because,
      last: seeds.isEmpty ? '' : seeds.values.first,
    );
  }

  /// Intro, outro and recap ranges from the server, in the order given.
  Future<List<({String type, Duration start, Duration end})>> skipSegments(
      Session s, String itemId) async {
    final r = await _dio(s).get('/MediaSegments/$itemId');
    Duration at(dynamic ticks) =>
        Duration(microseconds: (ticks as num).toInt() ~/ 10);
    return [
      for (final m in (r.data['Items'] as List))
        if (const ['Intro', 'Outro', 'Recap'].contains(m['Type']))
          (
            type: '${m['Type']}',
            start: at(m['StartTicks']),
            end: at(m['EndTicks'])
          ),
    ];
  }

  Future<List<Map<String, dynamic>>> searchSubtitles(
      Session s, String itemId, String language) async {
    final r = await _dio(s, timeout: 60)
        .get('/Items/$itemId/RemoteSearch/Subtitles/$language');
    return [for (final x in r.data as List) Map<String, dynamic>.from(x)];
  }

  Future<void> downloadSubtitle(Session s, String itemId, String id) async {
    await _dio(s, timeout: 60).post(
        '/Items/$itemId/RemoteSearch/Subtitles/${Uri.encodeComponent(id)}');
  }

  Dio _dio(Session s, {int timeout = 20}) {
    final dio = Dio(BaseOptions(
      baseUrl: s.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: Duration(seconds: timeout),
      headers: {'Authorization': '$_client, Token="${s.token}"'},
    ));
    return dio
      ..interceptors.add(KidsFilter(s))
      ..interceptors.add(RetryReads(dio));
  }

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
    if (items.isEmpty && startIndex == 0 && search.isNotEmpty) {
      // Nothing by that spelling: look for the closest titles.
      final close = rankByRelevance<MediaItem>(
          search, await allTitles(s, parentId: parentId), (m) => m.name,
          year: (m) => m.year, preferShorter: true, onlyMatches: true);
      return MediaPage(items: close, total: close.length);
    }
    return MediaPage(
      items: items,
      total: (d['TotalRecordCount'] as num?)?.toInt() ?? items.length,
      sent: d['SentCount'] as int?,
    );
  }

  /// Searches the whole library for movies, shows and episodes.
  Future<MediaPage> search(
    Session s,
    String query, {
    int startIndex = 0,
    int limit = 60,
  }) async {
    final term = query.trim();
    if (term.isEmpty) return MediaPage(items: [], total: 0);
    final r = await _dio(s).get('/Items', queryParameters: {
      'userId': s.userId,
      'searchTerm': term,
      'recursive': true,
      'includeItemTypes': 'Movie,Series,Episode',
      'sortBy': 'SortName',
      'sortOrder': 'Ascending',
      'startIndex': startIndex,
      'limit': limit,
      'fields': 'PrimaryImageAspectRatio,Overview',
    });
    final d = r.data as Map<String, dynamic>;
    final items = _parse(d);
    return MediaPage(
      items: items,
      total: (d['TotalRecordCount'] as num?)?.toInt() ?? items.length,
      sent: d['SentCount'] as int?,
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

  Future<List<MediaItem>> favorites(Session s) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'userId': s.userId,
      'recursive': true,
      'filters': 'IsFavorite',
      'includeItemTypes': 'Movie,Series,Episode,BoxSet',
      'sortBy': 'SortName',
      'limit': 120,
      'fields': 'PrimaryImageAspectRatio',
    });
    return _parse(r.data);
  }

  Future<void> setFavorite(Session s, String id, bool on) =>
      _mark(s, 'UserFavoriteItems', 'FavoriteItems', id, on);

  Future<void> setPlayed(Session s, String id, bool on) =>
      _mark(s, 'UserPlayedItems', 'PlayedItems', id, on);

  /// Servers before 10.9 only know the second path.
  Future<void> _mark(
      Session s, String path, String old, String id, bool on) async {
    Future<void> send(String url) => _dio(s).request('$url/$id',
        queryParameters: {'userId': s.userId},
        options: Options(method: on ? 'POST' : 'DELETE'));
    try {
      await send('/$path');
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) rethrow;
      await send('/Users/${s.userId}/$old');
    }
  }

  Future<List<MediaItem>> latest(Session s, String parentId) async {
    final r = await _dio(s).get('/Items/Latest', queryParameters: {
      'userId': s.userId,
      'parentId': parentId,
      'limit': 48,
      'fields': 'PrimaryImageAspectRatio',
    });
    return Shuffle.of(_parse(r.data), (i) => i.id).take(16).toList();
  }

  Future<MediaItem> item(Session s, String id) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'ids': id,
      'userId': s.userId,
      'fields': 'Overview,People,Genres,MediaSources,MediaStreams',
    });
    final list = _parse(r.data);
    if (list.isEmpty) {
      if ((r.data as Map)['SentCount'] == 1) throw const KidsBlocked();
      // The list comes from the server's index, which misses titles while it
      // scans the library. Asked by name it still knows them.
      try {
        final one = await _dio(s)
            .get('/Items/$id', queryParameters: {'userId': s.userId});
        return MediaItem.fromJson(one.data as Map<String, dynamic>);
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) rethrow;
        throw StateError('Item not found');
      }
    }
    return list.first;
  }

  Future<List<MediaItem>> seasons(Session s, String seriesId) async {
    final r = await _dio(s)
        .get('/Shows/$seriesId/Seasons', queryParameters: {'userId': s.userId});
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

  /// The episodes around [current] in its series, across season boundaries.
  Future<({MediaItem? previous, MediaItem? next})> neighbours(
      Session s, MediaItem current) async {
    final seriesId = current.seriesId;
    if (current.type != 'Episode' || seriesId == null || seriesId.isEmpty) {
      return (previous: null, next: null);
    }
    final r = await _dio(s).get('/Shows/$seriesId/Episodes', queryParameters: {
      'userId': s.userId,
      // Episodes the server only knows by name cannot be played.
      'isMissing': false,
    });
    return episodeNeighbours(_parse(r.data), current);
  }

  /// [all] stays in the server's order. Numbers are no help: episodes without
  /// one, and specials, would end up in front of the first episode.
  static ({MediaItem? previous, MediaItem? next}) episodeNeighbours(
      List<MediaItem> all, MediaItem current) {
    bool special(MediaItem e) => e.parentIndexNumber == 0;
    final seen = <String>{};
    // Regular episodes lead to regular ones, specials to specials.
    final list = [
      for (final e in all)
        if (special(e) == special(current) && seen.add(e.id)) e,
    ];
    final at = list.indexWhere((e) => e.id == current.id);
    if (at < 0) return (previous: null, next: null);
    return (
      previous: at > 0 ? list[at - 1] : null,
      next: at + 1 < list.length ? list[at + 1] : null,
    );
  }

  /// Section definitions from the Home Screen Sections plugin, in server order.
  Future<List<Map<String, dynamic>>> homeSections(Session s) async {
    final r = await _dio(s)
        .get('/HomeScreen/Sections', queryParameters: {'userId': s.userId});
    final items = ((r.data as Map)['Items'] as List?) ?? const [];
    return items.cast<Map<String, dynamic>>();
  }

  /// The items of one plugin section.
  Future<List<MediaItem>> homeSectionItems(
      Session s, String section, String additionalData) async {
    final r = await _dio(s, timeout: 30)
        .get('/HomeScreen/Section/$section', queryParameters: {
      'userId': s.userId,
      if (additionalData.isNotEmpty) 'additionalData': additionalData,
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

  /// Asks the server how this item should be played with the given bitrate cap.
  /// The server picks direct play when the file fits, otherwise it transcodes
  /// (using whatever hardware acceleration is configured on the SERVER).
  /// [exact]: not a cap but the bitrate to deliver, also for smaller files.
  Future<PlaybackDecision> playbackInfo(
    Session s,
    String itemId, {
    required int maxBitrate,
    bool allowDirect = true,
    String? mediaSourceId,
    int? audioIndex,
    int? subtitleIndex,
    bool exact = false,
  }) async {
    // mpv can play practically any container/codec, so direct play is
    // unrestricted. When transcoding we ask for H.264 + AAC in HLS, which is
    // what every GPU encoder (VAAPI, NVENC, QSV, AMF) and software x264 produce.
    final profile = {
      'Name': 'OrphanJelly',
      'MaxStreamingBitrate': maxBitrate,
      'MaxStaticBitrate': maxBitrate,
      'MusicStreamingTranscodingBitrate': 192000,
      'DirectPlayProfiles': kIsWeb
          ? _browserFiles()
          : [
              {'Type': 'Video'},
              {'Type': 'Audio'},
            ],
      'TranscodingProfiles': [
        {
          'Container': 'ts',
          'Type': 'Video',
          'VideoCodec': 'h264',
          'AudioCodec': 'aac,mp3',
          'Protocol': 'hls',
          'Context': 'Streaming',
          'MaxAudioChannels': '6',
          'MinSegments': 1,
          // Pieces that begin between key frames show up as torn pictures.
          'BreakOnNonKeyFrames': false,
        },
      ],
      'ContainerProfiles': [],
      'CodecProfiles': kIsWeb ? _browserLimits : [],
      'ResponseProfiles': [],
      'SubtitleProfiles': [],
    };

    final body = {
      'UserId': s.userId,
      'MaxStreamingBitrate': maxBitrate,
      'EnableDirectPlay': allowDirect && !exact,
      'EnableDirectStream': allowDirect && !exact,
      if (exact) 'AllowVideoStreamCopy': false,
      'EnableTranscoding': true,
      'AutoOpenLiveStream': false,
      'DeviceProfile': profile,
      if (mediaSourceId != null) 'MediaSourceId': mediaSourceId,
      if (audioIndex != null) 'AudioStreamIndex': audioIndex,
      if (subtitleIndex != null) 'SubtitleStreamIndex': subtitleIndex,
    };

    final r = await _dio(s, timeout: 30).post(
      '/Items/$itemId/PlaybackInfo',
      queryParameters: {'userId': s.userId, 'maxStreamingBitrate': maxBitrate},
      data: body,
    );
    final d = r.data as Map<String, dynamic>;
    if (d['ErrorCode'] != null) {
      throw StateError('Server refused playback: ${d['ErrorCode']}');
    }
    final sources =
        ((d['MediaSources'] as List?) ?? const []).cast<Map<String, dynamic>>();
    if (sources.isEmpty) throw StateError('No playable media source');
    final src = sources.firstWhere(
      (m) => m['Id'] == mediaSourceId,
      orElse: () => sources.first,
    );
    final sid = src['Id'] as String;
    final session = (d['PlaySessionId'] ?? '') as String;

    if (allowDirect && !exact && src['SupportsDirectPlay'] == true) {
      return PlaybackDecision(
        url: videoUrl(s, itemId, sid),
        transcoding: false,
        playSessionId: session,
        sourceId: sid,
      );
    }

    final t = src['TranscodingUrl'] as String?;
    if (t == null || t.isEmpty) {
      throw StateError(
          'Cannot play this item: direct play is not possible and the server offered no transcode. '
          'Check Dashboard > Playback > Transcoding on the server.');
    }
    var url = t.startsWith('http') ? t : '${s.baseUrl}$t';
    final lower = url.toLowerCase();
    if (!lower.contains('api_key=') && !lower.contains('apikey=')) {
      url += '${url.contains('?') ? '&' : '?'}api_key=${s.token}';
    }
    if (exact) url = atBitrate(url, maxBitrate);
    return PlaybackDecision(
      url: url,
      transcoding: true,
      playSessionId: session,
      sourceId: sid,
    );
  }

  /// Makes the server deliver [bitrate] instead of treating it as a limit.
  static String atBitrate(String url, int bitrate) {
    final u = Uri.parse(url);
    const audio = 192000;
    final set = {
      'VideoBitrate': '${bitrate - audio}',
      'AudioBitrate': '$audio',
      // The server ignores a height that comes without a width.
      'MaxWidth': '${(heightFor(bitrate) * 16 / 9).round()}',
      'MaxHeight': '${heightFor(bitrate)}',
      'AllowVideoStreamCopy': 'false',
    };
    final names = {for (final k in set.keys) k.toLowerCase()};
    return u.replace(queryParameters: {
      for (final e in u.queryParametersAll.entries)
        if (!names.contains(e.key.toLowerCase())) e.key: e.value,
      ...set,
    }).toString();
  }

  static ({String base, int speed, DateTime at})? _measured;

  /// What the line to the server carries, in bits per second. Kept for ten
  /// minutes; null when it could not be measured.
  Future<int?> speed(Session s, {bool fresh = false}) async {
    final old = _measured;
    if (!fresh &&
        old != null &&
        old.base == s.baseUrl &&
        DateTime.now().difference(old.at) < const Duration(minutes: 10)) {
      return old.speed;
    }
    try {
      var speed = 0;
      // A small piece first; only fast lines need a big one to show it.
      for (final size in const [500000, 4000000]) {
        final clock = Stopwatch()..start();
        await _dio(s, timeout: 6).get<List<int>>('/Playback/BitrateTest',
            queryParameters: {'size': size},
            options: Options(responseType: ResponseType.bytes));
        speed = size * 8 * 1000000 ~/ (clock.elapsedMicroseconds + 1);
        if (speed < 8000000) break;
      }
      _measured = (base: s.baseUrl, speed: speed, at: DateTime.now());
      return speed;
    } catch (_) {
      return null;
    }
  }

  /// The server forgets places in the first minutes of a title. Continue
  /// Watching should show those as well.
  Future<void> keepEarlyPlace(
      Session s, String id, int ticks, int length) async {
    const second = 10000000;
    if (length < 300 * second || ticks < 30 * second || ticks > length * .1) {
      return;
    }
    await _setPlace(s, id, ticks, DateTime.now().toUtc());
  }

  Future<void> _setPlace(Session s, String id, int ticks, DateTime when) async {
    final body = {
      'PlaybackPositionTicks': ticks,
      'LastPlayedDate': when.toIso8601String(),
    };
    try {
      await _dio(s).post('/UserItems/$id/UserData',
          queryParameters: {'userId': s.userId}, data: body);
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) rethrow;
      await _dio(s).post('/Users/${s.userId}/Items/$id/UserData', data: body);
    }
  }

  /// Saves a place the server missed, unless it was watched elsewhere since.
  Future<bool> savePlace(
      Session s, String id, int ticks, DateTime when) async {
    final r = await _dio(s).get('/Items', queryParameters: {
      'ids': id,
      'userId': s.userId,
      'enableUserData': true,
    });
    final list = (r.data as Map)['Items'] as List;
    if (list.isEmpty) return false;
    final item = list.first as Map;
    final length = (item['RunTimeTicks'] as num?)?.toInt() ?? 0;
    final data = item['UserData'] as Map? ?? const {};
    final last = DateTime.tryParse('${data['LastPlayedDate']}');
    if (last != null && last.isAfter(when.add(const Duration(seconds: 20)))) {
      return false;
    }
    // The same rule as the server's own: the last tenth counts as watched.
    if (length > 0 && ticks > length * .9) {
      await setPlayed(s, id, true);
      return true;
    }
    await _setPlace(s, id, ticks, when);
    return true;
  }

  Map<String, dynamic> _playBody(
          String itemId, PlaybackDecision d, int ticks, bool paused) =>
      {
        'ItemId': itemId,
        'MediaSourceId': d.sourceId,
        'PlaySessionId': d.playSessionId,
        'PositionTicks': ticks,
        'IsPaused': paused,
        'PlayMethod': d.transcoding ? 'Transcode' : 'DirectPlay',
        'CanSeek': true,
      };

  Future<void> reportStart(
      Session s, String itemId, PlaybackDecision d, int ticks) async {
    await _dio(s, timeout: 8)
        .post('/Sessions/Playing', data: _playBody(itemId, d, ticks, false));
  }

  Future<void> reportProgress(Session s, String itemId, PlaybackDecision d,
      int ticks, bool paused) async {
    await _dio(s, timeout: 8).post('/Sessions/Playing/Progress',
        data: _playBody(itemId, d, ticks, paused));
  }

  Future<void> reportStop(
      Session s, String itemId, PlaybackDecision d, int ticks) async {
    await _dio(s, timeout: 8).post('/Sessions/Playing/Stopped',
        data: _playBody(itemId, d, ticks, false));
  }
}
