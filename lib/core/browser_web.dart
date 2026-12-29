import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

/// The server's live connection, used like dart:io's WebSocket.
class LiveSocket extends Stream<dynamic> {
  final web.WebSocket _ws;
  final _in = StreamController<dynamic>();
  LiveSocket._(this._ws) {
    _ws.onMessage.listen((e) => _in.add((e.data as JSString).toDart));
    _ws.onClose.listen((_) => _in.close());
  }

  void add(String text) => _ws.send(text.toJS);
  Future<void> close() async => _ws.close();

  @override
  StreamSubscription<dynamic> listen(void Function(dynamic)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      _in.stream.listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}

/// Browsers cannot send headers here, so the sign-in goes in the address.
Future<LiveSocket> openSocket(String url, Map<String, String> headers) async {
  final token =
      RegExp('Token="([^"]*)"').firstMatch(headers['Authorization'] ?? '');
  final ws = web.WebSocket(
      '$url&ApiKey=${Uri.encodeQueryComponent(token?.group(1) ?? '')}');
  final live = LiveSocket._(ws);
  final open = Completer<void>();
  ws.onOpen.listen((_) => open.isCompleted ? null : open.complete());
  ws.onClose.listen((_) =>
      open.isCompleted ? null : open.completeError(StateError('closed')));
  await open.future;
  return live;
}

final String browserName = () {
  final ua = web.window.navigator.userAgent;
  for (final (mark, name) in const [
    ('Xbox', 'Xbox'),
    ('PlayStation', 'PlayStation'),
    ('CrOS', 'Chromebook'),
    ('SteamOS', 'Steam Deck'),
    ('Edg/', 'Edge browser'),
    ('Firefox/', 'Firefox browser'),
    ('Chrome/', 'Chrome browser'),
    ('Safari/', 'Safari browser'),
  ]) {
    if (ua.contains(mark)) return name;
  }
  return 'Browser';
}();

final String pageOrigin = web.window.location.origin;

/// Inside the Xbox app, which sends requests the page itself may not send:
/// `<pageOrigin>/net/http/<host>/...`, see xbox/MainPage.xaml.cs.
final bool inShell = globalContext.has('ojShell');

final _probe = web.HTMLVideoElement();
bool browserPlays(String type) => _probe.canPlayType(type).isNotEmpty;

void browserFullscreen(bool on) {
  // Browsers only allow this right after a click or key press.
  try {
    final page = web.document;
    if (on && page.fullscreenElement == null) {
      page.documentElement!
          .callMethod<JSPromise>('requestFullscreen'.toJS)
          .toDart
          .catchError((_) => null);
    } else if (!on && page.fullscreenElement != null) {
      page.exitFullscreen().toDart.catchError((_) => null);
    }
  } catch (_) {}
}

/// Turns the browser's Back into the app's own Back. On the first page there
/// is nothing behind it in the app, so there it still leaves.
void guardBack(void Function() onBack) {
  var returning = false;
  web.window.addEventListener(
      'popstate',
      (web.Event e) {
        e.stopImmediatePropagation();
        if (returning) {
          returning = false;
          return;
        }
        returning = true;
        web.window.history.forward();
        onBack();
      }.toJS,
      true.toJS);
}

web.HTMLVideoElement? _videoOf(int player) => globalContext
    .getProperty<JSObject?>(r'$com.alexmercerind.media_kit.instances'.toJS)
    ?.getProperty<web.HTMLVideoElement?>('$player'.toJS);

/// Before the first file: without this the browser hides the sound and
/// picture of a video on another address from [browserEnhance].
void browserPrepare(int player) =>
    _videoOf(player)?.crossOrigin = 'anonymous';

/// Video polish, voice mode and even volume, see web/enhance.js.
void browserEnhance(int player, int video, int voice, bool even) {
  final v = _videoOf(player);
  if (v == null) return;
  globalContext.callMethodVarArgs(
      'ojEnhance'.toJS, [v, video.toJS, voice.toJS, even.toJS]);
}

void browserEnhanceEnd(int player) {
  final v = _videoOf(player);
  if (v != null) globalContext.callMethodVarArgs('ojEnhanceEnd'.toJS, [v]);
}

final bool browserHasPip = web.document.pictureInPictureEnabled;

Future<void> browserPip(int player) async {
  final v = _videoOf(player);
  if (v == null) return;
  if (web.document.pictureInPictureElement != null) {
    await web.document.exitPictureInPicture().toDart;
  } else {
    await v.requestPictureInPicture().toDart;
  }
}
