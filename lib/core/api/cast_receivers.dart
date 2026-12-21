import 'dart:async';
import 'package:bonsoir/bonsoir.dart';
// Only the parts of the cast package that still work with current Bonsoir.
import 'package:cast/device.dart' as gc;
import 'package:cast/session.dart' as gc;
import 'package:cast/session_manager.dart' as gc;
import 'package:dio/dio.dart';
import 'cast_urls.dart';
import 'jellyfin_api.dart';
import 'ssdp.dart';

class RemoteStatus {
  final bool paused;
  final int positionTicks;
  const RemoteStatus(this.paused, this.positionTicks);
}

/// A TV or speaker on the local network that can be sent a video directly.
abstract class CastReceiver {
  String get name;
  String get kind;
  String get address;

  Future<void> start(Session s, String itemId, String title, int startTicks);
  Future<void> togglePause(bool currentlyPaused);
  Future<void> skip(int seconds, int currentTicks);
  Future<void> stop();
  Future<RemoteStatus?> status() async => null;
  Future<void> close() async {}
}

String? _tag(String xml, String tag) =>
    RegExp('<$tag>(.*?)</$tag>', dotAll: true)
        .firstMatch(xml)
        ?.group(1)
        ?.trim();

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

Dio _plain() => Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 6),
      responseType: ResponseType.plain,
    ));

// ================================================================== Roku
/// Talks to our own receiver channel (roku/ folder), sideloaded as "dev".
class RokuReceiver extends CastReceiver {
  final String host;
  @override
  final String name;
  @override
  final String address;
  RokuReceiver(this.host, this.name, this.address);

  @override
  String get kind => 'Roku';

  final _dio = _plain();

  Future<void> _key(String k) => _dio.post('$host/keypress/$k');
  Future<void> _input(Map<String, String> q) =>
      _dio.post('$host/input', queryParameters: q);

  @override
  Future<void> start(
      Session s, String itemId, String title, int startTicks) async {
    await _dio.post('$host/launch/dev', queryParameters: {
      'url': castHlsUrl(s, itemId),
      'title': title,
      'start': '${startTicks ~/ 10000000}',
    });
    for (var i = 0; i < 20; i++) {
      await Future.delayed(const Duration(seconds: 1));
      final x = (await _dio.get('$host/query/media-player')).data as String;
      if (x.contains('state="play"')) return;
    }
    throw 'the Roku opened the receiver but playback never started';
  }

  @override
  Future<void> togglePause(bool currentlyPaused) =>
      _input({'cmd': currentlyPaused ? 'resume' : 'pause'});

  @override
  Future<void> skip(int seconds, int currentTicks) {
    final to = currentTicks ~/ 10000000 + seconds;
    return _input({'cmd': 'seek', 'at': '${to < 0 ? 0 : to}'});
  }

  @override
  Future<void> stop() => _key('Home');

  @override
  Future<RemoteStatus?> status() async {
    final x = (await _dio.get('$host/query/media-player')).data as String;
    final ms =
        int.tryParse(RegExp(r'<position>(\d+)').firstMatch(x)?.group(1) ?? '');
    if (ms == null) return null;
    return RemoteStatus(x.contains('state="pause"'), ms * 10000);
  }
}

// ================================================================== DLNA
class DlnaReceiver extends CastReceiver {
  final String controlUrl;
  final String serviceType;
  @override
  final String name;
  @override
  final String address;
  DlnaReceiver(this.controlUrl, this.serviceType, this.name, this.address);

  @override
  String get kind => 'DLNA TV';

  final _dio = _plain();
  int _offset = 0;

  Future<String> _soap(String action, [String args = '']) async {
    final body = '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body><u:$action xmlns:u="$serviceType">'
        '<InstanceID>0</InstanceID>$args</u:$action></s:Body></s:Envelope>';
    final r = await _dio.post(controlUrl,
        data: body,
        options: Options(headers: {
          'Content-Type': 'text/xml; charset="utf-8"',
          'SOAPACTION': '"$serviceType#$action"',
        }));
    return r.data as String;
  }

  @override
  Future<void> start(
      Session s, String itemId, String title, int startTicks) async {
    _offset = startTicks;
    final url = castMp4Url(s, itemId, startTicks: startTicks);
    final didl = '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
        '<item id="0" parentID="-1" restricted="1"><dc:title>${_esc(title)}</dc:title>'
        '<upnp:class>object.item.videoItem</upnp:class>'
        '<res protocolInfo="http-get:*:video/mp4:*">${_esc(url)}</res>'
        '</item></DIDL-Lite>';
    await _soap('SetAVTransportURI',
        '<CurrentURI>${_esc(url)}</CurrentURI>'
        '<CurrentURIMetaData>${_esc(didl)}</CurrentURIMetaData>');
    await _soap('Play', '<Speed>1</Speed>');
  }

