import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/media_api.dart';
import 'app_providers.dart';

final mediaApiProvider = Provider<MediaApi>((ref) => MediaApi());

final resumeProvider =
    FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).resume(s);
});

final nextUpProvider =
    FutureProvider.autoDispose<List<MediaItem>>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).nextUp(s);
});

final latestProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, parentId) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return <MediaItem>[];
  return ref.read(mediaApiProvider).latest(s, parentId);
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
