import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import '../kids.dart';
import 'device_identity.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/jellyfin_api.dart';
import '../universe/universe_models.dart';
import '../universe/universe_rules.dart';

String get _client => DeviceIdentity.authHeader;
const _fields = 'PremiereDate,ProductionYear,Genres,ProviderIds';
const _prefsKey = 'universes_ov';

class UniverseApi {
  Dio _dio(Session s, {int timeout = 30}) => Dio(BaseOptions(
        baseUrl: s.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: Duration(seconds: timeout),
        headers: {'Authorization': '$_client, Token="${s.token}"'},
      ))
        ..interceptors.add(KidsFilter(s, keepGroups: true));

  List<UniverseItem> _parse(dynamic data) {
    final list =
        data is Map ? (data['Items'] as List? ?? const []) : (data as List);
    return list
        .map((e) => UniverseItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static bool _real(UniverseItem i) => !const {
        'BoxSet',
        'Playlist',
        'Folder',
        'CollectionFolder',
      }.contains(i.type);

  Future<void> _runPool<T>(
    List<T> items,
    Future<void> Function(T) fn, {
    int concurrency = 4,
  }) async {
    if (items.isEmpty) return;
    var next = 0;
    await Future.wait(
        List.generate(math.min(concurrency, items.length), (_) async {
      while (true) {
        final index = next++;
        if (index >= items.length) break;
        await fn(items[index]);
      }
    }));
  }

  Future<UniverseSource> loadLibrary(
    Session session, {
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('Reading collections and playlists…');
    final dio = _dio(session);
    final responses = await Future.wait([
      dio.get('/Users/${session.userId}/Items', queryParameters: {
        'includeItemTypes': 'BoxSet',
        'recursive': true,
      }),
      dio.get('/Users/${session.userId}/Items', queryParameters: {
        'includeItemTypes': 'Playlist',
        'recursive': true,
      }),
    ]);
    final rawBoxes = _parse(responses[0].data);
    final rawPlaylists = _parse(responses[1].data);

    var done = 0;
    final boxItems =
        List<List<UniverseItem>?>.filled(rawBoxes.length, null);
    await _runPool<int>(
      List.generate(rawBoxes.length, (i) => i),
      (index) async {
        final box = rawBoxes[index];
        try {
          final r = await dio.get('/Users/${session.userId}/Items',
              queryParameters: {
                'parentId': box.id,
                'fields': _fields,
              });
          boxItems[index] = _parse(r.data).where(_real).toList()..sort(byDate);
        } catch (_) {
          boxItems[index] = <UniverseItem>[];
        }
        done++;
        onProgress?.call('Reading collections… $done/${rawBoxes.length}');
      },
    );
    final boxes = <UniverseBox>[];
    for (var i = 0; i < rawBoxes.length; i++) {
      final items = boxItems[i] ?? const <UniverseItem>[];
      if (items.isNotEmpty) {
        boxes.add(UniverseBox(
            id: rawBoxes[i].id, name: rawBoxes[i].name, items: items));
      }
    }

    final playlistItems =
        List<List<UniverseItem>?>.filled(rawPlaylists.length, null);
    await _runPool<int>(
      List.generate(rawPlaylists.length, (i) => i),
      (index) async {
        final playlist = rawPlaylists[index];
        try {
          final r = await dio.get('/Playlists/${playlist.id}/Items',
              queryParameters: {
                'userId': session.userId,
                'fields': _fields,
              });
          playlistItems[index] =
              _parse(r.data).where(_real).toList();
        } catch (_) {
          playlistItems[index] = <UniverseItem>[];
        }
      },
    );
    final playlists = <UniversePlaylist>[];
    for (var i = 0; i < rawPlaylists.length; i++) {
      playlists.add(UniversePlaylist(
        id: rawPlaylists[i].id,
        name: rawPlaylists[i].name,
        items: playlistItems[i] ?? const <UniverseItem>[],
      ));
    }

    onProgress?.call('Scanning your library…');
    final library = <UniverseItem>[];
    try {
      for (var start = 0;; start += 1000) {
        final r = await dio.get('/Users/${session.userId}/Items',
            queryParameters: {
              'includeItemTypes': 'Movie,Series',
              'recursive': true,
              'sortBy': 'SortName',
              'startIndex': start,
              'limit': 1000,
              'fields': _fields,
            });
        final page = _parse(r.data).where(_real).toList();
        library.addAll(page);
        final data = r.data;
        final sent = data is Map ? data['SentCount'] as int? : null;
        if ((sent ?? page.length) < 1000) break;
      }
    } catch (_) {
      // A very large or unusual library should still show collections.
    }

    // Franchise sweeps from the built-in rules, plus studio queries.
    final extras = <UniverseExtra>[];
    var ruleIndex = 0;
    for (final rule in sharedRules) {
      ruleIndex++;
      final merged = <String, UniverseItem>{};
      for (final item in library.where((i) => hitItem(rule, i))) {
        merged[item.key] = item;
      }
      for (final studio in rule.studios) {
        try {
          final r = await dio.get('/Users/${session.userId}/Items',
              queryParameters: {
                'includeItemTypes': 'Movie,Series',
                'recursive': true,
                'studios': studio,
                'fields': _fields,
              });
          for (final item in _parse(r.data).where(_real)) {
            merged[item.key] = item;
          }
        } catch (_) {}
      }
      extras.add(UniverseExtra(rule: rule.name, items: merged.values.toList()));
      onProgress?.call('Matching franchises… $ruleIndex/${sharedRules.length}');
    }

    return UniverseSource(
      boxes: boxes,
      playlists: playlists,
      extra: extras,
      library: library,
    );
  }

  Future<UniverseOverrides> loadOverrides(Session? session) async {
    UniverseOverrides? local;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          local = UniverseOverrides.fromJson(decoded.cast<String, dynamic>());
        }
      }
    } catch (_) {}

    if (session != null) {
      try {
        final r = await _dio(session, timeout: 8).get(
          '/DisplayPreferences/universes',
          queryParameters: {'userId': session.userId, 'client': 'universes'},
        );
        final data = r.data;
        if (data is Map) {
          final custom = data['CustomPrefs'];
          final config = custom is Map ? custom['config'] : null;
          if (config is String && config.isNotEmpty) {
            final decoded = jsonDecode(config);
            if (decoded is Map) {
              return UniverseOverrides.fromJson(decoded.cast<String, dynamic>());
            }
          }
        }
      } catch (_) {}
    }
    return local ?? UniverseOverrides();
  }

  Future<bool> saveOverridesLocal(UniverseOverrides overrides) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(overrides.toJson()));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveOverridesServer(
      Session session, UniverseOverrides overrides) async {
    try {
      final r = await _dio(session, timeout: 10).post(
        '/DisplayPreferences/universes',
        queryParameters: {'userId': session.userId, 'client': 'universes'},
        data: {
          'Id': 'universes',
          'Client': 'universes',
          'CustomPrefs': {'config': jsonEncode(overrides.toJson())},
        },
      );
      return r.statusCode != null && r.statusCode! >= 200 && r.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  /// All real episodes of a series, in server order.
  Future<List<UniverseItem>> seriesEpisodes(
      Session session, String seriesId) async {
    try {
      final r = await _dio(session).get('/Shows/$seriesId/Episodes',
          queryParameters: {'userId': session.userId});
      return _parse(r.data)
          .where((e) => e.locationType != 'Virtual')
          .toList();
    } catch (_) {
      return <UniverseItem>[];
    }
  }
}