  @override
  Future<void> togglePause(bool currentlyPaused) => currentlyPaused
      ? _soap('Play', '<Speed>1</Speed>')
      : _soap('Pause');

  @override
  Future<void> skip(int seconds, int currentTicks) {
    var t = (currentTicks - _offset) ~/ 10000000 + seconds;
    if (t < 0) t = 0;
    final h = t ~/ 3600, m = (t % 3600) ~/ 60, sec = t % 60;
    final clock =
        '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    return _soap('Seek', '<Unit>REL_TIME</Unit><Target>$clock</Target>');
  }

  @override
  Future<void> stop() => _soap('Stop');

  @override
  Future<RemoteStatus?> status() async {
    final info = await _soap('GetPositionInfo');
    final state = await _soap('GetTransportInfo');
    final rel = _tag(info, 'RelTime') ?? '0:00:00';
    final p = rel.split('.').first.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    var secs = 0;
    for (final v in p) {
      secs = secs * 60 + v;
    }
    final st = _tag(state, 'CurrentTransportState') ?? '';
    return RemoteStatus(st.startsWith('PAUSED'), _offset + secs * 10000000);
  }
}

// ========================================================== Google Cast
class ChromecastReceiver extends CastReceiver {
  final gc.CastDevice device;
  ChromecastReceiver(this.device);

  @override
  String get name => device.name;
  @override
  String get kind => 'Chromecast / Google TV';
  @override
  String get address => device.host;

  gc.CastSession? _session;
  StreamSubscription<Map<String, dynamic>>? _sub;
  int _req = 1;
  int? _mediaId;
  bool _paused = false;
  int _posTicks = 0;
  final _first = Completer<void>();

  void _onMessage(Map<String, dynamic> m) {
    final type = m['type'];
    if (type == 'MEDIA_STATUS') {
      final list = m['status'];
      if (list is List && list.isNotEmpty) {
        final st = list.first as Map;
        _mediaId = (st['mediaSessionId'] as num?)?.toInt();
        _paused = st['playerState'] == 'PAUSED';
        _posTicks = (((st['currentTime'] as num?) ?? 0) * 10000000).round();
        if (st['playerState'] == 'IDLE' && st['idleReason'] == 'ERROR') {
          if (!_first.isCompleted) _first.completeError('error');
        } else if (st['playerState'] != 'IDLE' && !_first.isCompleted) {
          _first.complete();
        }
      }
    } else if (type == 'LOAD_FAILED' || type == 'INVALID_REQUEST') {
      if (!_first.isCompleted) _first.completeError(type as Object);
    }
  }

  @override
  Future<void> start(
      Session s, String itemId, String title, int startTicks) async {
    final session = await gc.CastSessionManager()
        .startSession(device, const Duration(seconds: 8));
    _session = session;
    final connected = Completer<void>();
    session.stateStream.listen((st) {
      if (st == gc.CastSessionState.connected && !connected.isCompleted) {
        connected.complete();
      }
    });
    _sub = session.messageStream.listen(_onMessage);
    try {
      // CC1AD845 is Google's built-in player that any Cast device has.
      session.sendMessage(gc.CastSession.kNamespaceReceiver, {
        'type': 'LAUNCH',
        'appId': 'CC1AD845',
        'requestId': _req++,
      });
      await connected.future.timeout(const Duration(seconds: 15));
      await Future.delayed(const Duration(seconds: 1));
      session.sendMessage(gc.CastSession.kNamespaceMedia, {
        'type': 'LOAD',
        'requestId': _req++,
        'autoplay': true,
        'currentTime': startTicks / 10000000,
        'media': {
          'contentId': castHlsUrl(s, itemId),
          'contentType': 'application/x-mpegURL',
          'streamType': 'BUFFERED',
          'metadata': {'metadataType': 0, 'title': title},
        },
      });
      await _first.future.timeout(const Duration(seconds: 20));
    } catch (e) {
      await close();
      rethrow;
    }
  }

  void _media(Map<String, dynamic> m) {
    final id = _mediaId, s = _session;
    if (id == null || s == null) return;
    s.sendMessage(gc.CastSession.kNamespaceMedia,
        {...m, 'mediaSessionId': id, 'requestId': _req++});
  }

