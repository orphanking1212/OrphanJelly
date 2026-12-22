import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/seerr_api.dart';
import '../core/providers/seerr_providers.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'seerr_connection_form.dart';
import 'remote_text_fields.dart';

/// Native Discover + Requests screen backed by the configured Seerr server.
/// Every colour, shape and text style comes from the app theme so server
/// branding applies automatically.
class SeerrPage extends ConsumerWidget {
  final bool embedded;
  const SeerrPage({super.key, this.embedded = false});

  static const _tabs = TabBar(
    tabs: [
      Tab(icon: Icon(Icons.explore_outlined), text: 'Discover'),
      Tab(icon: Icon(Icons.inbox_outlined), text: 'Requests'),
    ],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(seerrConfigProvider);
    final tokens = AppThemeTokens.of(context);

    if (embedded) {
      if (config == null) {
        return _NotConfigured(tokens: tokens, configured: false);
      }
      if (!config.isAuthenticated) {
        return _NotConfigured(tokens: tokens, configured: true);
      }
      return const _EmbeddedSeerr();
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const OrphanTitle(label: 'Discover & Requests'),
          actions: [
            if (config?.isAuthenticated ?? false)
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  ref.invalidate(seerrStatusProvider);
                  ref.invalidate(seerrDiscoverProvider);
                  ref.invalidate(seerrSearchProvider);
                  ref.invalidate(seerrRequestsProvider);
                },
              ),
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.push('/settings'),
            ),
            const SizedBox(width: 4),
          ],
          bottom: _tabs,
        ),
        body: config == null
            ? _NotConfigured(tokens: tokens, configured: false)
            : !config.isAuthenticated
                ? _NotConfigured(tokens: tokens, configured: true)
                : const TabBarView(
                    children: [
                      _DiscoverTab(),
                      _RequestsTab(),
                    ],
                  ),
      ),
    );
  }
}

/// Discover / Requests inside the Movie Orphanage tab. A small switcher replaces the
/// second header; both views stay alive so a search is not lost when switching.
class _EmbeddedSeerr extends StatefulWidget {
  const _EmbeddedSeerr();

  @override
  State<_EmbeddedSeerr> createState() => _EmbeddedSeerrState();
}

class _EmbeddedSeerrState extends State<_EmbeddedSeerr> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 560;
    final switcher = SegmentedButton<int>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        ButtonSegment<int>(
          value: 0,
          icon: const Icon(Icons.explore_outlined, size: 18),
          label: narrow ? null : const Text('Discover'),
          tooltip: 'Discover',
        ),
        ButtonSegment<int>(
          value: 1,
          icon: const Icon(Icons.inbox_outlined, size: 18),
          label: narrow ? null : const Text('Requests'),
          tooltip: 'Requests',
        ),
      ],
      selected: {_section},
      onSelectionChanged: (s) => setState(() => _section = s.first),
    );
    return IndexedStack(
      index: _section,
      children: [
        _DiscoverTab(leading: switcher),
        _RequestsTab(leading: switcher),
      ],
    );
  }
}

class _NotConfigured extends StatelessWidget {
  final AppThemeTokens tokens;
  final bool configured;
  const _NotConfigured({required this.tokens, required this.configured});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                configured
                    ? 'Sign in to Seerr'
                    : 'Connect your Seerr server',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.heading,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                configured
                    ? 'Your Seerr server is connected. Sign in with your '
                        'Jellyfin / Emby account or a local Seerr account to '
                        'browse Discover and manage requests. You can also add '
                        'an API key below instead.'
                    : 'Add your Overseerr, Jellyseerr or Seerr address to '
                        'browse Discover and manage requests right inside the '
                        'app. An API key is optional — after connecting you can '
                        'sign in with Jellyfin or a local account. You can also '
                        'change this later in Settings → Requests.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: tokens.bodyText,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              const SeerrConnectionForm(showOpenButton: false),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverTab extends ConsumerStatefulWidget {
  final Widget? leading;
  const _DiscoverTab({this.leading});

