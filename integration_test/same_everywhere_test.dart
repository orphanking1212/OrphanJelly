// The same walk through the real app on every system, against a real Jellyfin
// server (tool/test-server.sh). A system that lacks something fails here.
//   flutter test integration_test -d <device> --dart-define=SERVER=http://10.0.2.2:8096
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:orphanjelly/core/api/device_identity.dart';
import 'package:orphanjelly/core/shuffle.dart';
import 'package:orphanjelly/core/settings/app_settings.dart' show kAutoBitrate, kBitrateOptions;
import 'package:orphanjelly/core/storage/session_storage.dart';
import 'package:orphanjelly/main.dart' as app;
import 'package:orphanjelly/ui/fullscreen.dart' show isMobile;
import 'package:orphanjelly/ui/pip.dart';
import 'package:orphanjelly/ui/player_host.dart';
import 'package:orphanjelly/ui/play_page.dart';
import 'package:material_ui/material_ui.dart';

const server = String.fromEnvironment('SERVER', defaultValue: 'http://127.0.0.1:8096');
const user = 'tvtest';
/// SLOW=10 plays every animation ten times slower, like the simulators on GitHub's Macs.
const slow = int.fromEnvironment('SLOW', defaultValue: 1);
final patience = slow > 1 || Platform.isMacOS || Platform.isIOS ? 4 : 1;
final results = <String>[];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('same everywhere', (t) async {
    timeDilation = slow.toDouble();
    final failed = <String>[];
    void check(String what, bool ok) {
      final line = '${ok ? 'ok  ' : 'FAIL'} ${Platform.operatingSystem}: $what';
      results.add(line);
      // ignore: avoid_print
      print(line);
      if (!ok) failed.add(what);
    }

    Future<bool> until(FutureOr<bool> Function() ready, [int seconds = 15]) async {
      final end = DateTime.now().add(Duration(seconds: seconds * patience));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 100));
        if (await ready()) return true;
      }
      return false;
    }

    bool seen(Finder f) => f.evaluate().isNotEmpty;
    Future<bool> tap(Finder f, [int seconds = 10]) async {
      if (!await until(() => seen(f.hitTestable()), seconds)) {
        if (!seen(f)) return false;
        await t.ensureVisible(f.first);
        await t.pump(const Duration(milliseconds: 400));
        // A row that was just refreshed may have lost it.
        if (!seen(f)) return false;
      }
      // Rows in menus leave the tap to the row around them.
      await t.tapAt(t.getCenter(seen(f.hitTestable()) ? f.hitTestable().first : f.first));
      await t.pump(const Duration(milliseconds: 500));
      return true;
    }

    /// Taps, and waits for what the tap leads to. A page that is still sliding in may swallow the first tap.
    Future<bool> go(Finder what, bool Function() there) async {
      for (var i = 0; i < 4; i++) {
        if (there()) return true;
        await tap(what, 5);
        if (await until(there, 5)) return true;
        // ignore: avoid_print
        print('     tapped again: $what');
      }
      return false;
    }

    /// What the app itself draws, for systems whose screen cannot be photographed.
    Future<void> picture(String name) async {
      if (!Platform.isMacOS) return;
      try {
        final view = t.binding.renderViews.first;
        // ignore: invalid_use_of_protected_member
        final image = await (view.layer! as OffsetLayer).toImage(view.paintBounds);
        final png = await image.toByteData(format: ImageByteFormat.png);
        final file = File('${Directory.systemTemp.path}/same-$name.png');
        await file.writeAsBytes(png!.buffer.asUint8List());
        // ignore: avoid_print
        print('picture ${file.path}');
      } catch (e) {
        // ignore: avoid_print
        print('no picture: $e');
      }
    }

    // ---- a pretend Seerr inside this test
    final seerr = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    seerr.listen((q) async {
      final path = q.uri.path;
      final known = q.headers.value('X-Api-Key') == 'testkey';
      Object? body;
      if (path == '/api/v1/status') body = {'version': '1'};
      if (known && path == '/api/v1/auth/me') body = {'displayName': user};
      if (known && path == '/api/v1/request') body = {'results': []};
      if (known && (path.startsWith('/api/v1/discover') || path == '/api/v1/search')) {
        body = {'page': 1, 'totalPages': 1, 'results': [
          {'id': 1, 'mediaType': 'movie', 'title': 'Glass City', 'releaseDate': '2024-02-03'}
        ]};
      }
      q.response.statusCode = body == null ? (known ? 404 : 403) : 200;
      q.response.headers.contentType = ContentType.json;
      q.response.write(jsonEncode(body ?? {'message': 'no'}));
      await q.response.close();
    });

    // ---- the server's side
    var auth = 'MediaBrowser Client="ci", Device="ci", DeviceId="ci-${Platform.operatingSystem}", Version="1"';
    final http = HttpClient();
    Future<dynamic> api(String method, String path, [Object? body]) async {
      final q = await http.openUrl(method, Uri.parse('$server$path'));
      q.headers.set('Authorization', auth);
      if (body != null) {
        q.headers.contentType = ContentType.json;
        q.write(jsonEncode(body));
      }
      final text = await utf8.decodeStream(await q.close());
      return text.isEmpty ? null : jsonDecode(text);
    }

    final login = await api('POST', '/Users/AuthenticateByName', {'Username': user, 'Pw': user});
    auth = '$auth, Token="${login['AccessToken']}"';
    // The rows get a new order at every start. This walk needs one with the film it looks for in front.
    final films = {for (final f in (await api('GET', '/Items?recursive=true&includeItemTypes=Movie'))['Items'] as List) '${f['Id']}': '${f['Name']}'};
    void copperFirst() {
      for (var n = 1; n < 5000; n++) {
        Shuffle.seed = n;
        if (films[Shuffle.of(films.keys, (id) => id).first] == 'Copper Moon') return;
      }
    }
    copperFirst();
    // Below the rows of a full library.
    Future<bool> reveal(Finder f) async {
      for (var i = 0; i < 6 && !await until(() => seen(f), i == 0 ? 10 : 2); i++) {
        await t.dragFrom(Offset(t.view.physicalSize.width / t.view.devicePixelRatio / 2, 400), const Offset(0, -300));
      }
      return seen(f);
    }

    // ---- setup
    final started = DateTime.now().toUtc();
    await app.main();
    check('setup opens', await until(() => seen(find.byKey(const Key('onboarding-step-welcome'))), 40));
    final next = find.byKey(const Key('onboarding-primary'));
    await tap(next);
    check('theme step', await until(() => seen(find.byKey(const Key('onboarding-step-branding')))));
    await tap(next);
    check('system check', await until(() => seen(find.byKey(const Key('onboarding-apply-recommended')).or(find.textContaining('Hardware decoding'))), 30));
    await tap(next);
    check('Seerr step can be skipped', await until(() => seen(find.text('Skip for now'))));
    await tap(next);
    check('setup finishes', await until(() => seen(find.byKey(const Key('onboarding-step-ready')))));
    await tap(next);

    // ---- server and sign-in
    check('downloads before signing in', await until(() => seen(find.byKey(const Key('servers-downloads')))));
    await tap(find.text('Add your server'));
    final boxes = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await until(() => boxes.evaluate().length >= 2);
    await t.enterText(boxes.at(0), 'My server');
    await t.enterText(boxes.at(1), server);
    await go(find.text('Save'), () => !seen(find.byType(AlertDialog)));
    await go(find.text('My server'), () => seen(find.text('Connect')));
    await go(find.text('Connect'), () => seen(find.text('Continue to login')));
    final signIn = await go(find.text('Continue to login'), () => seen(find.widgetWithText(TextField, 'Username')));
    await picture('sign-in');
    if (!signIn) {
      // ignore: avoid_print
      print('     on screen: ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).toList()}');
    }
    check('sign-in page opens', signIn);
    check('Quick Connect offered', await until(() => seen(find.byKey(const Key('quick-connect')))));
    await t.enterText(find.widgetWithText(TextField, 'Username'), user);
    await t.enterText(find.widgetWithText(TextField, 'Password'), user);
    FocusManager.instance.primaryFocus?.unfocus();
    await tap(find.text('Log in'));
    // A very slow test machine can miss the first answer.
    final missed = find.textContaining('could not be reached');
    for (var i = 0; i < 2; i++) {
      await until(() => seen(missed) || seen(find.byKey(const Key('who-me'))), 30);
      if (!seen(missed)) break;
      // ignore: avoid_print
      print('     signing in again');
      await tap(find.text('Log in'));
      await until(() => !seen(missed), 5);
    }
    check('asks who is watching', await until(() => seen(find.byKey(const Key('who-me'))) && seen(find.byKey(const Key('who-kids'))), 30));
    await go(find.byKey(const Key('who-me')), () => !seen(find.byKey(const Key('who-me'))));
    check('home shows the films', await until(() => seen(find.text('Continue Watching')) || seen(find.textContaining('Copper Moon')), 30) && await reveal(find.textContaining('Copper Moon')));
    if (failed.isNotEmpty) {
      // ignore: avoid_print
      print('     on screen: ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).toList()}');
    }
    check('the sign-in is remembered', await until(() async => (await SessionStorage().load().timeout(const Duration(seconds: 5), onTimeout: () => null))?.userName == user));
    await picture('home');
    check('no requests tab without Seerr', !seen(find.textContaining(RegExp(r'^(Movie )?Orphanage$'))));

    // ---- playing, driven from the server like a phone would
    Map? me;
    Future<bool> session() async {
      final all = (await api('GET', '/Sessions') as List).cast<Map>();
      final mine = all.where((s) =>
          s['Client'] == 'OrphanJelly' &&
          DateTime.parse('${s['LastActivityDate']}').isAfter(started.subtract(const Duration(minutes: 1))) &&
          s['SupportsRemoteControl'] == true);
      me = mine.isEmpty ? null : mine.first;
      return me != null;
    }
    check('the server can control the app', await until(session));
    Future<double> at() async {
      await session();
      return ((me?['PlayState']?['PositionTicks'] ?? 0) as num) / 1e7;
    }
    Future<void> tell(String what) => api('POST', '/Sessions/${me!['Id']}/Playing$what');
    Duration shown() {
      final v = find.byType(Video).evaluate();
      return v.isEmpty ? Duration.zero : (v.first.widget as Video).controller.player.state.position;
    }
    Video? video() {
      final v = find.byType(Video).evaluate();
      return v.isEmpty ? null : v.first.widget as Video;
    }

    for (final (film, name) in const [('Copper Moon', 'mp4'), ('Star Harbor', 'mkv, Dolby sound'), ('Quiet Orchard', '10-bit HEVC')]) {
      final found = await api('GET', '/Items?recursive=true&includeItemTypes=Movie&searchTerm=${Uri.encodeComponent(film)}');
      final id = found['Items'][0]['Id'];
      await tell('?playCommand=PlayNow&itemIds=$id&startPositionTicks=200000000');
      final plays = await until(() => shown().inSeconds >= 22 && shown().inSeconds < 60, 45);
      final state = video()?.controller.player.state;
      check('$name plays from 20 s with picture (${shown().inSeconds} s, ${state?.width}x${state?.height})', plays && state?.width == 1280);
      if (name != 'mp4') {
        await tell('/Stop');
        check('$name stops', await until(() => video() == null));
        continue;
      }
      await tell('/Pause');
      check('pauses', await until(() => video()?.controller.player.state.playing == false));
      if (patience == 1) check('the server hears of the pause at once', await until(() async => await session() && me?['PlayState']?['IsPaused'] == true, 4));
      await tell('/Unpause');
      await tell('/Seek?seekPositionTicks=700000000');
      check('jumps and plays on', await until(() => shown() > const Duration(seconds: 71), 25));

      Future<void> controls() async {
        if (seen(find.byIcon(Icons.info_outline).hitTestable())) return;
        await t.tapAt(t.getCenter(find.byType(PlayPage)));
        await t.pump(const Duration(milliseconds: 500));
        if (video()?.controller.player.state.playing == false) await video()!.controller.player.play();
      }
      await controls();
      for (final (what, f) in [
        ('info', find.byTooltip('Playback info')),
        if (!isMobile) ('download', find.byTooltip('Download')),
        if (!isMobile) ('mini player', find.byTooltip('Mini player')),
        ('polish and voice', find.byTooltip('Video polish & voice mode')),
        ('cast', find.byIcon(Icons.cast)),
        ('sound track', find.byIcon(Icons.audiotrack)),
        ('subtitles', find.byIcon(Icons.subtitles)),
      ]) {
        await controls();
        check('player has: $what', await until(() => seen(f), 4));
      }
      // A pause has to survive a change of quality, whenever it comes.
      final quality = find.byWidgetPredicate((w) => w is Tooltip && '${w.message}'.startsWith('Quality'));
      Future<bool> choose(int bitrate) async {
        final choice = find.text(kBitrateOptions.firstWhere((o) => o.$1 == bitrate).$2);
        for (var i = 0; i < 4 && !seen(choice); i++) {
          await controls();
          await tap(quality, 2);
          await until(() => seen(choice), 3);
        }
        if (!seen(choice)) return false;
        await t.ensureVisible(choice);
        await t.pump(const Duration(milliseconds: 300));
        await t.tapAt(t.getCenter(choice));
        await t.pump(const Duration(milliseconds: 30));
        return true;
      }
      // The virtual devices refuse to draw video (EGL_BAD_ATTRIBUTE), and the player gives up a second stream over that.
      if (Platform.isAndroid) await (video()!.controller.player.platform as dynamic).setProperty('vo', 'null');
      final pausedAt = shown();
      final chosen = await choose(4000000);
      await video()?.controller.player.pause();
      await until(() => false, patience == 1 ? 7 : 3);
      check('a pause survives a new quality', chosen && video()?.controller.player.state.playing == false && (shown() - pausedAt).inSeconds.abs() < 12);
      check('the server knows of that pause', await until(() async => await session() && me?['PlayState']?['IsPaused'] == true, 12));
      await tell('/Unpause');
      final from = shown();
      check('plays on in the new quality', await until(() => shown() > from + const Duration(seconds: 1), 25));
      await choose(kAutoBitrate);
      await until(() => false, 3);
      await tell('/Seek?seekPositionTicks=300000000');
      check('automatic quality again', await until(() => shown().inSeconds >= 31 && shown().inSeconds < 60 && video()?.controller.player.state.playing == true, 25));
      if (isMobile && !DeviceIdentity.isTv) {
        await controls();
        double x(Finder f) => seen(f) ? t.getCenter(f.first).dx : -1;
        bool inOrder(List<Finder> row) {
          final at = [for (final f in row) x(f)];
          return !at.contains(-1) && [for (var i = 1; i < at.length; i++) at[i] > at[i - 1]].every((ok) => ok);
        }
        check('phone buttons at the top are in order', inOrder([find.byIcon(Icons.arrow_back), find.byIcon(Icons.info_outline), find.byIcon(Icons.audiotrack), find.byIcon(Icons.auto_fix_high), find.byIcon(Icons.groups), find.byIcon(Icons.cast)]));
        check('phone buttons at the bottom are in order', inOrder([find.byTooltip('Pause').or(find.byTooltip('Play')).last, find.byIcon(Icons.subtitles), find.byIcon(Icons.picture_in_picture_alt)]));
      }
      // The buttons fade out by themselves; on a slow machine the click can come too late and hit the video, which pauses it.
      Future<bool> polish() async {
        for (var i = 0; i < 4; i++) {
          await controls();
          await tap(find.byTooltip('Video polish & voice mode'), 2);
          if (await until(() => seen(find.text('Strong')) && seen(find.text('Voice boost + night mode')), 4)) {
            if (video()?.controller.player.state.playing == false) await video()!.controller.player.play();
            return true;
          }
        }
        return false;
      }
      check('polish menu', await polish());
      await tap(find.text('Strong'), 1);
      await polish();
      await tap(find.text('Voice boost + night mode'), 1);
      final mpv = video()!.controller.player.platform as dynamic;
      final af = '${await mpv.getProperty('af')}', deband = '${await mpv.getProperty('deband')}';
      check('night mode is the full one', af.contains('acompressor'));
      check('everything plays equally loud', af.contains('loudnorm'));
      check('polish is on', deband == 'yes');
      if (!isMobile) check('denoise is on', '${await mpv.getProperty('vf')}'.contains('hqdn3d'));
      final before = shown();
      check('still plays with both', await until(() => shown() > before + const Duration(seconds: 2), 20));

      // ---- picture in picture
      // Android TVs may come without it; iPhone and iPad do not offer it yet.
      check('picture in picture offered', Pip.supported || DeviceIdentity.isTv || Platform.isIOS);
      if (Pip.supported) {
        await controls();
        await tap(find.byTooltip('Picture in picture over other apps'));
        final small = await until(() => Platform.isIOS ? Pip.away.value : Pip.active.value, 35);
        check('picture in picture opens', small);
        if (Platform.isIOS && small) {
          final from = await at();
          check('picture in picture keeps playing', await until(() async => await at() > from + 1, 25));
        }
        if (!Platform.isAndroid) {
          Pip.exit();
          await t.pump(const Duration(seconds: 1));
          check('picture in picture closes', !Pip.active.value && !Pip.away.value);
        }
      }
      if (Platform.isAndroid) {
        // The system's window can only be left from outside the app.
        // ignore: avoid_print
        print('ACTION leave-pip');
        await until(() => !Pip.active.value, 25);
      }
      await tell('/Stop');
      check('$name stops', await until(() => video() == null));
    }
    check('player is gone', PlayerHost.state.value == null);
    if (Platform.isIOS && t.view.physicalSize.shortestSide / t.view.devicePixelRatio < 600) {
      check('the iPhone stands upright again', await until(() => t.view.physicalSize.height > t.view.physicalSize.width, 5));
      await until(() => false, 2);
      // Only told, not judged: a simulator has no sensor that knows how it is held.
      // ignore: avoid_print
      print('     still upright: ${t.view.physicalSize.height > t.view.physicalSize.width}');
    }

    // ---- favorite and watched, as in the TV apps
    final film = (await api('GET', '/Items?recursive=true&includeItemTypes=Movie&searchTerm=Copper%20Moon'))['Items'][0]['Id'];
    Future<Map> marks() async => (await api('GET', '/Items?ids=$film&enableUserData=true'))['Items'][0]['UserData'] as Map;
    await api('DELETE', '/UserFavoriteItems/$film');
    // The test films are so short that stopping them marks them as watched, and Jellyfin leaves those out of "similar".
    for (final f in (await api('GET', '/Items?recursive=true&includeItemTypes=Movie'))['Items'] as List) {
      await api('DELETE', '/UserPlayedItems/${f['Id']}');
    }
    // The phone may still be turning back when the first tap comes.
    bool onPage() => seen(find.text('Mark as played')) || seen(find.text('Mark as unplayed'));
    for (var i = 0; i < 3 && !onPage(); i++) {
      await reveal(find.text('Copper Moon'));
      await go(find.text('Copper Moon'), onPage);
    }
    check('title page has favorite and watched', await until(() => seen(find.text('Add to favorites')) && seen(find.text('Mark as played'))));
    await tap(find.text('Add to favorites'));
    check('favorite reaches the server', await until(() async => (await marks())['IsFavorite'] == true) && await until(() => seen(find.text('Remove from favorites'))));
    await tap(find.text('Mark as played'));
    check('watched reaches the server', await until(() async => (await marks())['Played'] == true) && await until(() => seen(find.text('Mark as unplayed'))));
    await tap(find.text('Mark as unplayed'));
    check('watched can be taken back', await until(() async => (await marks())['Played'] == false));
    check('title page has more like it', await until(() => seen(find.text('More Like This', skipOffstage: false))));
    await tap(find.byType(BackButton));
    final row = find.text('Favorites');
    for (var i = 0; i < 6 && !await until(() => seen(row), 2); i++) {
      await t.dragFrom(Offset(t.view.physicalSize.width / t.view.devicePixelRatio / 2, 400), const Offset(0, -300));
    }
    check('home has a Favorites row', seen(row));
    // The top bar with the menu hides while a phone scrolls down.
    for (var i = 0; i < 9 && !seen(find.byTooltip('Menu').hitTestable()); i++) {
      await t.dragFrom(Offset(t.view.physicalSize.width / t.view.devicePixelRatio / 2, 250), const Offset(0, 300));
      await t.pump(const Duration(milliseconds: 500));
    }
    await api('DELETE', '/UserFavoriteItems/$film');

    // ---- search with typing mistakes, then the kids' profile
    final box = find.byKey(const Key('stream-search-field'));
    Finder poster(String name) => find.descendant(of: find.byType(GridView), matching: find.text(name));
    Future<void> search(String text) async {
      // With a remote the box opens for typing on OK.
      final gate = find.byKey(const Key('remote-search-gate'));
      if (text.isNotEmpty && seen(gate)) await tap(gate, 1);
      await t.enterText(box, text);
      await t.pump(const Duration(milliseconds: 600));
    }
    await until(() => seen(box));
    await search('coper mon');
    check('search forgives mistakes', await until(() => seen(poster('Copper Moon')) && !seen(poster('Star Harbor'))));
    await search('quiet orchrd');
    check('grown-ups find every film', await until(() => seen(poster('Quiet Orchard'))));
    await picture('search');
    await search('');
    FocusManager.instance.primaryFocus?.unfocus();
    final profile = find.byKey(const Key('home-profile'));
    Future<void> pin(String digits) async {
      await until(() => seen(find.byKey(const Key('pin-1'))));
      for (final d in digits.split('')) {
        await tap(find.byKey(Key('pin-$d')));
      }
    }
    await go(profile, () => seen(find.byKey(const Key('who-kids'))));
    await go(find.byKey(const Key('who-kids')), () => seen(find.byKey(const Key('pin-1'))));
    await picture('pin');
    await pin('2580');
    await t.pump(const Duration(milliseconds: 500));
    await pin('2580');
    check('kids home opens', await until(() => !seen(find.byKey(const Key('who-kids'))) && seen(find.descendant(of: profile, matching: find.text('K'))), 30));
    await picture('kids');
    await search('quiet orchard');
    check('kids do not find an adult film', !await until(() => seen(poster('Quiet Orchard')), 4 ~/ patience + 2));
    await search('star harbor');
    check('kids find their own films', await until(() => seen(poster('Star Harbor'))));
    await search('');
    FocusManager.instance.primaryFocus?.unfocus();
    final adult = (await api('GET', '/Items?recursive=true&includeItemTypes=Movie&searchTerm=Quiet%20Orchard'))['Items'][0]['Id'];
    await session();
    await tell('?playCommand=PlayNow&itemIds=$adult');
    check('nobody can send kids an adult film', !await until(() => shown() > Duration.zero, 8 ~/ patience + 2));
    if (PlayerHost.state.value != null) PlayerHost.close();
    await until(() => seen(profile.hitTestable()));
    await go(profile, () => seen(find.byKey(const Key('who-me'))));
    await go(find.byKey(const Key('who-me')), () => seen(find.byKey(const Key('pin-1'))));
    await pin('1111');
    check('a wrong PIN does not leave kids mode', await until(() => seen(find.text('Wrong PIN.'))));
    await pin('2580');
    check('the PIN leaves kids mode', await until(() => !seen(find.byKey(const Key('who-me'))) && seen(find.byTooltip('Menu')), 30));

    // ---- every settings page, then Seerr
    await tap(find.byTooltip('Menu'), 5);
    if (!await tap(find.text('Settings'), 5)) await tap(find.byIcon(Icons.settings), 5);
    for (final page in ['Appearance', 'Playback', 'Language', 'WaterFrames', 'Kids mode', 'Requests & Seerr', 'Account', 'Update', 'About']) {
      var there = await until(() => seen(find.textContaining(page)), 5);
      for (var i = 0; i < 3 && !there; i++) {
        // Below the edge of a small window.
        await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, -250), warnIfMissed: false);
        there = await until(() => seen(find.textContaining(page)), 5);
      }
      check('settings has: $page', there);
    }
    final url = find.byKey(const Key('seerr-url-field'));
    final requests = find.textContaining('Requests & Seerr');
    // On a phone lying on its side the list has moved past it by now.
    for (var i = 0; i < 6 && !seen(requests.hitTestable()); i++) {
      await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, 150), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 500));
    }
    await go(requests, () => seen(url));
    await until(() => seen(url));
    await t.enterText(find.descendant(of: url, matching: find.byType(EditableText)).or(url), '127.0.0.1:${seerr.port}');
    final key = find.byKey(const Key('seerr-api-key-field'));
    await t.enterText(find.descendant(of: key, matching: find.byType(EditableText)).or(key), 'testkey');
    FocusManager.instance.primaryFocus?.unfocus();
    await tap(find.byKey(const Key('seerr-save-test')));
    check('Seerr connects without http in the address', await until(() => seen(find.byKey(const Key('seerr-disconnect'))) && seen(find.byKey(const Key('seerr-open-page'))), 25));
    // Phones shorten the tab's name.
    final tab = find.textContaining(RegExp(r'^(Movie )?Orphanage$'));
    for (var i = 0; i < 3 && !seen(tab.hitTestable()); i++) {
      final back = find.byType(BackButton);
      if (seen(back.hitTestable())) {
        await tap(back);
      } else {
        await tap(find.byIcon(Icons.arrow_back), 2);
      }
    }
    check('requests tab appears on home', await until(() => seen(tab)));
    await tap(tab);
    check('requests load', await until(() => seen(find.textContaining('Glass City')), 20));
    await seerr.close(force: true);
    // ignore: avoid_print
    print('SUMMARY ${Platform.operatingSystem} mobile=$isMobile ${results.length} checks, ${failed.length} failed');
    expect(failed, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 30)));
}

extension on Finder {
  Finder or(Finder other) => evaluate().isNotEmpty ? this : other;
}
