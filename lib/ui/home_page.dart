import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import 'widgets.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  bool _isVideoLibrary(Map<String, dynamic> l) {
    final t = (l['CollectionType'] ?? '') as String;
    return t == 'movies' || t == 'tvshows';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null) return notLoggedIn(context);

    final libs = ref.watch(librariesProvider);
    final resume = ref.watch(resumeProvider);
    final nextUp = ref.watch(nextUpProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Hi, ${session.userName}'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(resumeProvider);
              ref.invalidate(nextUpProvider);
              ref.invalidate(latestProvider);
              ref.invalidate(librariesProvider);
            },
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () {
              ref.read(sessionProvider.notifier).set(null);
              context.go('/');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ItemsRow(title: 'Continue Watching', items: resume, session: session),
          ItemsRow(title: 'Next Up', items: nextUp, session: session),
          libs.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Error loading libraries: $e'),
            ),
            data: (items) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Libraries',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final l in items)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.video_library),
                          label: Text((l['Name'] ?? '?') as String),
                          onPressed: () => context.push(
                            '/library/${l['Id']}',
                            extra: (l['Name'] ?? 'Library') as String,
                          ),
                        ),
                    ],
                  ),
                ),
                for (final l in items)
                  if (_isVideoLibrary(l))
                    _LatestRow(
                      libraryId: l['Id'] as String,
                      libraryName: (l['Name'] ?? '') as String,
                      session: session,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LatestRow extends ConsumerWidget {
  final String libraryId;
  final String libraryName;
  final Session session;
  const _LatestRow({
    required this.libraryId,
    required this.libraryName,
    required this.session,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ItemsRow(
      title: 'Latest in $libraryName',
      items: ref.watch(latestProvider(libraryId)),
      session: session,
    );
  }
}
