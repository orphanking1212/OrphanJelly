import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import '../core/providers/settings_provider.dart';
import 'cast_sheet.dart';
import 'sync_sheet.dart';
import 'downloads_page.dart';
import 'waterframes_button.dart';
import 'widgets.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';

class ItemPage extends ConsumerWidget {
  final String itemId;
  const ItemPage({super.key, required this.itemId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null) return notLoggedIn(context);
    final item = ref.watch(itemProvider(itemId));

    return Scaffold(
      appBar: AppBar(
        title: const OrphanTitle(),
      ),
      body: item.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (it) => _Detail(item: it, session: session),
      ),
    );
  }
}

/// Favorite and watched, as in the TV apps.
class _Marks extends ConsumerStatefulWidget {
  final MediaItem item;
  final Session session;
  const _Marks({super.key, required this.item, required this.session});

  @override
  ConsumerState<_Marks> createState() => _MarksState();
}

class _MarksState extends ConsumerState<_Marks> {
  late bool _favorite = widget.item.favorite, _played = widget.item.played;
  bool _busy = false;

  @override
  void didUpdateWidget(_Marks old) {
    super.didUpdateWidget(old);
    if (_busy) return;
    _favorite = widget.item.favorite;
    _played = widget.item.played;
  }

  Future<void> _set({bool? favorite, bool? played}) async {
    if (_busy) return;
    final wasFavorite = _favorite, wasPlayed = _played;
    final app = ProviderScope.containerOf(context);
    setState(() {
      _busy = true;
      _favorite = favorite ?? _favorite;
      _played = played ?? _played;
    });
    final api = ref.read(mediaApiProvider), id = widget.item.id;
    try {
      if (favorite != null) await api.setFavorite(widget.session, id, favorite);
      if (played != null) await api.setPlayed(widget.session, id, played);
      app.invalidate(favoritesProvider);
      app.invalidate(itemProvider);
      if (played != null) {
        app.invalidate(resumeProvider);
        app.invalidate(nextUpProvider);
        app.invalidate(episodesProvider);
      }
    } catch (_) {
      if (!mounted) return;
      _favorite = wasFavorite;
      _played = wasPlayed;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The server did not save that.')));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          TextButton.icon(
            onPressed: () => _set(favorite: !_favorite),
            icon: Icon(_favorite ? Icons.favorite : Icons.favorite_border),
            label: Text(_favorite ? 'Remove from favorites' : 'Add to favorites'),
          ),
          TextButton.icon(
            onPressed: () => _set(played: !_played),
            icon: Icon(_played ? Icons.check_circle : Icons.check_circle_outline),
            label: Text(_played ? 'Mark as unplayed' : 'Mark as played'),
          ),
        ],
      );
}

