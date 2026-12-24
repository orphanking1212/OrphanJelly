import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:bonsoir/bonsoir.dart';
// Only the parts of the cast package that still work with current Bonsoir.
import 'package:cast/device.dart' as gc;
import 'package:cast/session.dart' as gc;
import 'package:cast/session_manager.dart' as gc;
import 'package:dio/dio.dart';
import '../platform.dart';
import 'cast_urls.dart';
import 'jellyfin_api.dart';
import 'ssdp.dart';

class RemoteStatus {
  final bool paused;
  final int positionTicks;

  /// The device says nothing is playing any more.
  final bool ended;

  /// A problem reported by the device itself.
  final String? error;
  const RemoteStatus(this.paused, this.positionTicks,
      {this.ended = false, this.error});
}

/// A TV or speaker on the local network that can be sent a video directly.
abstract class CastReceiver {
  String get name;
  String get kind;
  String get address;

  /// Audio and subtitle choices use the server's stream numbers.
  int? audioIndex, subtitleIndex;

  /// Something the viewer should know, though casting works.
  String? notice;

  /// Whether the phone can press the TV's own remote buttons.
  bool get hasRemote => false;
  Future<void> press(String button) async {}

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

/// The player state attribute in ECP's /query/media-player XML.
String? _ecpState(String xml) {
  final attr = RegExp(r'\bstate="([^"]+)"').firstMatch(xml);
  if (attr != null) return attr.group(1);
  return _tag(xml, 'state');
}

/// The version of our channel in a Roku's app list, or an empty string.
String rokuChannelVersion(String appsXml) {
  final app = RegExp(r'<app\b[^>]*\bid="dev"[^>]*>').stringMatch(appsXml) ?? '';
  return RegExp(r'\bversion="([^"]*)"').firstMatch(app)?.group(1) ?? '';
}

/// Unknown versions count as current.
bool olderThan(String version, String than) {
  List<int> parts(String v) =>
      [for (final p in v.split('.')) int.tryParse(p) ?? 0, 0, 0, 0];
  if (version.isEmpty) return false;
  final a = parts(version), b = parts(than);
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return false;
}

/// Why a Roku cannot take a cast, judged by its installed app list, or null.
String? rokuChannelProblem(String appsXml) {
  final dev = RegExp(r'<app id="dev"[^>]*>([^<]*)</app>').firstMatch(appsXml);
  if (dev == null) {
    return 'the OrphanJelly channel is not installed on this Roku. '
        'Sideload the Roku zip from the OrphanJelly releases page first';
  }
  final name = dev.group(1)!.trim();
  return name.contains('OrphanJelly')
      ? null
      : 'its developer channel is "$name", not OrphanJelly';
}

/// The address a TV must use for [baseUrl]: "localhost" means the TV itself.
String lanBaseUrl(String baseUrl, String? lanIp) {
  final uri = Uri.tryParse(baseUrl);
  if (uri == null || lanIp == null) return baseUrl;
  final local = uri.host == 'localhost' ||
      uri.host == '::1' ||
      uri.host.startsWith('127.');
  return local ? uri.replace(host: lanIp).toString() : baseUrl;
}

const _rokuBlocked = 'the Roku blocked the request: enable Settings > System > '
    'Advanced system settings > Control by mobile apps';

/// The playback position in milliseconds from /query/media-player XML.
/// Roku has returned `<position>1234 ms</position>` and `<position ms="...">`.
int? _ecpPositionMs(String xml) {
  final inner = RegExp(r'<position[^>]*>([^<]*)</position>', dotAll: true)
      .firstMatch(xml);
  if (inner != null) {
    final d = RegExp(r'\d+').firstMatch(inner.group(1) ?? '');
    if (d != null) return int.tryParse(d.group(0)!);
  }
  final attr = RegExp(r'<position[^>]*\bms="(\d+)"').firstMatch(xml);
  if (attr != null) return int.tryParse(attr.group(1)!);
  final plain = RegExp(r'\bposition="(\d+)').firstMatch(xml);
  if (plain != null) return int.tryParse(plain.group(1)!);
  return null;
}

// ================================================================== Roku
/// Talks to our OrphanJelly Roku channel (`roku-build/` folder), sideloaded
/// as "dev". ECP launches the receiver, then the channel talks back to a small
/// HTTP bridge hosted here so pause, seek and status work on every Roku OS.
class RokuReceiver extends CastReceiver {
  final String host;
  @override
  final String name;
  @override
  final String address;
  RokuReceiver(this.host, this.name, this.address);

  @override
  String get kind => 'Roku';

