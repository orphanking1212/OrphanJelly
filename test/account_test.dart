import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/account_api.dart';
import 'package:orphanjelly/core/api/jellyfin_api.dart';
import 'package:orphanjelly/ui/settings/account_dialogs.dart';

/// A small Jellyfin: [old] answers only the addresses of older versions.
Future<(HttpServer, List<String>)> _server({bool old = false}) async {
  final calls = <String>[];
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((r) async {
    final body = await utf8.decoder.bind(r).join();
    calls.add('${r.method} ${r.uri} $body');
    final res = r.response..headers.contentType = ContentType.json;
    switch (r.uri.path) {
      case '/Users/Password' || '/Users/Configuration' when old:
        res.statusCode = 404;
      case '/Users/Password' || '/Users/u/Password':
        res.statusCode = jsonDecode(body)['CurrentPw'] == 'old' ? 204 : 403;
      case '/Users/Configuration' || '/Users/u/Configuration':
        res.statusCode = 204;
      case '/Users/Me':
        res.write(jsonEncode({
          'Id': 'u',
          'Name': 'Sam',
          'Policy': {'IsAdministrator': true},
          'Configuration': {
            'SubtitleMode': 'Smart',
            'PlayDefaultAudioTrack': true
          },
        }));
      case '/Users/New':
        res.statusCode = body.contains('taken') ? 400 : 200;
      case '/System/Configuration/branding' when r.method == 'GET':
        res.write(jsonEncode({
          'LoginDisclaimer': '<b>Hello</b>',
          'CustomCss': 'body{}',
          'SplashscreenEnabled': true,
        }));
      case '/System/Configuration/branding':
        res.statusCode = 204;
      case '/QuickConnect/Enabled':
        res.write('true');
      case '/QuickConnect/Initiate':
        res.write('{"Code":"123456","Secret":"s"}');
      case '/QuickConnect/Connect':
        final n = calls.where((c) => c.contains('/Connect?')).length;
        res.write('{"Authenticated":${n > 1}}');
      case '/Users/AuthenticateWithQuickConnect':
        res.write('{"AccessToken":"tok","User":{"Id":"u","Name":"Sam"}}');
      case '/QuickConnect/Authorize':
        res.statusCode = r.uri.query == 'code=123456' ? 200 : 404;
        res.write('true');
      default:
        res.statusCode = 404;
    }
    await res.close();
  });
  addTearDown(() => server.close(force: true));
  return (server, calls);
}

void main() {
  final api = AccountApi();
  Session session(HttpServer s) => Session(
      baseUrl: 'http://127.0.0.1:${s.port}',
      token: 'tok',
      userId: 'u',
      userName: 'Sam');

  for (final old in [false, true]) {
    test('password and preferences on ${old ? 'older' : 'current'} servers',
        () async {
      final (server, calls) = await _server(old: old);
      final s = session(server);
      await api.changePassword(s, 'old', 'new');
      expect(calls.last, contains('{"CurrentPw":"old","NewPw":"new"}'));
      await expectLater(api.changePassword(s, 'wrong', 'new'),
          throwsA(isA<AccountException>()));
      await api.updateConfiguration(s, {'SubtitleMode': 'Always'});
      expect(calls.last, contains('"SubtitleMode":"Always"'));
      expect(calls.last, contains('"PlayDefaultAudioTrack":true'),
          reason: 'other preferences are kept');
    });
  }

  test('quick connect signs in after approval, and approves others', () async {
    final (server, _) = await _server();
    final s = session(server);
    expect(await api.quickConnectEnabled(s.baseUrl), isTrue);
    final q = await api.quickConnectStart(s.baseUrl);
    expect(q.code, '123456');
    expect(await api.quickConnectPoll(s.baseUrl, q.secret), isNull);
    expect((await api.quickConnectPoll(s.baseUrl, q.secret))?.token, 'tok');
    await api.quickConnectApprove(s, '123456');
    await expectLater(
        api.quickConnectApprove(s, '1'), throwsA(isA<AccountException>()));
  });

  test('owners can create accounts', () async {
    final (server, calls) = await _server();
    final s = session(server);
    expect((await api.me(s)).isAdmin, isTrue);
    await api.createUser(s, 'Kim', 'pw');
    expect(calls.last, contains('{"Name":"Kim","Password":"pw"}'));
    await expectLater(
        api.createUser(s, 'taken', 'pw'), throwsA(isA<AccountException>()));
    expect(temporaryPassword(Random(1)), matches(r'^\w{4}-\w{4}-\w{4}$'));
  });

  test('requests go to the address the owner chose', () async {
    final (server, calls) = await _server();
    await api.setRequestEmail(session(server), 'me@home.example');
    final sent = jsonDecode(calls.last.split(' ').skip(2).join(' ')) as Map;
    expect(sent['CustomCss'], 'body{}', reason: 'the rest is kept');
    expect(sent['SplashscreenEnabled'], isTrue);
    final message = '${sent['LoginDisclaimer']}';
    expect(message, startsWith('<b>Hello</b>'));
    expect(SignUpInfo.parse(message).email, 'me@home.example');

    final moved = SignUpInfo.withRequestEmail(message, 'new@home.example');
    expect(SignUpInfo.parse(moved).email, 'new@home.example');
    expect(moved, isNot(contains('me@home')));
    expect(SignUpInfo.withRequestEmail(moved, ''), '<b>Hello</b>');
    expect(SignUpInfo.isEmail('a+b@c.co.uk'), isTrue);
    expect(SignUpInfo.isEmail('a)b@c.d'), isFalse);
    expect('${mailTo('a@b.org', 'Hi & bye', 'x y')}',
        'mailto:a@b.org?subject=Hi%20%26%20bye&body=x%20y');
  });

  test('a request survives being sent and pasted back', () {
    const r = AccountRequest(
        name: 'Zoë', server: 'https://x.example', contact: 'chat', note: 'hi');
    final wrapped =
        '> ${r.message.replaceAllMapped(RegExp('.{60}'), (m) => '${m[0]}\n')}';
    for (final text in [r.message, 'FW:\n${r.message}\n\nThanks', wrapped]) {
      final back = AccountRequest.parse(text);
      expect(back?.name, 'Zoë', reason: text);
      expect(back?.contact, 'chat');
    }
    expect(AccountRequest.parse('hello'), isNull);
    expect(AccountRequest.parse('OJ1-notreal'), isNull);
  });

  test('sign-up details are found in the login message', () {
    final html = SignUpInfo.parse(
        '<p>Hi &amp; welcome.<br><a href="https://join.example.com/i?a=1">Join</a></p>');
    expect(html.text, 'Hi & welcome. Join');
    expect('${html.link}', 'https://join.example.com/i?a=1');
    final md = SignUpInfo.parse('[Join](https://join.example.com) or a@b.org');
    expect(md.link?.host, 'join.example.com');
    expect(md.email, 'a@b.org');
    expect(SignUpInfo.parse('').link, isNull);
  });
}