class _Detail extends ConsumerWidget {
  final MediaItem item;
  final Session session;
  const _Detail({required this.item, required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final resume = ref.watch(settingsProvider).value?.resumePlayback ?? true;
    final canResume = resume && item.positionTicks > 0;
    final isShow = item.type == 'Series' || item.type == 'Season';
    final isEpisode = item.type == 'Episode';
    final playable = !isShow && item.type != 'BoxSet' && item.type != 'Folder';
    final seriesId = item.type == 'Series' ? item.id : item.seriesId;

    final meta = <String>[
      if (item.year != null) '${item.year}',
      if (item.officialRating != null) item.officialRating!,
      if (item.runTimeTicks > 0) formatRuntime(item.runTimeTicks),
      if (item.rating != null) '★ ${item.rating!.toStringAsFixed(1)}',
    ];

    final poster = SizedBox(
      width: isEpisode ? 320 : 220,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AspectRatio(
          aspectRatio: isEpisode ? 16 / 9 : 2 / 3,
          child: Image.network(
            imageUrl(session, item.id, maxHeight: 600),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => Container(
              color: theme.colorScheme.surfaceContainerHighest,
              child: const Icon(Icons.movie, size: 48),
            ),
          ),
        ),
      ),
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isEpisode && item.seriesName != null)
          Text(item.seriesName!, style: theme.textTheme.titleMedium),
        Text(item.name, style: theme.textTheme.headlineMedium),
        if (item.type != 'Series' && item.seriesId != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: FilledButton.tonalIcon(
              key: const Key('go-to-series'),
              onPressed: () => context.push('/item/${item.seriesId}'),
              icon: const Icon(Icons.video_library),
              label: const Text('Go to series'),
            ),
          ),
        if (isEpisode)
          Text(
            'Season ${item.parentIndexNumber ?? 0}, Episode ${item.indexNumber ?? 0}',
            style: theme.textTheme.bodyMedium,
          ),
        const SizedBox(height: 8),
        if (meta.isNotEmpty)
          Text(meta.join('  ·  '), style: theme.textTheme.bodyMedium),
        if (item.genres.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in item.genres) Chip(label: Text(g)),
            ],
          ),
        ],
        if (item.overview != null && item.overview!.isNotEmpty) ...[
          const SizedBox(height: 16),
          _Overview(item.overview!, short: isShow || isEpisode),
        ],
        const SizedBox(height: 20),
        if (playable)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => playItem(context, item, resume: resume),
                icon: const Icon(Icons.play_arrow),
                label: Text(canResume
                    ? 'Resume ${formatTicks(item.positionTicks)}'
                    : 'Play'),
              ),
              if (canResume)
                OutlinedButton(
                  onPressed: () => playItem(context, item, fromStart: true),
                  child: const Text('Start over'),
                ),
              if (item.type == 'Movie' || item.type == 'Episode')
                if (!kIsWeb) DownloadButton(item: item, session: session),
              OutlinedButton.icon(
                onPressed: () => showCastSheet(
                  context,
                  session: session,
                  itemId: item.id,
                  title: item.name,
                  startTicks: canResume ? item.positionTicks : 0,
                ),
                icon: const Icon(Icons.cast),
                label: const Text('Cast'),
              ),
              WaterFramesButton(
                itemId: item.id,
                type: item.type,
                style: WaterFramesButtonStyle.labelled,
                startTicks: () => canResume ? item.positionTicks : 0,
              ),
              OutlinedButton.icon(
                onPressed: () => showSyncSheet(
                  context,
                  itemId: item.id,
                  userName: session.userName,
                  startTicks: canResume ? item.positionTicks : 0,
                ),
                icon: const Icon(Icons.groups),
                label: const Text('Watch together'),
              ),
            ],
          )
        else if (item.type == 'Series')
          WaterFramesButton(
            itemId: item.id,
            type: item.type,
            style: WaterFramesButtonStyle.labelled,
          ),
        if (item.type != 'Folder') ...[
          const SizedBox(height: 8),
          _Marks(key: ValueKey(item.id), item: item, session: session),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 640;
        final posterWidth = narrow
            ? (isEpisode ? constraints.maxWidth - 32 : (isShow ? 130.0 : 200.0))
            : (isEpisode ? 320.0 : 220.0);
        final sizedPoster = SizedBox(
          width: posterWidth.clamp(120.0, isEpisode ? 320.0 : 220.0),
          child: poster,
        );
        return SingleChildScrollView(
          padding: EdgeInsets.all(narrow ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (narrow) ...[
                Center(child: sizedPoster),
                const SizedBox(height: 20),
                info,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    poster,
                    const SizedBox(width: 24),
                    Expanded(child: info),
                  ],
                ),
              // Episodes are what people open a show for: before the cast.
              if ((isShow || isEpisode) && seriesId != null) ...[
                const SizedBox(height: 28),
                _ShowSection(
                  key: ValueKey(item.id),
                  seriesId: seriesId,
                  seasonId: item.type == 'Season' ? item.id : null,
                  current: isEpisode ? item : null,
                ),
              ],
              if (item.people.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text('Cast', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                SizedBox(
                  height: 140,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: item.people.length,
                    separatorBuilder: (context, i) => const SizedBox(width: 14),
                    itemBuilder: (context, i) =>
                        _CastCard(person: item.people[i], session: session),
                  ),
                ),
              ],
              if (const {'Movie', 'Series'}.contains(item.type))
                ItemsRow(
                  title: 'More Like This',
                  items: ref.watch(similarProvider(item.id)),
                  session: session,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// On the pages of shows a long description must not push the episodes away.
class _Overview extends StatefulWidget {
  final String text;
  final bool short;
  const _Overview(this.text, {required this.short});

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.text,
        maxLines: widget.short && !_all ? 3 : null,
        overflow: widget.short && !_all ? TextOverflow.ellipsis : null,
        style: Theme.of(context).textTheme.bodyLarge);
    if (!widget.short || widget.text.length < 140) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        text,
        TextButton(
          onPressed: () => setState(() => _all = !_all),
          child: Text(_all ? 'Show less' : 'Read more'),
        ),
      ],
    );
  }
}

class _CastCard extends StatelessWidget {
  final Person person;
  final Session session;
  const _CastCard({required this.person, required this.session});

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    return SizedBox(
      width: 92,
      child: Column(
        children: [
          ClipOval(
            child: SizedBox(
              width: 72,
              height: 72,
              child: person.hasImage
                  ? Image.network(
                      imageUrl(session, person.id, maxHeight: 200),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) =>
                          const Icon(Icons.person, size: 36),
                    )
                  : const Icon(Icons.person, size: 36),
            ),
          ),
          const SizedBox(height: 6),
          Text(person.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
          if (person.role.isNotEmpty)
            Text(person.role,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tokens.muted)),
        ],
      ),
    );
  }
}