  @override
  bool get hasRemote => true;

  @override
  Future<void> press(String button) async {
    try {
      await _key(button);
    } catch (_) {}
  }

  final _dio = _plain();
  HttpServer? _server;
  int _port = 0;
  String? _lanIp;
  int _seq = 0;
  final List<Map<String, dynamic>> _commands = [];
  Map<String, dynamic>? _lastStatus;
  DateTime? _lastStatusAt;

  bool get _bridgeRecent {
    final at = _lastStatusAt;
    return _lastStatus != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 15);
  }

  Future<void> _key(String k) => _dio.post('$host/keypress/$k');
  Future<void> _input(Map<String, String> q) =>
      _dio.post('$host/input', queryParameters: q);

  Future<void> _ensureServer() async {
    if (_server != null) return;
    try {
      final s = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      _server = s;
      _port = s.port;
      s.listen(_handleRequest, onError: (_) {});
    } catch (_) {
      _server = null;
      _port = 0;
    }
  }

  /// Finds this machine's IP on the same network as the Roku.
  Future<String?> _pickLanIp() async {
    try {
      final t = address.split('.');
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      String? best;
      var bestScore = -1;
      for (final i in ifaces) {
        for (final a in i.addresses) {
          final ip = a.address;
          if (ip.startsWith('169.254.')) continue;
          final p = ip.split('.');
          var score = 0;
          if (t.length == 4 &&
              p.length == 4 &&
              t[0] == p[0] &&
              t[1] == p[1] &&
              t[2] == p[2]) {
            score += 100;
          }
          if (ip.startsWith('192.168.')) {
            score += 30;
          } else if (ip.startsWith('10.')) {
            score += 20;
          } else if (p.length == 4 && p[0] == '172') {
            final second = int.tryParse(p[1]) ?? 0;
            if (second >= 16 && second <= 31) score += 20;
          }
          final n = i.name.toLowerCase();
          if (n.startsWith('en') ||
              n.startsWith('wl') ||
              n.startsWith('eth')) {
            score += 5;
          }
          if (score > bestScore) {
            bestScore = score;
            best = ip;
          }
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      if (req.method == 'GET' && path == '/poll') {
        final since =
            int.tryParse(req.uri.queryParameters['since'] ?? '') ?? 0;
        final cmds =
            _commands.where((c) => (c['seq'] as int) > since).toList();
        await _reply(req, 200, {'commands': cmds});
      } else if (req.method == 'POST' && path == '/status') {
        final raw = await utf8.decoder.bind(req).join();
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            _lastStatus = Map<String, dynamic>.from(decoded);
            _lastStatusAt = DateTime.now();
          }
        } catch (_) {}
        await _reply(req, 200, {'ok': true});
      } else {
        await _reply(req, 404, {'error': 'not found'});
      }
    } catch (_) {
      try {
        await _reply(req, 500, {'error': 'failed'});
      } catch (_) {}
    }
  }

