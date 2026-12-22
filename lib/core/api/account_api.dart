import 'dart:convert';
import 'package:dio/dio.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';

/// A server message written for people, used instead of raw HTTP errors.
String accountError(Object e) {
  if (e is DioException) {
    final code = e.response?.statusCode;
    if (code == 401) return 'The username or password is not right.';
    if (code == 403) return 'The server did not allow that.';
    if (code != null) return 'The server answered with error $code.';
    return 'The server could not be reached.';
  }
  return e is AccountException ? e.message : '$e';
}

/// Opens the mail app with a written message; nothing is sent by itself.
Uri mailTo(String address, String subject, String body) =>
    Uri.parse('mailto:$address?subject=${Uri.encodeComponent(subject)}'
        '&body=${Uri.encodeComponent(body)}');

class AccountException implements Exception {
  final String message;
  const AccountException(this.message);
  @override
  String toString() => message;
}

class JellyfinUser {
  final String id;
  final String name;
  final bool isAdmin;
  final bool isDisabled;
  final bool hasPassword;
  final Map<String, dynamic> configuration;

  const JellyfinUser({
    required this.id,
    required this.name,
    this.isAdmin = false,
    this.isDisabled = false,
    this.hasPassword = true,
    this.configuration = const {},
  });

  factory JellyfinUser.fromJson(Map<String, dynamic> j) {
    final policy = (j['Policy'] as Map?) ?? const {};
    return JellyfinUser(
      id: '${j['Id']}',
      name: '${j['Name']}',
      isAdmin: policy['IsAdministrator'] == true,
      isDisabled: policy['IsDisabled'] == true,
      hasPassword: j['HasPassword'] != false,
      configuration:
          Map<String, dynamic>.from((j['Configuration'] as Map?) ?? const {}),
    );
  }
}

/// What a server's login page says, and how it lets people sign up.
class SignUpInfo {
  final String text;
  final Uri? link;
  final String? email;
  const SignUpInfo({this.text = '', this.link, this.email});

  static final _ownLine =
      RegExp(r'\s*\[Request an account\]\(mailto:([^)\s]*)\)');
  static final _address = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

  static bool isEmail(String text) => _address.hasMatch(text);

  /// The login message [raw] with [email] as the place to send requests, or
  /// without one when it is empty. The owner's own words are kept.
  static String withRequestEmail(String raw, String email) {
    final rest = raw.replaceAll(_ownLine, '').trimRight();
    if (email.isEmpty) return rest;
    final line = '[Request an account](mailto:$email)';
    return rest.isEmpty ? line : '$rest\n\n$line';
  }

  /// Reads the server owner's login message, which may be HTML or Markdown.
  factory SignUpInfo.parse(String raw) {
    Uri? link;
    String? email = _ownLine.firstMatch(raw)?[1];
    for (final m
        in RegExp(r'''(?:https?://|mailto:)[^\s"'<>)\]]+''').allMatches(raw)) {
      final uri = Uri.tryParse(m[0]!);
      if (uri == null) continue;
      if (uri.scheme == 'mailto') {
        email ??= uri.path;
      } else if (uri.host.isNotEmpty) {
        link ??= uri;
      }
    }
    final text = raw
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'<style.*?</style>', dotAll: true), '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    email ??= RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]*\w').firstMatch(text)?[0];
    return SignUpInfo(text: text, link: link, email: email);
  }
}

/// A request for an account, sent by hand to the person who runs the server.
/// It never holds a password.
class AccountRequest {
  final String name;
  final String server;
  final String contact;
  final String note;
  const AccountRequest({
    required this.name,
    required this.server,
    this.contact = '',
    this.note = '',
  });

  static final _code = RegExp(r'OJ1-([A-Za-z0-9_-]+={0,2})');

  String get message {
    final code = base64Url.encode(utf8
        .encode(jsonEncode({'n': name, 's': server, 'c': contact, 't': note})));
    return [
      'Hi! Could I have an account on your Jellyfin server?',
      '',
      'Username: $name',
      'Server: $server',
      if (contact.isNotEmpty) 'Reach me at: $contact',
      if (note.isNotEmpty) 'Note: $note',
      '',
      'To add me in OrphanJelly: Settings > Account > Add a person, then '
          'paste this whole message.',
      'OJ1-$code',
    ].join('\n');
  }

  /// Finds a request in pasted text. Null when there is none.
  static AccountRequest? parse(String text) {
    // Mail apps may break the long code over several lines.
    final start = text.indexOf('OJ1-');
    if (start < 0) return null;
    final joined = text.substring(start).replaceAll(RegExp(r'\s+'), '');
    for (final source in [text, joined]) {
      final m = _code.firstMatch(source);
      if (m == null) continue;
      try {
        final j = jsonDecode(utf8.decode(base64Url.decode(m[1]!))) as Map;
        final name = '${j['n'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        return AccountRequest(
          name: name,
          server: '${j['s'] ?? ''}',
          contact: '${j['c'] ?? ''}',
          note: '${j['t'] ?? ''}',
        );
      } catch (_) {}
    }
    return null;
  }
}

