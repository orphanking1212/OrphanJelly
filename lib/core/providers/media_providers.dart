import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/media_api.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import '../kids.dart';
import '../shuffle.dart';
import 'app_providers.dart';
import 'settings_provider.dart';

final mediaApiProvider = Provider<MediaApi>((ref) => MediaApi());

final resumeProvider = FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).resume(s);
});

final nextUpProvider = FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).nextUp(s);
});

final favoritesProvider =
    FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).favorites(s);
});

final latestProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, parentId) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).latest(s, parentId);
});

final streamSearchProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, query) async {
  final term = query.trim();
  if (term.isEmpty) return <MediaItem>[];
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).searchRanked(s, term, ref.watch(titlesProvider.future));
});

/// All titles, kept while the app runs and asked for again after ten minutes.
final titlesProvider = FutureProvider<List<MediaItem>>((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  final old = Timer(const Duration(minutes: 10), ref.invalidateSelf);
  ref.onDispose(old.cancel);
  return ref.read(mediaApiProvider).allTitles(s);
}, retry: (_, __) => null);

final recommendationsProvider = FutureProvider.autoDispose((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return (forYou: <MediaItem>[], because: <MediaItem>[], last: '');
  return ref.read(mediaApiProvider).recommendations(s);
});

final similarProvider =
    FutureProvider.autoDispose.family<List<MediaItem>, String>((ref, id) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).similar(s, id);
});

/// Everything the kids' profile would show, for the Kids tab of a grown-up.
final kidsTitlesProvider = FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final rules = ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  final all = await ref.read(mediaApiProvider).allTitles(s, types: 'Movie,Series');
  return Shuffle.of([
    for (final i in all)
      if ((ratingAge(i.officialRating) ?? (rules.$3 ? 0 : 99)) <= rules.$2) i,
  ], (i) => i.id);
});

final itemProvider =
    FutureProvider.autoDispose.family<MediaItem, String>((ref, id) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) throw StateError('Not logged in');
  return ref.read(mediaApiProvider).item(s, id);
});

final seasonsProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, seriesId) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).seasons(s, seriesId);
});

final episodesProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, (String, String)>((ref, key) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).episodes(s, key.$1, key.$2);
});

/// Home Screen Sections definitions. Empty when the plugin is missing or
/// unreachable, which makes the home page fall back to the built-in rows.
final homeSectionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <Map<String, dynamic>>[];
  try {
    return await ref.read(mediaApiProvider).homeSections(s);
  } catch (_) {
    return <Map<String, dynamic>>[];
  }
});

final sectionItemsProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, (String, String)>((ref, key) async {
  ref.watch(kidsRulesProvider);
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  final items =
      await ref.read(mediaApiProvider).homeSectionItems(s, key.$1, key.$2);
  return keepsOrder(key.$1) ? items : Shuffle.of(items, (i) => i.id, key.$1);
});

/// Rows whose order means something: what to watch next, and own lists.
bool keepsOrder(String section) => RegExp(
        'continue|resume|nextup|next_up|favou?rite|mylist|my_list|watchlist|watchagain|libraries|mymedia|livetv|upcoming',
        caseSensitive: false)
    .hasMatch(section);

/// After watching something: every row and page that shows how far one is.
void refreshWatched(void Function(ProviderOrFamily) invalidate) {
  invalidate(resumeProvider);
  invalidate(nextUpProvider);
  invalidate(itemProvider);
  invalidate(seasonsProvider);
  invalidate(episodesProvider);
  // The server's Home Screen Sections bring their own Continue Watching.
  invalidate(sectionItemsProvider);
}