  @override
  Future<void> togglePause(bool currentlyPaused) async =>
      _media({'type': currentlyPaused ? 'PLAY' : 'PAUSE'});

  @override
  Future<void> skip(int seconds, int currentTicks) async {
    final t = currentTicks / 10000000 + seconds;
    _media({'type': 'SEEK', 'currentTime': t < 0 ? 0 : t});
  }

  @override
  Future<void> stop() async => _media({'type': 'STOP'});

  @override
  Future<RemoteStatus?> status() async {
    _session?.sendMessage(gc.CastSession.kNamespaceMedia, {
      'type': 'GET_STATUS',
      'requestId': _req++,
      if (_mediaId != null) 'mediaSessionId': _mediaId,
    });
    return RemoteStatus(_paused, _posTicks);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    try {
      await _session?.close();
    } catch (_) {}
    _session = null;
  }
}

// ============================================================ discovery
/// Finds Google Cast devices with Bonsoir directly (the cast package's own
/// scanner no longer matches the current Bonsoir).
Future<List<CastReceiver>> _chromecasts() async {
  BonsoirDiscovery? discovery;
  try {
    final d = BonsoirDiscovery(type: '_googlecast._tcp');
    discovery = d;
    await d.initialize();
    final found = <String, gc.CastDevice>{};
    d.eventStream!.listen((event) {
      if (event is BonsoirDiscoveryServiceFoundEvent) {
        event.service.resolve(d.serviceResolver);
      } else if (event is BonsoirDiscoveryServiceResolvedEvent) {
        final s = event.service;
        final host = s.hostAddresses.firstWhere((a) => !a.contains(':'),
            orElse: () => s.hostAddress ?? '');
        if (host.isEmpty) return;
        found[s.name] = gc.CastDevice(
          serviceName: s.name,
          name: s.attributes['fn'] ?? s.attributes['md'] ?? s.name,
          host: host,
          port: s.port > 0 ? s.port : 8009,
          extras: s.attributes,
        );
      }
    }, onError: (_) {});
    await d.start();
    await Future.delayed(const Duration(seconds: 4));
    return [for (final dev in found.values) ChromecastReceiver(dev)];
  } catch (_) {
    return [];
  } finally {
    try {
      await discovery?.stop();
    } catch (_) {}
  }
}

Future<List<CastReceiver>> _rokus() async {
  try {
    final out = <CastReceiver>[];
    for (final hit in await ssdpSearch('roku:ecp')) {
      final base = Uri.parse(hit.location);
      final host = 'http://${base.host}:${base.hasPort ? base.port : 8060}';
      var name = 'Roku';
      try {
        final x = (await _plain().get('$host/query/device-info')).data as String;
        name = _tag(x, 'user-device-name') ??
            _tag(x, 'friendly-device-name') ??
            name;
      } catch (_) {}
      out.add(RokuReceiver(host, name, base.host));
    }
    return out;
  } catch (_) {
    return [];
  }
}

Future<List<CastReceiver>> _dlnas() async {
  try {
    final out = <CastReceiver>[];
    final hits =
        await ssdpSearch('urn:schemas-upnp-org:device:MediaRenderer:1');
    for (final hit in hits) {
      try {
        final x = (await _plain().get(hit.location)).data as String;
        for (final m
            in RegExp(r'<service>(.*?)</service>', dotAll: true).allMatches(x)) {
          final block = m.group(1)!;
          final type = _tag(block, 'serviceType') ?? '';
          if (!type.contains('AVTransport')) continue;
          final control = _tag(block, 'controlURL');
          if (control == null) continue;
          out.add(DlnaReceiver(
            Uri.parse(hit.location).resolve(control).toString(),
            type,
            _tag(x, 'friendlyName') ?? 'TV',
            hit.address,
          ));
          break;
        }
      } catch (_) {}
    }
    return out;
  } catch (_) {
    return [];
  }
}

/// Everything on the local network that can be sent a video directly.
/// Google Cast wins over DLNA, when one device
/// answers more than one way.
Future<List<CastReceiver>> discoverReceivers() async {
  final lists = await Future.wait([_chromecasts(), _rokus(), _dlnas()]);
  final seen = <String>{};
  final out = <CastReceiver>[];
  for (final l in lists) {
    for (final r in l) {
      if (seen.add(r.address)) out.add(r);
    }
  }
  return out;
}
