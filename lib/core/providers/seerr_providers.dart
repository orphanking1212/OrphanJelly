import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/seerr_api.dart';
import '../search_rank.dart';
import 'settings_provider.dart';

final seerrApiProvider = Provider<SeerrApiClient>((ref) => SeerrApi());

/// Active Seerr connection, or null when no server URL is configured.
///
/// A config can exist without authentication; callers check
/// [SeerrConfig.isAuthenticated] before loading protected data.
final seerrConfigProvider = Provider<SeerrConfig?>((ref) {
  final settings = ref.watch(settingsProvider).value;
  if (settings == null || !settings.hasSeerrConnection) return null;
  final url = normalizeSeerrUrl(settings.seerrUrl);
  if (url.isEmpty) return null;
  return SeerrConfig(
    baseUrl: url,
    apiKey: settings.seerrApiKey.trim(),
    sessionCookie: settings.seerrSessionCookie.trim(),
  );
});

/// The home tabs to show. Without a Seerr server there is nothing for Movie
/// Orphanage to do, so it stays away until one is connected, during setup or
/// later in Settings.
final visibleTabsProvider = Provider<List<String>>((ref) {
  final seerr = ref.watch(seerrConfigProvider.select((c) => c?.isAuthenticated ?? false));
  return [
    for (final t in ref.watch(activeLayoutProvider).visibleTabs)
      if ((t != 'orphanage' || seerr) &&
          (!const {'orphanage', 'kids'}.contains(t) ||
              !ref.watch(kidsRulesProvider).$1))
        t,
  ];
});

final seerrStatusProvider =
    FutureProvider.autoDispose<SeerrStatus>((ref) async {
  final config = ref.watch(seerrConfigProvider);
  if (config == null) {
    throw StateError('Seerr server is not configured');
  }
  return ref.read(seerrApiProvider).status(config);
});

final seerrDiscoverProvider =
    FutureProvider.autoDispose.family<List<SeerrMedia>, SeerrDiscover>(
  (ref, kind) async {
    final config = ref.watch(seerrConfigProvider);
    if (config == null) {
      throw StateError('Seerr server is not configured');
    }
    return ref.read(seerrApiProvider).discover(config, kind);
  },
);

final seerrSearchProvider =
    FutureProvider.autoDispose.family<List<SeerrMedia>, String>(
  (ref, query) async {
    final config = ref.watch(seerrConfigProvider);
    if (config == null) {
      throw StateError('Seerr server is not configured');
    }
    final found = await ref.read(seerrApiProvider).search(config, query);
    return rankByRelevance<SeerrMedia>(query, found, (m) => m.title);
  },
);

final seerrRequestsProvider =
    FutureProvider.autoDispose<List<SeerrRequest>>((ref) async {
  final config = ref.watch(seerrConfigProvider);
  if (config == null) {
    throw StateError('Seerr server is not configured');
  }
  return ref.read(seerrApiProvider).requests(config);
});
