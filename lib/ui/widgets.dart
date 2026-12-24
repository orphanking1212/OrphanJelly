import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'waterframes_button.dart';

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

void playItem(
  BuildContext context,
  MediaItem item, {
  bool fromStart = false,
  bool resume = true,
}) {
  final title = item.type == 'Episode'
      ? '${item.seriesName ?? ''} · ${episodeLabel(item)}'
      : item.name;
  context.push(
    '/play',
    extra: PlayArgs(
      itemId: item.id,
      title: title,
      startTicks: fromStart || !resume ? 0 : item.positionTicks,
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

/// Opens the show an episode or season belongs to, from its card.
class SeriesButton extends StatelessWidget {
  final String seriesId;
  const SeriesButton({super.key, required this.seriesId});

  // A remote would have to step over it on every card; the page of the
  // episode has the same button.
  @override
  Widget build(BuildContext context) => ExcludeFocus(
        child: IconButton(
          onPressed: () => context.push('/item/$seriesId'),
          icon: const Icon(Icons.video_library),
          iconSize: 18,
          tooltip: 'Go to series',
          style: IconButton.styleFrom(
            backgroundColor: Colors.black54,
            foregroundColor: Colors.white,
            minimumSize: const Size.square(34),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
}

class PosterCard extends StatefulWidget {
  final MediaItem item;
  final Session session;
  final double width;
  final bool landscape;
  final VoidCallback onTap;
  final bool showTitle;

  const PosterCard({
    super.key,
    required this.item,
    required this.session,
    required this.width,
    required this.onTap,
    this.landscape = false,
    this.showTitle = true,
  });

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _focused = false;

  void _onFocusChange(bool focused) {
    if (_focused == focused) return;
    setState(() => _focused = focused);
    if (focused) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final width = widget.width;
    final isEp = item.type == 'Episode';
    final h = widget.landscape ? width * 9 / 16 : width * 1.5;
    final title = isEp ? (item.seriesName ?? item.name) : item.name;
    final sub = isEp ? episodeLabel(item) : (item.year?.toString() ?? '');
    final tokens = AppThemeTokens.of(context);
    final theme = Theme.of(context);

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: _onFocusChange,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HoverOutline(
              width: width,
              height: h,
              focused: _focused,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      imageUrl(widget.session, item.id),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => Container(
                        color: theme.colorScheme.surfaceContainerHighest,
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
                    if ((isEp || item.type == 'Season') &&
                        item.seriesId != null)
                      Positioned(
                        bottom: 6,
                        right: 4,
                        child: SeriesButton(seriesId: item.seriesId!),
                      ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: WaterFramesButton(
                        itemId: item.id,
                        type: item.type,
                        style: WaterFramesButtonStyle.card,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.showTitle) ...[
            const SizedBox(height: 6),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurface)),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    theme.textTheme.bodySmall?.copyWith(color: tokens.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

class ItemsRow extends ConsumerStatefulWidget {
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
  ConsumerState<ItemsRow> createState() => _ItemsRowState();
}

class _ItemsRowState extends ConsumerState<ItemsRow> {
  final _scroll = ScrollController();
  bool _canBack = false;
  bool _canForward = false;
  bool _overflow = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncArrows);
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncArrows);
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleArrowSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncArrows();
    });
  }

  void _syncArrows() {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final overflow = p.maxScrollExtent > 1;
    final canBack = p.pixels > p.minScrollExtent + 1;
    final canForward = p.pixels < p.maxScrollExtent - 1;
    if (overflow == _overflow &&
        canBack == _canBack &&
        canForward == _canForward) {
      return;
    }
    setState(() {
      _overflow = overflow;
      _canBack = canBack;
      _canForward = canForward;
    });
  }

  void _seek(int direction) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final step =
        p.viewportDimension * 0.8 < 280 ? 280.0 : p.viewportDimension * 0.8;
    final target = (p.pixels + step * direction)
        .clamp(p.minScrollExtent, p.maxScrollExtent)
        .toDouble();
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Widget _arrow({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        key: key,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 21,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.items.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('${widget.title}: failed to load ($e)'),
      ),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        _scheduleArrowSync();
        final layout = ref.watch(activeLayoutProvider);
        final scale = layout.posterScale;
        // Text grows with the system font size, so leave room for it.
        final titles = layout.showTitles
            ? 8 + MediaQuery.textScalerOf(context).scale(44)
            : 8.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                  16, const [0.0, 8.0, 24.0][layout.rowSpacing], 8, 0),
              child: Row(
                children: [
                  Expanded(child: SectionTitle(widget.title)),
                  if (_overflow) ...[
                    _arrow(
                      key: Key('row-back-${widget.title}'),
                      icon: Icons.chevron_left,
                      tooltip: 'Scroll ${widget.title} back',
                      onPressed: _canBack ? () => _seek(-1) : null,
                    ),
                    _arrow(
                      key: Key('row-forward-${widget.title}'),
                      icon: Icons.chevron_right,
                      tooltip: 'Scroll ${widget.title} forward',
                      onPressed: _canForward ? () => _seek(1) : null,
                    ),
                  ] else
                    const SizedBox(height: 36),
                ],
              ),
            ),
            SizedBox(
              height: 210 * scale + titles,
              child: ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: list.length,
                separatorBuilder: (context, i) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final it = list[i];
                  final land = it.type == 'Episode';
                  return PosterCard(
                    item: it,
                    session: widget.session,
                    width: (land ? 240 : 140) * scale,
                    showTitle: layout.showTitles,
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

/// Responsive poster grid shared by library browsing and native search.
class PosterGrid extends ConsumerWidget {
  final List<MediaItem> items;
  final Session session;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;

  const PosterGrid({
    super.key,
    required this.items,
    required this.session,
    this.controller,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale =
        ref.watch(activeLayoutProvider.select((l) => l.posterScale));
    return GridView.builder(
      controller: controller,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: padding,
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180 * scale,
        childAspectRatio: 0.52,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return LayoutBuilder(
          builder: (context, cons) => Align(
            alignment: Alignment.topLeft,
            child: PosterCard(
              item: item,
              session: session,
              width: cons.maxWidth,
              onTap: () => openItem(context, item),
            ),
          ),
        );
      },
    );
  }
}
