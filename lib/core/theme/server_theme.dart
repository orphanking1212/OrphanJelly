import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_providers.dart';
import 'orphan_config.dart';

/// What a server's branding suggests. Every field is optional.
class ServerTheme {
  final Color? accent;
  final Color? background;
  final double? buttonRadius;
  const ServerTheme({this.accent, this.background, this.buttonRadius});
  static const none = ServerTheme();

  Map<String, dynamic> toJson() => {
        // ignore: deprecated_member_use
        'a': accent?.value,
        // ignore: deprecated_member_use
        'b': background?.value,
        'r': buttonRadius,
      };

  factory ServerTheme.fromJson(Map<String, dynamic> j) => ServerTheme(
        accent: j['a'] == null ? null : Color(j['a'] as int),
        background: j['b'] == null ? null : Color(j['b'] as int),
        buttonRadius: (j['r'] as num?)?.toDouble(),
      );
}

/// Parses #rgb, #rgba, #rrggbb, #rrggbbaa, rgb()/rgba() (comma or space form).
/// Alpha is ignored: the theme wants an opaque colour.
Color? parseCssColor(String raw) {
  final v = raw.trim().toLowerCase().replaceAll('!important', '').trim();
  final hex = RegExp(r'^#([0-9a-f]{3}|[0-9a-f]{4}|[0-9a-f]{6}|[0-9a-f]{8})$')
      .firstMatch(v);
  if (hex != null) {
    var h = hex.group(1)!;
    if (h.length <= 4) h = h.split('').map((c) => '$c$c').join();
    final n = int.parse(h.substring(0, 6), radix: 16);
    return Color(0xFF000000 | n);
  }
  final rgb = RegExp(r'^rgba?\(\s*([0-9.]+)[\s,]+([0-9.]+)[\s,]+([0-9.]+)')
      .firstMatch(v);
  if (rgb != null) {
    int ch(int i) => double.parse(rgb.group(i)!).round().clamp(0, 255).toInt();
    return Color.fromARGB(255, ch(1), ch(2), ch(3));
  }
  return null;
}

/// Parses "20px" or "0.5em" into logical pixels (1em = 16px).
double? parseCssLength(String raw) {
  final v = raw.trim().toLowerCase().replaceAll('!important', '').trim();
  final m = RegExp(r'^([0-9.]+)(px|em|rem)$').firstMatch(v);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null) return null;
  return m.group(2) == 'px' ? n : n * 16;
}

int _rgb(Color c) {
  // ignore: deprecated_member_use
  return c.value & 0xFFFFFF;
}

/// Reads a web client's custom CSS and guesses accent, background and button radius.
ServerTheme parseServerCss(String css) {
  final defs = <String, String>{};
  for (final m
      in RegExp(r'--([a-zA-Z0-9_-]+)\s*:\s*([^;{}]+)').allMatches(css)) {
    defs.putIfAbsent(m.group(1)!, () => m.group(2)!.trim());
  }

  Color? resolve(String value, [int depth = 0]) {
    final ref = RegExp(r'^var\(\s*--([a-zA-Z0-9_-]+)').firstMatch(value.trim());
    if (ref != null) {
      final next = defs[ref.group(1)!];
      if (next == null || depth > 3) return null;
      return resolve(next, depth + 1);
    }
    return parseCssColor(value);
  }

  // accent: Jellyfin palette token first, else the most-used colour variable
  Color? accent;
  final token = defs['jf-palette-primary-main'];
  if (token != null) accent = resolve(token);
  if (accent == null) {
    final uses = <String, int>{};
    for (final m in RegExp(r'var\(\s*--([a-zA-Z0-9_-]+)').allMatches(css)) {
      final name = m.group(1)!;
      uses[name] = (uses[name] ?? 0) + 1;
    }
    var best = 0;
    for (final e in uses.entries) {
      final def = defs[e.key];
      if (def == null) continue;
      final c = resolve(def);
      if (c != null && e.value > best) {
        best = e.value;
        accent = c;
      }
    }
  }

  // background: colour set on body / html, else the most frequent very dark colour
  Color? background;
  for (final m
      in RegExp(r'(?:^|[}\s,])(?:html|body)\s*\{([^}]*)\}').allMatches(css)) {
    final d =
        RegExp(r'background(?:-color)?\s*:\s*([^;}]+)').firstMatch(m.group(1)!);
    if (d == null) continue;
    final c = resolve(d.group(1)!.trim());
    if (c != null) {
      background = c;
      break;
    }
  }
  if (background == null) {
    final counts = <int, int>{};
    for (final m
        in RegExp(r'#[0-9a-fA-F]{3,8}\b|rgba?\([^)]*\)').allMatches(css)) {
      final c = parseCssColor(m.group(0)!);
      if (c == null) continue;
      final key = _rgb(c);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    var bgCount = 0;
    for (final e in counts.entries) {
      final c = Color(0xFF000000 | e.key);
      if (e.key != 0 && c.computeLuminance() < 0.06 && e.value > bgCount) {
        bgCount = e.value;
        background = c;
      }
    }
  }

  double? radius;
  final r = defs['jf-shape-borderRadius'];
  if (r != null) radius = parseCssLength(r);

  return ServerTheme(
      accent: accent, background: background, buttonRadius: radius);
}

Future<String?> _httpGet(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final req = await client.getUrl(Uri.parse(url));
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    return await res.transform(utf8.decoder).join();
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

String _hex(Color? c) =>
    c == null ? 'none' : '#${_rgb(c).toRadixString(16).padLeft(6, '0')}';

String _cleanUrl(String raw) => raw.trim().replaceAll(RegExp(r'/+$'), '');

/// Base URL of the server whose branding should be shown. The logged-in
/// session wins, then the selected profile, then the configured default.
final activeServerThemeUrlProvider = Provider<String>((ref) {
  final session = ref.watch(sessionProvider);
  final sessionUrl = _cleanUrl(session?.baseUrl ?? '');
  if (sessionUrl.isNotEmpty) return sessionUrl;

  final profile = ref.watch(selectedProfileProvider);
  if (profile != null) {
    final remote = _cleanUrl(profile.remoteUrl);
    if (remote.isNotEmpty) return remote;
    final local = _cleanUrl(profile.localUrl);
    if (local.isNotEmpty) return local;
  }
  return _cleanUrl(kServerUrl);
});

/// Theme for one server (keyed by base URL). Falls back to the last cached
/// result when the server can't be reached, and to the default theme otherwise.
final serverThemeProvider =
    FutureProvider.family<ServerTheme, String>((ref, baseUrl) async {
  final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
  final prefs = await SharedPreferences.getInstance();
  final key = 'server_theme_$base';

  final body = await _httpGet('$base/Branding/Configuration');
  if (body != null) {
    try {
      final css = (jsonDecode(body) as Map)['CustomCss'] as String? ?? '';
      final t = parseServerCss(css);
      await prefs.setString(key, jsonEncode(t.toJson()));
      debugPrint('[JL] server theme: accent=${_hex(t.accent)} '
          'background=${_hex(t.background)} buttonRadius=${t.buttonRadius} '
          '(css ${css.length} chars)');
      return t;
    } catch (e) {
      debugPrint('[JL] server theme parse failed: $e');
    }
  }
  final cached = prefs.getString(key);
  if (cached != null) {
    try {
      return ServerTheme.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    } catch (_) {}
  }
  return ServerTheme.none;
});