  Future<void> _reply(HttpRequest req, int status, Object body) async {
    final res = req.response;
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  bool _queue(String cmd, {int? at, int? seq}) {
    if (_server == null) return false;
    _commands.add({
      'seq': seq ?? ++_seq,
      'cmd': cmd,
      if (at != null) 'at': at,
    });
    while (_commands.length > 100) {
      _commands.removeAt(0);
    }
    return true;
  }

  @override
  Future<void> start(
      Session s, String itemId, String title, int startTicks) async {
    await _wake();
    await _checkChannel();
    _lanIp = await _pickLanIp();
    await _ensureServer();
    _commands.clear();
    _seq = 0;
    _lastStatus = null;
    _lastStatusAt = null;
    final params = <String, String>{
      'url': castHlsUrl(
          Session(
              baseUrl: lanBaseUrl(s.baseUrl, _lanIp),
              token: s.token,
              userId: s.userId,
              userName: s.userName),
          itemId,
          audioIndex: audioIndex,
          subtitleIndex: subtitleIndex),
      'title': title,
      'ojUser': s.userId,
      'start': '${startTicks ~/ 10000000}',
    };
    final ip = _lanIp;
    if (_server != null && _port > 0 && ip != null && ip.isNotEmpty) {
      params['ojControl'] = 'http://$ip:$_port';
    }
    try {
      await _launch(params);
    } catch (e) {
      await close();
      rethrow;
    }
    // A server transcode can take well over 20 seconds to start, and the
    // channel lowers the quality by itself when a stream fails, so keep
    // waiting for as long as it reports that it is still trying.
    var relaunched = false;
    for (var i = 0; i < 180; i++) {
      await Future.delayed(const Duration(seconds: 1));
      final st = _lastStatus;
      if (st != null && st['state'] == 'play') return;
      if (st != null && st['state'] == 'error') {
        await close();
        throw '${st['error'] ?? 'the Roku could not play this video'}';
      }
      // Early on this can still be the previous video being cleared away.
      if (st != null && st['state'] == 'stopped' && i >= 5) {
        await close();
        throw 'playback was stopped on the Roku';
      }
      if (!_bridgeRecent && i >= 60) break;
      if (st == null && i == 12 && !relaunched && !await _channelOpen()) {
        relaunched = true;
        try {
          await _launch(params);
        } catch (_) {}
      }
      try {
        final x = (await _dio.get('$host/query/media-player')).data as String;
        if (_ecpState(x) == 'play') return;
      } catch (_) {}
    }
    await close();
    throw 'the Roku opened the receiver but playback never started';
  }

  /// Turns the TV on when it is in standby.
  Future<void> _wake() async {
    try {
      final x = (await _dio.get('$host/query/device-info')).data as String;
      final mode = _tag(x, 'power-mode');
      if (mode == null || mode == 'PowerOn') return;
      await _key('PowerOn');
      await Future.delayed(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> _checkChannel() async {
    _bridgeSafe = true;
    notice = null;
    String apps;
    try {
      apps = (await _dio.get('$host/query/apps')).data as String;
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        // "Limited" control hides the app list but still allows a launch.
        // The buttons then go through the bridge.
        notice = 'This Roku limits control by phones. For faster buttons, set '
            'Settings > System > Advanced system settings > '
            'Control by mobile apps to Enabled.';
        return;
      }
      if (e.response == null) {
        throw 'the Roku is not answering. Check that it is on the same network';
      }
      return; // an odd reply: let the launch itself decide
    }
    final problem = rokuChannelProblem(apps);
    if (problem != null) throw problem;
    final version = rokuChannelVersion(apps);
    _bridgeSafe = !olderThan(version, '1.0.1');
    notice = olderThan(version, '1.0.3')
        ? 'This TV has an older OrphanJelly channel ($version). '
            'Install the new Roku file for the best control.'
        : null;
  }

  Future<bool> _channelOpen() async {
    try {
      final x = (await _dio.get('$host/query/active-app')).data as String;
      return x.contains('id="dev"');
    } catch (_) {
      return true; // unknown: do not disturb it
    }
  }

  Future<void> _launch(Map<String, String> params) async {
    for (var attempt = 1;; attempt++) {
      try {
        await _dio.post('$host/launch/dev', queryParameters: params);
        return;
      } on DioException catch (e) {
        if (e.response?.statusCode == 403) throw _rokuBlocked;
        if (e.response?.statusCode == 404) throw rokuChannelProblem('')!;
        if (attempt == 2) rethrow;
        await Future.delayed(const Duration(seconds: 2));
      }
    }
  }

  /// Channels before 1.0.1 freeze on anything they collect from the bridge.
  bool _bridgeSafe = true;

  @override
  Future<void> togglePause(bool currentlyPaused) async {
    final pause = !currentlyPaused;
    final sent = await _tell(pause ? 'pause' : 'resume',
        done: (st) => !st.ended && st.paused == pause);
    // The channel obeys the remote's own button, too.
    if (!sent) await _key('Play');
  }

  @override
  Future<void> skip(int seconds, int currentTicks) async {
    final to = currentTicks ~/ 10000000 + seconds;
    final at = to < 0 ? 0 : to;
    await _tell('seek', at: at, done: (st) {
      final off = st.positionTicks ~/ 10000000 - at;
      return off >= -2 && off <= 6;
    });
  }

  /// Sends a command directly and, if the TV does not act on it, through the
  /// bridge. The number lets the channel say what it heard and obey only once.
  Future<bool> _tell(String cmd,
      {int? at, required bool Function(RemoteStatus) done}) async {
    final id = ++_seq;
    var wait = directWait;
    try {
      await _input(
          {'cmd': cmd, if (at != null) 'at': '$at', 'ojSeq': '$id'});
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) wait = Duration.zero;
    } catch (_) {}
    if (await _acts(id, wait, done)) return true;
    if (!_bridgeSafe || !_queue(cmd, at: at, seq: id)) return false;
    return _acts(id, bridgeWait, done);
  }

  Future<bool> _acts(
      int id, Duration time, bool Function(RemoteStatus) done) async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < time) {
      if (((_lastStatus?['heard'] as num?) ?? 0) >= id) return true;
      final now = await _playerStatus();
      if (now != null && done(now)) return true;
      final told = _lastStatusAt;
      if (told != null &&
          DateTime.now().difference(told) < watch.elapsed &&
          done(_bridgeStatus())) {
        return true;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
    return false;
  }

  @override
  Future<void> stop() async {
    // Asked directly first: channels before 1.0.1 freeze on a stop command
    // they collect from the bridge.
    var wait = directWait;
    try {
      await _input({'cmd': 'stop'});
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) wait = Duration.zero;
    } catch (_) {}
    if (await _stopsWithin(wait)) return;
    if (_bridgeSafe && _queue('stop') && await _stopsWithin(bridgeWait)) return;
    // Nothing worked: leave the channel, which ends the video for certain.
    await _key('Home');
  }

  /// How long the TV gets to obey a stop sent directly, then by the bridge.
  Duration directWait = const Duration(seconds: 3);
  Duration bridgeWait = const Duration(seconds: 9);

  Future<bool> _stopsWithin(Duration time) async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < time) {
      final state = _lastStatus?['state'];
      if (state == 'stopped' || state == 'finished') return true;
      try {
        final x = (await _dio.get('$host/query/media-player')).data as String;
        if (const ['close', 'stop'].contains(_ecpState(x))) return true;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 300));
    }
    return false;
  }

  @override
  Future<RemoteStatus?> status() async {
    if (_bridgeRecent) return _bridgeStatus();
    return _playerStatus();
  }

  /// What the channel last said about itself.
  RemoteStatus _bridgeStatus() {
    final st = _lastStatus!;
    final pos = (st['position'] as num?) ?? 0;
    final state = st['state'];
    return RemoteStatus(st['paused'] == true || state == 'pause',
        (pos * 10000000).round(),
        ended: state == 'finished' || state == 'stopped' || state == 'error',
        error: state == 'error' ? '${st['error'] ?? 'Playback failed'}' : null);
  }

  /// What the Roku itself says about its player.
  Future<RemoteStatus?> _playerStatus() async {
    try {
      final x = (await _dio.get('$host/query/media-player')).data as String;
      if (_ecpState(x) == 'close') {
        return const RemoteStatus(false, 0, ended: true);
      }
      final ms = _ecpPositionMs(x);
      if (ms == null) return null;
      return RemoteStatus(_ecpState(x) == 'pause', ms * 10000);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    final s = _server;
    _server = null;
    _port = 0;
    if (s != null) {
      try {
        await s.close(force: true);
      } catch (_) {}
    }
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
    final url = castMp4Url(s, itemId,
        startTicks: startTicks,
        audioIndex: audioIndex,
        subtitleIndex: subtitleIndex);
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
    return RemoteStatus(st.startsWith('PAUSED'), _offset + secs * 10000000,
        ended: st == 'STOPPED' || st == 'NO_MEDIA_PRESENT');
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
  var _first = Completer<void>();
  bool _idle = false;

  void _onMessage(Map<String, dynamic> m) {
    final type = m['type'];
    if (type == 'MEDIA_STATUS') {
      final list = m['status'];
      if (list is List && list.isNotEmpty) {
        final st = list.first as Map;
        _mediaId = (st['mediaSessionId'] as num?)?.toInt();
        _paused = st['playerState'] == 'PAUSED';
        _idle = st['playerState'] == 'IDLE';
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
    _first = Completer<void>();
    _idle = false;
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
          'contentId': castHlsUrl(s, itemId,
              audioIndex: audioIndex, subtitleIndex: subtitleIndex),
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
    return RemoteStatus(_paused, _posTicks, ended: _idle);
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
    final found = [
      for (final hit in await ssdpSearch('roku:ecp')) Uri.parse(hit.location)
    ];
    // iPhones may not call out to the whole network, and some routers and VPNs
    // swallow the call. Then knock on every door Rokus answer at.
    final asked = found.isEmpty;
    if (asked) {
      for (final ip in await hostsWithPort(8060)) {
        found.add(Uri.parse('http://$ip:8060'));
      }
    }
    for (final base in found) {
      final host = 'http://${base.host}:${base.hasPort ? base.port : 8060}';
      var name = 'Roku';
      try {
        final x = (await _plain().get('$host/query/device-info')).data as String;
        name = _tag(x, 'user-device-name') ??
            _tag(x, 'friendly-device-name') ??
            name;
      } catch (_) {
        if (asked) continue; // something else uses this port
      }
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
  // Browsers cannot search the network; other Jellyfin apps still show up.
  if (kIsWeb) return const [];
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
