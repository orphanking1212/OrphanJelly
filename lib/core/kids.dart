import 'package:dio/dio.dart';
import 'api/device_identity.dart';
import 'api/jellyfin_api.dart' show Session;

/// (highest age, label)
const List<(int, String)> kKidsAges = [
  (0, 'All ages (G, TV-G, U, 0)'),
  (7, 'Up to 7 (TV-Y7, 6, 7)'),
  (10, 'Up to 10 (PG, TV-PG)'),
  (13, 'Up to 13 (PG-13, 12, 12A)'),
  (15, 'Up to 15 (TV-14, 15, M)'),
  (17, 'Up to 17 (R, TV-MA, 16)'),
];

const _ages = {
  'G': 0, 'TV-G': 0, 'TV-Y': 0, 'U': 0, 'E': 0, 'AL': 0, 'A': 0, 'L': 0, 'T': 0, 'ALL': 0, 'ALL AGES': 0, 'TP': 0, 'ATP': 0, 'APTA': 0, 'TE': 0, 'BTL': 0,
  'TV-Y7': 7, 'TV-Y7-FV': 7, 'PG': 10, 'TV-PG': 10, 'GP': 10, 'PG-13': 13, 'TV-14': 14, 'M': 15, 'MA': 17, 'R': 17, 'TV-MA': 17,
  'NC-17': 18, 'X': 18, 'XX': 18, 'XXX': 18, 'AO': 18, 'R18': 18, 'R18+': 18, 'X18+': 18,
};

/// The age a rating is meant for, or null when it says nothing (missing,
/// "Not Rated" or unknown). The TV and Roku apps hold the same table.
int? ratingAge(String? rating) {
  var r = (rating ?? '').trim().toUpperCase();
  if (r.isEmpty) return null;
  if (_ages.containsKey(r)) return _ages[r];
  // "DE-12", "GB:PG", "FSK 16"
  r = r.replaceFirst(RegExp(r'^(FSK|[A-Z]{2})[-: /]+'), '');
  if (_ages.containsKey(r)) return _ages[r];
  final number = RegExp(r'^[A-Z]{0,4}[- ]?(\d{1,2})[A-Z+]{0,3}$').firstMatch(r);
  return number == null ? null : int.parse(number[1]!);
}

/// What kids mode allows. Kept up to date by the settings.
class Kids {
  static bool on = false;
  static int age = 10;

  /// Whether titles without a rating are shown.
  static bool unrated = false;

  static bool allows(int? rated) => !on || (rated == null ? unrated : rated <= age);
}

class KidsBlocked implements Exception {
  const KidsBlocked();
  @override
  String toString() => 'This title is not available in kids mode.';
}

/// Takes what kids mode hides out of every answer of the server, so that no
/// screen, search or remote control has to think of it.
class KidsFilter extends Interceptor {
  final Session session;

  /// Keeps collections and playlists that have no rating of their own.
  final bool keepGroups;
  KidsFilter(this.session, {this.keepGroups = false});

  static const _titles = {'Movie', 'Series', 'Season', 'Episode', 'Video', 'MusicVideo', 'Trailer', 'Program', 'Recording', 'TvChannel'};
  static const _groups = {'BoxSet', 'Playlist'};

  /// Ratings of shows: episodes and seasons rarely carry their own.
  static final Map<String, String?> _shows = {};

  static bool _judged(dynamic i) => i is Map && i['Id'] is String && (_titles.contains(i['Type']) || _groups.contains(i['Type']));

  static Future<void> _loadShows(Session s, Iterable<String> ids) async {
    final missing = [for (final id in ids.toSet()) if (!_shows.containsKey('${s.baseUrl}$id')) id];
    for (var at = 0; at < missing.length; at += 50) {
      final some = missing.skip(at).take(50);
      try {
        final r = await Dio(BaseOptions(
          baseUrl: s.baseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          headers: {'Authorization': '${DeviceIdentity.authHeader}, Token="${s.token}"'},
        )).get('/Items', queryParameters: {'ids': some.join(','), 'userId': s.userId});
        for (final i in r.data['Items'] as List) {
          _shows['${s.baseUrl}${i['Id']}'] = i['OfficialRating'] as String?;
        }
      } catch (_) {
        // Unknown for now, which counts as not rated.
      }
    }
  }

  /// The strictest of the title's own rating and its show's.
  static int? _age(Session s, Map i) {
    final own = ratingAge(i['OfficialRating'] as String?);
    final show = i['SeriesId'] == null ? null : ratingAge(_shows['${s.baseUrl}${i['SeriesId']}']);
    if (own == null || show == null) return own ?? show;
    return own > show ? own : show;
  }

  /// The age a download is meant for, to be kept next to it.
  static Future<int?> ageOf(Session s, String? rating, String? seriesId) async {
    if (seriesId != null) await _loadShows(s, [seriesId]);
    return _age(s, {'OfficialRating': rating, 'SeriesId': seriesId});
  }

  /// Short lists ask for more, so that hidden titles leave no gaps.
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final limit = options.queryParameters['limit'];
    if (Kids.on && limit is int && !options.queryParameters.containsKey('startIndex')) {
      options.extra['limit'] = limit;
      options.queryParameters['limit'] = limit * 6;
    }
    handler.next(options);
  }

  bool _allows(dynamic i) {
    if (!_judged(i)) return true;
    final age = _age(session, i as Map);
    return Kids.allows(age) || (age == null && keepGroups && _groups.contains(i['Type']));
  }

  @override
  Future<void> onResponse(Response response, ResponseInterceptorHandler handler) async {
    final data = response.data;
    if (!Kids.on) return handler.next(response);
    final list = data is List ? data : data is Map && data['Items'] is List ? data['Items'] as List : null;
    final found = [...?list, if (list == null) data].where(_judged);
    if (found.isEmpty) return handler.next(response);
    await _loadShows(session, [for (final i in found) if (i['SeriesId'] is String) i['SeriesId'] as String]);
    if (list == null) {
      if (_allows(data)) return handler.next(response);
      return handler.reject(DioException(requestOptions: response.requestOptions, error: const KidsBlocked(), message: '${const KidsBlocked()}'));
    }
    final kept = list.where(_allows).take(response.requestOptions.extra['limit'] as int? ?? list.length).toList();
    // Paging goes by what the server sent, not by what is left of it.
    response.data = data is List ? kept : {...data as Map<String, dynamic>, 'Items': kept, 'SentCount': list.length};
    handler.next(response);
  }
}
