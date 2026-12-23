import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../browser.dart' show inShell, pageOrigin;

/// Normalizes a Seerr server address so it can be used as an API base URL.
String normalizeSeerrUrl(String input) {
  var u = input.trim();
  if (u.isEmpty) return u;
  if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'http://$u';
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  return u;
}

/// Connection details for an Overseerr / Jellyseerr / Seerr server.
///
/// Only [baseUrl] is required to reach the server. Authenticated calls use
/// either a signed-in session cookie or an optional API key.
class SeerrConfig {
  final String baseUrl;
  final String apiKey;
  final String sessionCookie;
  const SeerrConfig({
    required this.baseUrl,
    this.apiKey = '',
    this.sessionCookie = '',
  });

  String get normalizedUrl => normalizeSeerrUrl(baseUrl);

  bool get hasApiKey => apiKey.trim().isNotEmpty;
  bool get hasSession => sessionCookie.trim().isNotEmpty;
  bool get isAuthenticated => hasApiKey || hasSession;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SeerrConfig &&
          runtimeType == other.runtimeType &&
          normalizedUrl == other.normalizedUrl &&
          apiKey == other.apiKey &&
          sessionCookie == other.sessionCookie;

  @override
  int get hashCode => Object.hash(normalizedUrl, apiKey, sessionCookie);
}

enum SeerrLoginMethod { jellyfin, local }

class SeerrLoginResult {
  final String sessionCookie;
  final String? displayName;
  final String? email;
  final int? userId;
  const SeerrLoginResult({
    required this.sessionCookie,
    this.displayName,
    this.email,
    this.userId,
  });
}

/// Extracts the `connect.sid=...` pair from a login response's Set-Cookie
/// headers. Returns null when no session cookie was issued.
String? extractSeerrSessionCookie(Map<String, List<String>> headers) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() != 'set-cookie') continue;
    for (final raw in entry.value) {
      final pair = raw.split(';').first.trim();
      if (pair.startsWith('connect.sid=') &&
          pair.length > 'connect.sid='.length) {
        return pair;
      }
    }
  }
  return null;
}

class SeerrApiException implements Exception {
  final String message;
  final int? statusCode;
  const SeerrApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class SeerrStatus {
  final String version;
  final String? appTitle;
  const SeerrStatus({required this.version, this.appTitle});
}

enum SeerrDiscover { trending, movies, tv }

class SeerrMedia {
  final int tmdbId;
  final int? tvdbId;
  final String mediaType;
  final String title;
  final String overview;
  final String? posterPath;
  final String? releaseDate;
  final double? voteAverage;
  final int? mediaStatus;

  const SeerrMedia({
    required this.tmdbId,
    this.tvdbId,
    required this.mediaType,
    required this.title,
    this.overview = '',
    this.posterPath,
    this.releaseDate,
    this.voteAverage,
    this.mediaStatus,
  });

  bool get isTv => mediaType == 'tv';
  String get typeLabel => isTv ? 'TV' : 'Movie';

  /// TMDB media status: 1 unknown, 2 pending, 3 processing, 4 partial,
  /// 5 available, 6 blacklisted.
  bool get canRequest => mediaStatus == null || mediaStatus == 1;

  bool get isAvailable => mediaStatus == 4 || mediaStatus == 5;

  String get requestStatusLabel => switch (mediaStatus) {
        2 => 'Requested',
        3 => 'Processing',
        4 => 'Partially available',
        5 => 'Available',
        6 => 'Unavailable',
        _ => 'Not requested',
      };

  String? get year {
    final raw = releaseDate;
    if (raw == null || raw.length < 4) return null;
    return raw.substring(0, 4);
  }

