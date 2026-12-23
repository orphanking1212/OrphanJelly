import 'seerr_api.dart';

/// Every address worth trying for what someone typed, likeliest first. People
/// type "192.168.1.10", "seerr.example.com", "nas:5055" or paste a whole page
/// address such as "https://seerr.example.com/login".
List<String> seerrAddresses(String input) {
  var typed = input.trim().split(RegExp(r'[?#]')).first;
  if (typed.isEmpty) return const [];
  final scheme = RegExp(r'^https?://', caseSensitive: false).stringMatch(typed);
  typed = typed.substring(scheme?.length ?? 0);
  final slash = typed.indexOf('/');
  final host = slash < 0 ? typed : typed.substring(0, slash);
  if (host.isEmpty) return const [];
  final path = slash < 0
      ? ''
      : normalizeSeerrUrl('http://x${typed.substring(slash)}').substring(8);
  final short = path.replaceFirst(
      RegExp(
          r'/(login|setup|discover|requests|issues|users|profile|settings|movie|tv|api/v1)(/.*)?$'),
      '');
  final port = RegExp(r':\d+$').hasMatch(host);
  final name = RegExp('[a-z]', caseSensitive: false).hasMatch(host) &&
      host.contains('.') &&
      !host.startsWith('[');
  final secure = scheme?.toLowerCase() == 'https://';
  final schemes = secure
      ? ['https://']
      : scheme == null || !port
          ? name && !port
              ? ['https://', 'http://']
              : ['http://', 'https://']
          : ['http://'];
  return {
    for (final p in {path, short})
      for (final s in schemes) '$s$host$p',
    // Seerr's own port, for a computer's bare address. Never in place of
    // https: that would send a password unprotected.
    if (!port && !secure) 'http://$host:5055',
  }.toList();
}

/// The first of [seerrAddresses] where Seerr answers. All are asked at once.
/// Throws the first address's problem when none does.
Future<(String, SeerrStatus)> findSeerr(SeerrApiClient api, String input,
    {String apiKey = ''}) async {
  final all = seerrAddresses(input);
  if (all.isEmpty) throw const SeerrApiException('Enter the Seerr server URL.');
  Object? problem;
  final asked = [
    for (final url in all)
      api.status(SeerrConfig(baseUrl: url, apiKey: apiKey)).then<Object>(
          (s) => s.version == 'unknown'
              ? const SeerrApiException('That address is not a Seerr server.')
              : s,
          onError: (Object e) => e),
  ];
  for (var i = 0; i < all.length; i++) {
    final answer = await asked[i];
    if (answer is SeerrStatus) return (all[i], answer);
    problem ??= answer;
  }
  throw problem!;
}