class AccountApi {
  Dio _dio(String baseUrl, [String? token]) => Dio(BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Authorization': token == null
              ? DeviceIdentity.authHeader
              : '${DeviceIdentity.authHeader}, Token="$token"',
        },
      ));

  Dio _user(Session s) => _dio(s.baseUrl, s.token);

  /// Posts to the current address, or the one older servers use.
  Future<void> _post(Session s, String path, String legacy,
      Map<String, dynamic> query, Object data) async {
    try {
      await _user(s).post<void>(path, queryParameters: query, data: data);
    } on DioException catch (e) {
      if (e.response?.statusCode != 404 && e.response?.statusCode != 405) {
        rethrow;
      }
      await _user(s).post<void>(legacy, data: data);
    }
  }

  Future<JellyfinUser> me(Session s) async {
    final r = await _user(s).get('/Users/Me');
    return JellyfinUser.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<void> changePassword(Session s, String current, String next) async {
    try {
      await _post(s, '/Users/Password', '/Users/${s.userId}/Password',
          {'userId': s.userId}, {'CurrentPw': current, 'NewPw': next});
    } on DioException catch (e) {
      // Servers answer 403 both for a wrong password and a locked account.
      if (e.response?.statusCode == 403) {
        throw const AccountException(
            'The current password is not right, or this account may not '
            'change its password.');
      }
      rethrow;
    }
  }

  /// Changes some of the user's server-side preferences, keeping the others.
  Future<void> updateConfiguration(
      Session s, Map<String, dynamic> changes) async {
    final fresh = (await me(s)).configuration;
    await _post(s, '/Users/Configuration', '/Users/${s.userId}/Configuration',
        {'userId': s.userId}, {...fresh, ...changes});
  }

  // --- Quick Connect ---

  Future<bool> quickConnectEnabled(String baseUrl) async {
    try {
      final r = await _dio(baseUrl).get('/QuickConnect/Enabled');
      return r.data == true || '${r.data}'.toLowerCase() == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<({String code, String secret})> quickConnectStart(
      String baseUrl) async {
    final r = await _dio(baseUrl).post('/QuickConnect/Initiate');
    return (code: '${r.data['Code']}', secret: '${r.data['Secret']}');
  }

  /// The session once the code was approved elsewhere, otherwise null.
  Future<Session?> quickConnectPoll(String baseUrl, String secret) async {
    final dio = _dio(baseUrl);
    final r = await dio
        .get('/QuickConnect/Connect', queryParameters: {'secret': secret});
    if (r.data['Authenticated'] != true) return null;
    final a = await dio
        .post('/Users/AuthenticateWithQuickConnect', data: {'Secret': secret});
    final u = a.data['User'] as Map;
    return Session(
      baseUrl: baseUrl,
      token: '${a.data['AccessToken']}',
      userId: '${u['Id']}',
      userName: '${u['Name']}',
    );
  }

  /// Lets another device showing [code] sign in as this user.
  Future<void> quickConnectApprove(Session s, String code) async {
    try {
      final r = await _user(s)
          .post('/QuickConnect/Authorize', queryParameters: {'code': code});
      if (r.data == false) throw const AccountException('That code is wrong.');
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        throw const AccountException('That code is wrong or has run out.');
      }
      rethrow;
    }
  }

  // --- Accounts ---

  Future<SignUpInfo> signUpInfo(String baseUrl) async {
    final r = await _dio(baseUrl).get('/Branding/Configuration');
    final d = r.data;
    return SignUpInfo.parse(d is Map ? '${d['LoginDisclaimer'] ?? ''}' : '');
  }

  /// Puts [email] in the server's public login message, where the app and the
  /// server's own web page offer it to people without an account.
  Future<void> setRequestEmail(Session s, String email) async {
    const path = '/System/Configuration/branding';
    final r = await _user(s).get(path);
    // The server replaces everything at once, so the rest is sent back as is.
    final all = Map<String, dynamic>.from(r.data as Map);
    all['LoginDisclaimer'] =
        SignUpInfo.withRequestEmail('${all['LoginDisclaimer'] ?? ''}', email);
    await _user(s).post<void>(path, data: all);
  }

  Future<List<JellyfinUser>> users(Session s) async {
    final r = await _user(s).get('/Users');
    return [
      for (final u in r.data as List)
        JellyfinUser.fromJson(Map<String, dynamic>.from(u as Map)),
    ];
  }

  Future<void> createUser(Session s, String name, String password) async {
    try {
      await _user(s)
          .post<void>('/Users/New', data: {'Name': name, 'Password': password});
    } on DioException catch (e) {
      if (e.response?.statusCode == 400) {
        throw const AccountException(
            'The server refused that name. It may be taken already.');
      }
      rethrow;
    }
  }
}