  String get key => '$mediaType:$tmdbId';

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static String? _asString(dynamic value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  factory SeerrMedia.fromJson(Map<String, dynamic> raw,
      {String? fallbackType}) {
    var mediaType = _asString(raw['mediaType']) ??
        _asString(raw['media_type']) ??
        fallbackType ??
        'movie';
    mediaType = mediaType.toLowerCase();
    if (mediaType == 'tvshow' || mediaType == 'series') mediaType = 'tv';
    if (mediaType != 'movie' && mediaType != 'tv') {
      mediaType = raw['name'] != null && raw['title'] == null ? 'tv' : 'movie';
    }

    final id = _asInt(raw['tmdbId']) ??
        _asInt(raw['tmdb_id']) ??
        _asInt(raw['id']) ??
        0;

    final mediaInfo = raw['mediaInfo'] ?? raw['media_info'];
    int? status;
    if (mediaInfo is Map) {
      status = _asInt(mediaInfo['status']);
    }
    if (status == null)
      status = _asInt(raw['mediaStatus']) ?? _asInt(raw['media_status']);

    final title = _asString(raw['title']) ??
        _asString(raw['name']) ??
        _asString(raw['originalTitle']) ??
        _asString(raw['originalName']) ??
        'Untitled';

    return SeerrMedia(
      tmdbId: id,
      tvdbId: _asInt(raw['tvdbId']) ?? _asInt(raw['tvdb_id']),
      mediaType: mediaType,
      title: title,
      overview: _asString(raw['overview']) ?? '',
      posterPath: _asString(raw['posterPath']) ?? _asString(raw['poster_path']),
      releaseDate: _asString(raw['releaseDate']) ??
          _asString(raw['release_date']) ??
          _asString(raw['firstAirDate']) ??
          _asString(raw['first_air_date']),
      voteAverage:
          _asDouble(raw['voteAverage']) ?? _asDouble(raw['vote_average']),
      mediaStatus: status,
    );
  }
}

String? seerrImageUrl(String? path, {String size = 'w342'}) {
  if (path == null || path.trim().isEmpty) return null;
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  final cleaned = path.startsWith('/') ? path : '/$path';
  return 'https://image.tmdb.org/t/p/$size$cleaned';
}

class SeerrRequest {
  final int id;
  final int? tmdbId;
  final int status;
  final String mediaType;
  final String title;
  final String? posterPath;
  final String requestedBy;
  final DateTime? createdAt;
  final bool is4k;
  final String? seasonsLabel;

  const SeerrRequest({
    required this.id,
    this.tmdbId,
    required this.status,
    required this.mediaType,
    required this.title,
    this.posterPath,
    required this.requestedBy,
    this.createdAt,
    this.is4k = false,
    this.seasonsLabel,
  });

  bool get isTv => mediaType == 'tv';

  /// Overseerr / Jellyseerr request status codes.
  String get statusLabel => switch (status) {
        1 => 'Pending',
        2 => 'Approved',
        3 => 'Declined',
        4 => 'Failed',
        5 => 'Completed',
        _ => 'Unknown',
      };

  bool get isFailed => status == 3 || status == 4;
  bool get isPending => status == 1;
  bool get isComplete => status == 5;
}

abstract class SeerrApiClient {
  Future<SeerrStatus> status(SeerrConfig config);
  Future<SeerrLoginResult> login(
    SeerrConfig config, {
    required SeerrLoginMethod method,
    required String identifier,
    required String password,
  });
  Future<List<SeerrMedia>> discover(
    SeerrConfig config,
    SeerrDiscover kind, {
    int page = 1,
  });
  Future<List<SeerrMedia>> search(
    SeerrConfig config,
    String query, {
    int page = 1,
  });
  Future<List<SeerrRequest>> requests(SeerrConfig config, {int take = 20});
  Future<void> createRequest(SeerrConfig config, SeerrMedia media);
}

class SeerrApi implements SeerrApiClient {
  Dio _dio(SeerrConfig config,
      {Duration timeout = const Duration(seconds: 10)}) {
    final base = config.normalizedUrl;
    if (base.isEmpty) {
      throw const SeerrApiException('Seerr server URL is not configured');
    }
    final headers = <String, String>{'Accept': 'application/json'};
    // A signed-in user session takes precedence over the admin API key so
    // requests are attributed to the signed-in account.
    if (inShell && config.hasSession) {
      headers['X-OJ-Cookie'] = config.sessionCookie.trim();
    } else if (kIsWeb && config.hasSession) {
      // The browser keeps and sends the sign-in itself.
    } else if (config.hasSession) {
      headers['Cookie'] = config.sessionCookie.trim();
    } else if (config.hasApiKey) {
      headers['X-Api-Key'] = config.apiKey.trim();
    }
    return Dio(
      BaseOptions(
        baseUrl:
            inShell ? '$pageOrigin/net/${base.replaceFirst('://', '/')}' : base,
        connectTimeout: timeout,
        receiveTimeout: timeout,
        headers: headers,
      ),
    );
  }