  @override
  ConsumerState<_DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends ConsumerState<_DiscoverTab> {
  final _searchCtrl = TextEditingController();
  SeerrDiscover _kind = SeerrDiscover.trending;
  String _query = '';
  final Set<String> _sending = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _submitSearch() {
    setState(() => _query = _searchCtrl.text.trim());
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  Future<void> _request(SeerrMedia media) async {
    final config = ref.read(seerrConfigProvider);
    if (config == null || _sending.contains(media.key)) return;
    setState(() => _sending.add(media.key));
    try {
      await ref.read(seerrApiProvider).createRequest(config, media);
      ref.invalidate(seerrRequestsProvider);
      if (_query.isNotEmpty) {
        ref.invalidate(seerrSearchProvider(_query));
      } else {
        ref.invalidate(seerrDiscoverProvider(_kind));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Requested ${media.title}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not request ${media.title}: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending.remove(media.key));
    }
  }

  void _showDetails(SeerrMedia media) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final poster = seerrImageUrl(media.posterPath);

    final posterWidget = poster == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              poster,
              width: 120,
              height: 180,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                width: 120,
                height: 180,
                color: theme.colorScheme.surfaceContainerHighest,
                child: Icon(
                  media.isTv ? Icons.tv : Icons.movie,
                  color: tokens.muted,
                ),
              ),
            ),
          );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Chip(label: Text(media.typeLabel)),
            if (media.year != null) Chip(label: Text(media.year!)),
            if (media.voteAverage != null && media.voteAverage! > 0)
              Chip(
                label: Text('★ ${media.voteAverage!.toStringAsFixed(1)}'),
              ),
            if (media.isAvailable)
              Chip(
                avatar: const Icon(
                  Icons.check_circle,
                  size: 16,
                  color: Color(0xFF22C55E),
                ),
                label: Text(media.requestStatusLabel),
              ),
          ],
        ),
        if (media.overview.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            media.overview,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: tokens.bodyText,
              height: 1.4,
            ),
          ),
        ],
      ],
    );

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final narrow = MediaQuery.sizeOf(ctx).width < 560;
        return AlertDialog(
          title: Text(media.title),
          content: SingleChildScrollView(
            child: SizedBox(
              width: narrow ? double.infinity : 520,
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (posterWidget != null) ...[
                          Center(child: posterWidget),
                          const SizedBox(height: 14),
                        ],
                        info,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (posterWidget != null) ...[
                          posterWidget,
                          const SizedBox(width: 16),
                        ],
                        Expanded(child: info),
                      ],
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (media.canRequest)
              FilledButton.icon(
                key: Key('seerr-dialog-request-${media.key}'),
                onPressed: _sending.contains(media.key)
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _request(media);
                      },
                icon: const Icon(Icons.add),
                label: const Text('Request'),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: RemoteSearchGate(builder: (focus) => TextField(focusNode: focus,
                  key: const Key('seerr-search-field'),
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _submitSearch(),
                  decoration: InputDecoration(
                    hintText: 'Search movies and TV shows',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _query.isEmpty
                        ? IconButton(
                            tooltip: 'Search',
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: _submitSearch,
                          )
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.clear),
                            onPressed: _clearSearch,
                          ),
                  ),
                )),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in SeerrDiscover.values)
                ChoiceChip(
                  label: Text(switch (option) {
                    SeerrDiscover.trending => 'Trending',
                    SeerrDiscover.movies => 'Movies',
                    SeerrDiscover.tv => 'TV Shows',
                  }),
                  selected: _query.isEmpty && _kind == option,
                  onSelected: (_) {
                    _searchCtrl.clear();
                    setState(() {
                      _kind = option;
                      _query = '';
                    });
                  },
                ),
            ],
          ),
        ),
        if (_query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Search results for “$_query”',
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.muted,
              ),
            ),
          ),
        Expanded(
          child: _MediaResults(
            async: _query.isNotEmpty
                ? ref.watch(seerrSearchProvider(_query))
                : ref.watch(seerrDiscoverProvider(_kind)),
            onRetry: _query.isNotEmpty
                ? () => ref.invalidate(seerrSearchProvider(_query))
                : () => ref.invalidate(seerrDiscoverProvider(_kind)),
            onOpen: _showDetails,
          ),
        ),
      ],
    );
  }
}

class _MediaResults extends StatelessWidget {
  final AsyncValue<List<SeerrMedia>> async;
  final VoidCallback onRetry;
  final ValueChanged<SeerrMedia> onOpen;