/// A season to choose and its episodes. Opens on the season of the page, or on
/// the one with the next episode to watch.
class _ShowSection extends ConsumerStatefulWidget {
  final String seriesId;
  final String? seasonId;
  final MediaItem? current;
  const _ShowSection(
      {super.key, required this.seriesId, this.seasonId, this.current});

  @override
  ConsumerState<_ShowSection> createState() => _ShowSectionState();
}

class _ShowSectionState extends ConsumerState<_ShowSection> {
  late String? _seasonId = widget.seasonId;

  MediaItem _start(List<MediaItem> seasons) {
    final now = widget.current?.parentIndexNumber;
    for (final s in seasons) {
      if (now != null && s.indexNumber == now) return s;
    }
    final real = [for (final s in seasons) if ((s.indexNumber ?? 1) > 0) s];
    for (final s in real) {
      if (now == null && !s.played) return s;
    }
    return real.isEmpty ? seasons.first : real.first;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final seasons = ref.watch(seasonsProvider(widget.seriesId));

    return seasons.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text('Error: $e'),
      data: (list) {
        if (list.isEmpty) return const Text('No seasons found');
        // Kept, so that marking episodes as watched never changes the season.
        final selected = list.any((s) => s.id == _seasonId)
            ? _seasonId!
            : _seasonId = _start(list).id;
        final at = list.indexWhere((s) => s.id == selected);
        final eps = ref.watch(episodesProvider((widget.seriesId, selected)));
        void choose(int i) => setState(() => _seasonId = list[i].id);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Episodes', style: theme.textTheme.titleLarge),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (list.length > 1)
                      IconButton(
                        tooltip: 'Previous season',
                        onPressed: at > 0 ? () => choose(at - 1) : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                    if (list.length > 1)
                      Flexible(
                        child: DropdownButton<String>(
                          key: const Key('season-menu'),
                          value: selected,
                          borderRadius: BorderRadius.circular(8),
                          items: [
                            for (final s in list)
                              DropdownMenuItem(
                                value: s.id,
                                child: Text(s.played ? '${s.name}  ✓' : s.name,
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (id) {
                            if (id != null) setState(() => _seasonId = id);
                          },
                        ),
                      )
                    else
                      Text(list.single.name,
                          style: theme.textTheme.bodyMedium),
                    if (list.length > 1)
                      IconButton(
                        tooltip: 'Next season',
                        onPressed: at < list.length - 1
                            ? () => choose(at + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            eps.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('Error: $e'),
              data: (episodes) => Column(
                children: [
                  for (final e in episodes)
                    _EpisodeTile(
                      item: e,
                      session: session,
                      here: e.id == widget.current?.id,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EpisodeTile extends ConsumerWidget {
  final MediaItem item;
  final Session session;

  /// The page this list is on is about this episode.
  final bool here;
  const _EpisodeTile(
      {required this.item, required this.session, this.here = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final resume = ref.watch(settingsProvider).value?.resumePlayback ?? true;
    return LayoutBuilder(builder: (context, constraints) {
      final thumbWidth = constraints.maxWidth < 420 ? 112.0 : 160.0;
      return InkWell(
        onTap: () => playItem(context, item, resume: resume),
        borderRadius: BorderRadius.circular(8),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: here ? theme.colorScheme.primary.withAlpha(40) : null,
          ),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: thumbWidth,
                height: thumbWidth * 9 / 16,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        imageUrl(session, item.id, maxHeight: 250),
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.movie),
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
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${item.indexNumber ?? '-'}. ${item.name}',
                        style: theme.textTheme.titleMedium),
                    if (item.runTimeTicks > 0)
                      Text(formatRuntime(item.runTimeTicks),
                          style: theme.textTheme.bodySmall),
                    if (item.overview != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(item.overview!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall),
                      ),
                  ],
                ),
              ),
              if (item.played)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.check_circle, color: Colors.greenAccent),
                ),
              WaterFramesButton(
                itemId: item.id,
                type: item.type,
                startTicks: () => resume ? item.positionTicks : 0,
              ),
              if (!here)
                IconButton(
                  tooltip: 'Episode details',
                  onPressed: () => context.push('/item/${item.id}'),
                  icon: const Icon(Icons.info_outline),
                ),
            ],
          ),
        ),
      );
    });
  }
}