  Never _throwDio(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    String? serverMessage;
    if (data is Map) {
      serverMessage = (data['message'] ?? data['error'])?.toString().trim();
      if (serverMessage != null && serverMessage.isEmpty) serverMessage = null;
    }
    if (serverMessage != null) {
      throw SeerrApiException(serverMessage, statusCode: status);
    }
    if (status == 401 || status == 403) {
      throw SeerrApiException(
        'The Seerr server rejected the API key or sign-in.',
        statusCode: status,
      );
    }
    if (status == 404) {
      throw SeerrApiException(
        'The Seerr server was not found at that address.',
        statusCode: status,
      );
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      throw SeerrApiException(
        'The Seerr server did not respond in time.',
        statusCode: status,
      );
    }
    if (error.type == DioExceptionType.connectionError ||
        (inShell && status == 502)) {
      throw SeerrApiException(
        kIsWeb && !inShell
            ? 'This page may not talk to that address. Ask whoever set it up to '
                'add Seerr to the OrphanJelly helper (see its guide).'
            : 'Could not connect to the Seerr server.',
        statusCode: status,
      );
    }
    if (status != null) {
      throw SeerrApiException(
        'Seerr request failed (HTTP $status).',
        statusCode: status,
      );
    }
    throw SeerrApiException(error.message ?? 'Seerr request failed.');
  }

  Future<Response<dynamic>> _guard(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      return await call();
    } on SeerrApiException {
      rethrow;
    } on DioException catch (e) {
      _throwDio(e);
    } catch (e) {
      throw SeerrApiException('Seerr request failed: $e');
    }
  }

  @override
  Future<SeerrStatus> status(SeerrConfig config) async {
    final dio = _dio(config, timeout: const Duration(seconds: 8));
    final response = await _guard(() => dio.get('/api/v1/status'));
    final data = response.data;
    final map = data is Map ? data : const <dynamic, dynamic>{};
    String? appTitle;
    // Public settings are optional; status still works when they are disabled.
    try {
      final pub = await _guard(
        () => dio.get('/api/v1/settings/public'),
      );
      if (pub.data is Map) {
        final title = (pub.data as Map)['appTitle'];
        if (title is String && title.trim().isNotEmpty) appTitle = title;
      }
    } catch (_) {}
    return SeerrStatus(
      version: (map['version'] ?? 'unknown').toString(),
      appTitle: appTitle,
    );
  }