  const _MediaResults({
    required this.async,
    required this.onRetry,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeTokens.of(context);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorState(message: '$e', onRetry: onRetry),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Text(
              'No titles found.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.muted,
                  ),
            ),
          );
        }
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180,
            childAspectRatio: 0.52,
            crossAxisSpacing: 14,
            mainAxisSpacing: 16,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final media = items[i];
            return _MediaTile(
              media: media,
              onTap: () => onOpen(media),
            );
          },
        );
      },
    );
  }
}

class _MediaTile extends StatefulWidget {
  final SeerrMedia media;
  final VoidCallback onTap;

  const _MediaTile({
    required this.media,
    required this.onTap,
  });

  @override
  State<_MediaTile> createState() => _MediaTileState();
}

class _MediaTileState extends State<_MediaTile> {
  bool _focused = false;
  bool _hover = false;

  void _onFocus(bool focused) {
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
    final media = widget.media;
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final poster = seerrImageUrl(media.posterPath);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Material(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: InkWell(
                    key: Key('seerr-media-${media.key}'),
                    onTap: widget.onTap,
                    onFocusChange: _onFocus,
                    onHover: (h) => setState(() => _hover = h),
                    child: poster == null
                        ? Center(
                            child: Icon(
                              media.isTv ? Icons.tv : Icons.movie,
                              size: 38,
                              color: tokens.muted,
                            ),
                          )
                        : Image.network(
                            poster,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Center(
                              child: Icon(
                                media.isTv ? Icons.tv : Icons.movie,
                                size: 38,
                                color: tokens.muted,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              if (_focused || _hover)
                IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.hoverOutline, width: 3),
                    ),
                  ),
                ),
              if (!media.isAvailable && !media.canRequest)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Tooltip(
                    message: media.requestStatusLabel,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.schedule,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              if (media.isAvailable)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Tooltip(
                    message: media.requestStatusLabel,
                    child: Container(
                      key: Key('seerr-available-${media.key}'),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.check,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        InkWell(
          onTap: widget.onTap,
          // The poster is the tile's one focus stop for D-pad navigation.
          canRequestFocus: false,
          child: Text(
            media.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            media.typeLabel,
            if (media.year != null) media.year!,
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
        ),
      ],
    );
  }
}

class _RequestsTab extends ConsumerWidget {
  final Widget? leading;
  const _RequestsTab({this.leading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final async = ref.watch(seerrRequestsProvider);

    final body = async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorState(
        message: '$e',
        onRetry: () => ref.invalidate(seerrRequestsProvider),
      ),
      data: (requests) {
        if (requests.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 40,
                    color: tokens.muted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No requests yet',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: tokens.heading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Find something on Discover and send it to your Seerr server.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.muted,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: requests.length,
          separatorBuilder: (_, __) => Divider(
            height: 1,
            color: tokens.divider,
          ),
          itemBuilder: (context, i) => _RequestRow(request: requests[i]),
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (leading != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Align(alignment: Alignment.centerLeft, child: leading!),
          ),
        Expanded(child: body),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  final SeerrRequest request;
  const _RequestRow({required this.request});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final scheme = theme.colorScheme;
    final statusColor = request.isFailed
        ? scheme.error
        : request.isComplete
            ? scheme.primary
            : request.isPending
                ? (theme.brightness == Brightness.dark
                    ? const Color(0xFFFBBF24)
                    : const Color(0xFFB45309))
                : scheme.secondary;
    final date = request.createdAt == null
        ? null
        : '${request.createdAt!.year.toString().padLeft(4, '0')}-'
            '${request.createdAt!.month.toString().padLeft(2, '0')}-'
            '${request.createdAt!.day.toString().padLeft(2, '0')}';
    final subtitle = [
      'Requested by ${request.requestedBy}',
      if (date != null) date,
      if (request.seasonsLabel != null) request.seasonsLabel!,
      if (request.is4k) '4K',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              request.isTv ? Icons.tv : Icons.movie_outlined,
              size: 20,
              color: tokens.icon,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              request.statusLabel,
              key: Key('seerr-request-status-${request.id}'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 38, color: tokens.muted),
            const SizedBox(height: 10),
            Text(
              'Could not reach the Seerr server',
              style: theme.textTheme.titleMedium?.copyWith(
                color: tokens.heading,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
