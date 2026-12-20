import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';

Widget notLoggedIn(BuildContext context) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('Not logged in'),
        ),
      ),
    );

const _containerTypes = {
  'Folder',
  'CollectionFolder',
  'BoxSet',
  'UserView',
  'Playlist',
};

void openItem(BuildContext context, MediaItem item) {
  if (_containerTypes.contains(item.type)) {
    context.push('/library/${item.id}', extra: item.name);
  } else {
    context.push('/item/${item.id}');
  }
}

String episodeLabel(MediaItem i) =>
    'S${i.parentIndexNumber ?? 0}E${i.indexNumber ?? 0} · ${i.name}';

void playItem(BuildContext context, MediaItem item, {bool fromStart = false}) {
  final title = item.type == 'Episode'
      ? '${item.seriesName ?? ''} · ${episodeLabel(item)}'
      : item.name;
  context.push(
    '/play',
    extra: PlayArgs(
      itemId: item.id,
      title: title,
      startTicks: fromStart ? 0 : item.positionTicks,
    ),
  );
}

String formatRuntime(int ticks) {
  final minutes = ticks ~/ 600000000;
  if (minutes >= 60) return '${minutes ~/ 60}h ${minutes % 60}m';
  return '${minutes}m';
}

String formatTicks(int ticks) {
  final total = ticks ~/ 10000000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}

class PosterCard extends StatelessWidget {
  final MediaItem item;
  final Session session;
  final double width;
  final bool landscape;
  final VoidCallback onTap;

  const PosterCard({
    super.key,
    required this.item,
    required this.session,
    required this.width,
    required this.onTap,
    this.landscape = false,
  });

  @override
  Widget build(BuildContext context) {
    final isEp = item.type == 'Episode';
    final h = landscape ? width * 9 / 16 : width * 1.5;
    final title = isEp ? (item.seriesName ?? item.name) : item.name;
    final sub = isEp ? episodeLabel(item) : (item.year?.toString() ?? '');

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: width,
              height: h,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      imageUrl(session, item.id),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => Container(
                        color: Colors.black26,
                        alignment: Alignment.center,
                        child: const Icon(Icons.movie, size: 36),
                      ),
                    ),
                    if (item.progress > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: item.progress,
                          minHeight: 4,
                        ),
                      ),
                    if (item.played)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: Icon(Icons.check_circle,
                            size: 18, color: Colors.greenAccent),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class ItemsRow extends StatelessWidget {
  final String title;
  final AsyncValue<List<MediaItem>> items;
  final Session session;

  const ItemsRow({
    super.key,
    required this.title,
    required this.items,
    required this.session,
  });

  @override
  Widget build(BuildContext context) {
    return items.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('$title: failed to load ($e)'),
      ),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(title,
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            SizedBox(
              height: 262,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: list.length,
                separatorBuilder: (context, i) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final it = list[i];
                  final land = it.type == 'Episode';
                  return PosterCard(
                    item: it,
                    session: session,
                    width: land ? 240 : 140,
                    landscape: land,
                    onTap: () => openItem(context, it),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