  @override
  Future<SeerrLoginResult> login(
    SeerrConfig config, {
    required SeerrLoginMethod method,
    required String identifier,
    required String password,
  }) async {
    final id = identifier.trim();
    if (id.isEmpty) {
      throw SeerrApiException(
        method == SeerrLoginMethod.local
            ? 'Enter your Seerr account email.'
            : 'Enter your Jellyfin username.',
      );
    }
    final dio = _dio(
      SeerrConfig(baseUrl: config.normalizedUrl),
      timeout: const Duration(seconds: 15),
    );
    final path = switch (method) {
      SeerrLoginMethod.local => '/api/v1/auth/local',
      SeerrLoginMethod.jellyfin => '/api/v1/auth/jellyfin',
    };
    final body = switch (method) {
      SeerrLoginMethod.local => {
          'email': id,
          'password': password,
        },
      SeerrLoginMethod.jellyfin => {
          'username': id,
          'email': id,
          'password': password,
        },
    };
    final response = await _guard(
      () => dio.post<dynamic>(
        path,
        data: body,
        options: Options(
          headers: {'Content-Type': 'application/json'},
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      ),
    );
    // Browsers hide the sign-in from the page but do send it.
    final cookie = extractSeerrSessionCookie(response.headers.map) ??
        extractSeerrSessionCookie(
            {'set-cookie': response.headers['x-oj-set-cookie'] ?? const []}) ??
        (kIsWeb && !inShell ? 'connect.sid=browser' : null);
    if (cookie == null) {
      throw const SeerrApiException(
        'Signed in, but the Seerr server did not return a session cookie.',
      );
    }
    final data = response.data;
    final map = data is Map ? data : const <dynamic, dynamic>{};
    String? displayName;
    String? email;
    int? userId;
    if (data is Map) {
      displayName = _string(map['displayName']) ??
          _string(map['username']) ??
          _string(map['jellyfinUsername']) ??
          _string(map['plexUsername']) ??
          _string(map['email']);
      email = _string(map['email']);
      userId = _int(map['id']);
    }
    return SeerrLoginResult(
      sessionCookie: cookie,
      displayName: displayName,
      email: email,
      userId: userId,
    );
  }

  @override
  Future<List<SeerrMedia>> discover(
    SeerrConfig config,
    SeerrDiscover kind, {
    int page = 1,
  }) async {
    final path = switch (kind) {
      SeerrDiscover.trending => '/api/v1/discover/trending',
      SeerrDiscover.movies => '/api/v1/discover/movies',
      SeerrDiscover.tv => '/api/v1/discover/tv',
    };
    final fallbackType = switch (kind) {
      SeerrDiscover.trending => null,
      SeerrDiscover.movies => 'movie',
      SeerrDiscover.tv => 'tv',
    };
    final dio = _dio(config);
    final response = await _guard(
      () => dio.get<dynamic>(path, queryParameters: {'page': page}),
    );
    final data = response.data;
    final results = data is Map && data['results'] is List
        ? data['results'] as List
        : const <dynamic>[];
    return [
      for (final raw in results)
        if (raw is Map)
          SeerrMedia.fromJson(
            Map<String, dynamic>.from(raw),
            fallbackType: fallbackType,
          ),
    ].where((m) => m.tmdbId > 0).toList();
  }

  @override
  Future<List<SeerrMedia>> search(
    SeerrConfig config,
    String query, {
    int page = 1,
  }) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) return const [];
    final dio = _dio(config);
    final response = await _guard(
      () => dio.get<dynamic>(
        '/api/v1/search',
        queryParameters: {'query': cleaned, 'page': page},
      ),
    );
    final data = response.data;
    final results = data is Map && data['results'] is List
        ? data['results'] as List
        : const <dynamic>[];
    final items = <SeerrMedia>[];
    for (final raw in results) {
      if (raw is! Map) continue;
      final type = (raw['mediaType'] ?? raw['media_type'] ?? '').toString();
      if (type == 'person') continue;
      final media = SeerrMedia.fromJson(Map<String, dynamic>.from(raw));
      if (media.tmdbId > 0) items.add(media);
    }
    return items;
  }

  @override
  Future<List<SeerrRequest>> requests(
    SeerrConfig config, {
    int take = 20,
  }) async {
    final dio = _dio(config);
    final response = await _guard(
      () => dio.get<dynamic>(
        '/api/v1/request',
        queryParameters: {
          'take': take,
          'skip': 0,
          'sort': 'added',
          'filter': 'all',
        },
      ),
    );
    final data = response.data;
    final results = data is Map && data['results'] is List
        ? data['results'] as List
        : const <dynamic>[];
    final parsed = <SeerrRequest>[];
    for (final raw in results) {
      if (raw is! Map) continue;
      parsed.add(_parseRequest(Map<String, dynamic>.from(raw)));
    }
    return _enrichRequestTitles(config, parsed);
  }

