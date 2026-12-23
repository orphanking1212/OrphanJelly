import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/media_api.dart';
import 'app_providers.dart';

final mediaApiProvider = Provider<MediaApi>((ref) => MediaApi());

final resumeProvider = FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).resume(s);
});

final nextUpProvider = FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).nextUp(s);
});

final favoritesProvider =
    FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).favorites(s);
});

final latestProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, parentId) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).latest(s, parentId);
});

final streamSearchProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, query) async {
  final term = query.trim();
  if (term.isEmpty) return <MediaItem>[];
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).searchRanked(s, term);
});

final itemProvider =
    FutureProvider.autoDispose.family<MediaItem, String>((ref, id) async {
  final s = ref.watch(sessionProvider);
  if (s == null) throw StateError('Not logged in');
  return ref.read(mediaApiProvider).item(s, id);
});

final seasonsProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, seriesId) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).seasons(s, seriesId);
});

final episodesProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, (String, String)>((ref, key) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).episodes(s, key.$1, key.$2);
});

/// Home Screen Sections definitions. Empty when the plugin is missing or
/// unreachable, which makes the home page fall back to the built-in rows.
final homeSectionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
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
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).homeSectionItems(s, key.$1, key.$2);
});
