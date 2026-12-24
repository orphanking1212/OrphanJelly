import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'kids.dart';
import 'platform.dart';
import 'api/jellyfin_api.dart';
import 'api/media_api.dart';

class Download {
  final String id, title;
  double progress; // 1 = finished
  String? error;
  int positionMs; // where watching stopped
  final int? age; // who it is meant for, for kids mode

  /// Separate subtitle files saved next to the video: (file name, label).
  List<(String, String)> subtitles;
  Download(this.id, this.title,
      {this.progress = 0, this.positionMs = 0, this.age, this.subtitles = const []});

  factory Download.fromJson(Map<String, dynamic> j) => Download(
        '${j['id']}',
        '${j['title']}',
        progress: 1,
        positionMs: (j['position'] as num?)?.toInt() ?? 0,
        age: (j['age'] as num?)?.toInt(),
        subtitles: [
          for (final s in j['subtitles'] as List? ?? const [])
            ('${s['file']}', '${s['label']}'),
        ],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'position': positionMs,
        if (age != null) 'age': age,
        'subtitles': [
          for (final s in subtitles) {'file': s.$1, 'label': s.$2},
        ],
      };
}

/// Titles saved on this device, with an index file of the finished ones.
class Downloads {
  static final list = ValueNotifier<List<Download>>([]);
  static Future<void>? _loaded;

  static Future<Directory> _dir() async => Directory(
          '${(await getApplicationSupportDirectory()).path}/downloads')
      .create(recursive: true);

  static Future<File> file(String id) async =>
      File('${(await _dir()).path}/$id.media');

  static Future<File> subtitle(String name) async =>
      File('${(await _dir()).path}/$name');

  static Future<void> setPosition(String id, Duration position) async {
    final d = find(id);
    if (d == null) return;
    d.positionMs = position.inMilliseconds;
    await _save();
  }

  static Future<File> poster(String id) async =>
      File('${(await _dir()).path}/$id.jpg');

  static Future<void> load() => _loaded ??= () async {
        try {
          final index = File('${(await _dir()).path}/index.json');
          if (!await index.exists()) return;
          list.value = [
            for (final e in jsonDecode(await index.readAsString()) as List)
              Download.fromJson(e as Map<String, dynamic>),
          ];
        } catch (e) {
          debugPrint('[JL] downloads index: $e');
        }
      }();

  static Download? find(String id) {
    for (final d in list.value) {
      if (d.id == id) return d;
    }
    return null;
  }

  static void _changed() => list.value = [...list.value];

  static Future<void> _save() async {
    final index = File('${(await _dir()).path}/index.json');
    await index.writeAsString(jsonEncode([
      for (final d in list.value)
        if (d.progress == 1) d.toJson(),
    ]));
  }

  static Future<void> start(Session s, MediaItem item) async {
    await load();
    final old = find(item.id);
    if (old != null && old.error == null) return;
    final title = item.seriesName == null
        ? item.name
        : '${item.seriesName} - ${item.name}';
    final d = Download(item.id, title,
        age: await KidsFilter.ageOf(s, item.officialRating, item.seriesId));
    list.value = [...list.value.where((x) => x.id != item.id), d];
    final target = await file(item.id);
    final part = File('${target.path}.part');
    try {
      try {
        await Dio().download(
            imageUrl(s, item.id), (await poster(item.id)).path);
      } catch (_) {}
      final subs = <(String, String)>[];
      for (final sub in item.externalSubs) {
        try {
          final url = MediaApi()
              .subtitleUrl(s, item.id, item.mediaSourceId ?? item.id, sub);
          final ext = Uri.parse(url).path.split('.').last;
          final name = '${item.id}.${sub.index}.$ext';
          await Dio().download(url, (await subtitle(name)).path);
          subs.add((name, sub.title));
        } catch (e) {
          debugPrint('[JL] subtitle download failed: ${e.runtimeType}');
        }
      }
      d.subtitles = subs;
      var shown = 0;
      await Dio().download(
        '${s.baseUrl}/Items/${item.id}/Download?ApiKey=${s.token}',
        part.path,
        onReceiveProgress: (got, total) {
          if (total <= 0) return;
          final percent = got * 100 ~/ total;
          if (percent == shown) return;
          shown = percent;
          d.progress = got / total * 0.99;
          _changed();
        },
      );
      await part.rename(target.path);
      d.progress = 1;
      await _save();
    } catch (e) {
      debugPrint('[JL] download failed: ${e.runtimeType}');
      d.error = e is DioException && e.response?.statusCode == 403
          ? 'Downloads are not allowed for this user'
          : 'Download failed';
      if (await part.exists()) await part.delete();
    }
    _changed();
  }

  static Future<void> remove(String id) async {
    for (final f in [
      await file(id),
      await poster(id),
      for (final s in find(id)?.subtitles ?? const <(String, String)>[])
        await subtitle(s.$1),
    ]) {
      if (await f.exists()) await f.delete();
    }
    list.value = [...list.value.where((d) => d.id != id)];
    await _save();
  }
}