  SeerrRequest _parseRequest(Map<String, dynamic> raw) {
    final media = raw['media'] is Map
        ? Map<String, dynamic>.from(raw['media'] as Map)
        : const <String, dynamic>{};
    final requestedBy = raw['requestedBy'] ?? raw['requested_by'];
    final user = requestedBy is Map ? requestedBy : const <dynamic, dynamic>{};
    var type =
        (raw['type'] ?? media['mediaType'] ?? media['media_type'] ?? 'movie')
            .toString()
            .toLowerCase();
    if (type == 'tvshow' || type == 'series') type = 'tv';
    if (type != 'movie' && type != 'tv') type = 'movie';

    String? title = _string(media['title']) ?? _string(media['name']);
    title ??= _string(raw['title']) ?? _string(raw['name']);
    final tmdbId = _int(media['tmdbId']) ?? _int(media['tmdb_id']);
    final id = _int(raw['id']) ?? 0;
    title ??= tmdbId != null
        ? '${type == 'tv' ? 'Series' : 'Movie'} #$tmdbId'
        : '${type == 'tv' ? 'Series' : 'Movie'} request #$id';

    final seasons = raw['seasons'] ?? media['seasons'];
    String? seasonsLabel;
    if (seasons is List && seasons.isNotEmpty) {
      final numbers = <String>[];
      for (final s in seasons) {
        if (s is Map) {
          final n = _int(s['seasonNumber']) ??
              _int(s['season_number']) ??
              _int(s['number']);
          if (n != null) numbers.add('$n');
        } else if (s is num) {
          numbers.add('${s.toInt()}');
        }
      }
      if (numbers.isNotEmpty) seasonsLabel = 'Seasons ${numbers.join(', ')}';
    }

    return SeerrRequest(
      id: id,
      tmdbId: tmdbId,
      status: _int(raw['status']) ?? 0,
      mediaType: type,
      title: title,
      posterPath: _string(media['posterPath']) ??
          _string(media['poster_path']) ??
          _string(raw['posterPath']) ??
          _string(raw['poster_path']),
      requestedBy: _string(user['displayName']) ??
          _string(user['username']) ??
          _string(user['email']) ??
          'Someone',
      createdAt: DateTime.tryParse((raw['createdAt'] ?? '').toString()),
      is4k: raw['is4k'] == true,
      seasonsLabel: seasonsLabel,
    );
  }

  Future<List<SeerrRequest>> _enrichRequestTitles(
    SeerrConfig config,
    List<SeerrRequest> requests,
  ) async {
    final futures = <Future<SeerrRequest>>[];
    for (final req in requests) {
      final generic =
          req.title.startsWith('Movie ') || req.title.startsWith('Series ');
      if (!generic || req.tmdbId == null) {
        futures.add(Future.value(req));
      } else {
        futures.add(_lookupRequest(config, req));
      }
    }
    return Future.wait(futures);
  }

  Future<SeerrRequest> _lookupRequest(
    SeerrConfig config,
    SeerrRequest req,
  ) async {
    final id = req.tmdbId!;
    final path = req.isTv ? '/api/v1/tv/$id' : '/api/v1/movie/$id';
    try {
      final dio = _dio(config, timeout: const Duration(seconds: 5));
      final response = await _guard(
        () => dio.get<dynamic>(path, queryParameters: {'language': 'en'}),
      );
      final data = response.data;
      if (data is! Map) return req;
      final title = _string(data['title']) ??
          _string(data['name']) ??
          _string(data['originalTitle']) ??
          _string(data['originalName']);
      return SeerrRequest(
        id: req.id,
        tmdbId: req.tmdbId,
        status: req.status,
        mediaType: req.mediaType,
        title: title ?? req.title,
        posterPath: req.posterPath ??
            _string(data['posterPath']) ??
            _string(data['poster_path']),
        requestedBy: req.requestedBy,
        createdAt: req.createdAt,
        is4k: req.is4k,
        seasonsLabel: req.seasonsLabel,
      );
    } catch (_) {
      return req;
    }
  }

  @override
  Future<void> createRequest(SeerrConfig config, SeerrMedia media) async {
    if (media.tmdbId <= 0) {
      throw const SeerrApiException('This title has no Seerr media id.');
    }
    final dio = _dio(config);
    final body = <String, dynamic>{
      'mediaType': media.mediaType,
      'mediaId': media.tmdbId,
      'is4k': false,
    };
    if (media.isTv) {
      body['seasons'] = 'all';
      if (media.tvdbId != null) body['tvdbId'] = media.tvdbId;
    }
    await _guard(
      () => dio.post<dynamic>(
        '/api/v1/request',
        data: body,
        options: Options(
          headers: {'Content-Type': 'application/json'},
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      ),
    );
  }

  static String? _string(dynamic value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  static int? _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
