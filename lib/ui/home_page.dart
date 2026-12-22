import 'dart:async';
import 'gamepad.dart';
import 'mobile_shell.dart';
import 'universe/universe_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import '../core/providers/seerr_providers.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'seerr_page.dart';
import 'sync_sheet.dart';
import 'downloads_page.dart';
import 'widgets.dart';

/// Plugin rows that duplicate other rows (the web client's combined row).
/// Add a section name here to hide it.
const _hiddenSections = <String>{'ContinueWatchingNextUp'};

bool _isVideoLibrary(Map<String, dynamic> l) {
  final t = (l['CollectionType'] ?? '') as String;
  return t == 'movies' || t == 'tvshows';
}

enum _HomeMenuAction { settings, universe, refresh, logout }

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with SingleTickerProviderStateMixin {
  static const _headerHeight = 52.0;
  bool _headerVisible = true;
  late final TabController _tabController = TabController(
      length: 3, vsync: this, initialIndex: homeTab.value);

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
    homeTab.addListener(_onHomeTab);
    _tabController.addListener(() {
      if (!mounted) return;
      homeTab.value = _tabController.index;
      setState(() => _headerVisible = true);
    });
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    homeTab.removeListener(_onHomeTab);
    _tabController.dispose();
    super.dispose();
  }

  void _onHomeTab() {
    if (_tabController.index != homeTab.value) {
      _tabController.animateTo(homeTab.value);
    }
  }

  /// Bumpers cycle Stream, Movie Orphanage and Multiverse.
  bool _onPad(PadButton b) {
    if (b != PadButton.lb && b != PadButton.rb) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final step = b == PadButton.lb ? -1 : 1;
    _tabController.animateTo((_tabController.index + step) % 3);
    return true;
  }

  /// Only the visible tab may hold focus. A tab can stay alive off screen
  /// (a focused text field does that), and the gamepad would then keep
  /// moving around inside it instead of the tab you are looking at.
  Widget _tabFocus(int index, Widget child) {
    return ListenableBuilder(
      listenable: _tabController,
      child: child,
      builder: (context, child) => ExcludeFocus(
        excluding: _tabController.index != index,
        child: child!,
      ),
    );
  }

  bool _onScroll(ScrollNotification notification) {
    // The header stays put over the Multiverse.
    if (_tabController.index == 2) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (notification.metrics.pixels <= 0) {
        if (!_headerVisible) setState(() => _headerVisible = true);
      } else if (delta > 2 && _headerVisible) {
        setState(() => _headerVisible = false);
      } else if (delta < -2 && !_headerVisible) {
        setState(() => _headerVisible = true);
      }
    } else if (notification is OverscrollNotification &&
        notification.overscroll < 0 &&
        !_headerVisible) {
      setState(() => _headerVisible = true);
    }
    return false;
  }

  void _refresh() {
    ref.invalidate(resumeProvider);
    ref.invalidate(nextUpProvider);
    ref.invalidate(latestProvider);
    ref.invalidate(librariesProvider);
    ref.invalidate(homeSectionsProvider);
    ref.invalidate(sectionItemsProvider);
    ref.invalidate(streamSearchProvider);
    ref.invalidate(seerrStatusProvider);
    ref.invalidate(seerrDiscoverProvider);
    ref.invalidate(seerrSearchProvider);
    ref.invalidate(seerrRequestsProvider);
  }

  void _logout() {
    ref.read(sessionProvider.notifier).set(null);
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) return notLoggedIn(context);
    final tokens = AppThemeTokens.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final narrow = MediaQuery.sizeOf(context).width < 640;

    final header = Material(
      color: tokens.appBar,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: _headerHeight,
          child: AppBar(
            primary: false,
            toolbarHeight: _headerHeight,
            backgroundColor: tokens.appBar,
            titleSpacing: 16,
            title: Row(
              children: [
                OrphanWordmark(size: narrow ? 17 : 20),
                SizedBox(width: narrow ? 8 : 20),
                if (MediaQuery.sizeOf(context).width >= phoneWidth)
                Flexible(
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    dividerColor: Colors.transparent,
                    labelPadding:
                        EdgeInsets.symmetric(horizontal: narrow ? 8 : 14),
                    labelStyle: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                    unselectedLabelStyle: const TextStyle(fontSize: 14),
                    tabs: [
                      Tab(
                        height: _headerHeight,
                        child: _BarTab(
                          icon: Icons.play_circle_outline,
                          label: 'Stream',
                          iconOnly: narrow,
                        ),
                      ),
                      Tab(
                        height: _headerHeight,
                        child: _BarTab(
                          icon: Icons.movie_filter_outlined,
                          label: 'Movie Orphanage',
                          iconOnly: narrow,
                        ),
                      ),
                      Tab(
                        height: _headerHeight,
                        child: _BarTab(
                          icon: Icons.hub_outlined,
                          label: 'Multiverse',
                          iconOnly: narrow,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('home-downloads'),
                tooltip: 'Downloads',
                icon: const Icon(Icons.download),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const DownloadsPage())),
              ),
              IconButton(
                key: const Key('home-group'),
                tooltip: 'Watch together',
                icon: const Icon(Icons.groups),
                onPressed: () =>
                    showSyncSheet(context, userName: session.userName),
              ),
              if (narrow)
                PopupMenuButton<_HomeMenuAction>(
                  key: const Key('home-menu'),
                  tooltip: 'Menu',
                  icon: const Icon(Icons.more_vert),
                  onSelected: (action) {
                    switch (action) {
                      case _HomeMenuAction.settings:
                        context.push('/settings');
                      case _HomeMenuAction.universe:
                        context.push('/universe');
                      case _HomeMenuAction.refresh:
                        _refresh();
                      case _HomeMenuAction.logout:
                        _logout();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _HomeMenuAction.settings,
                      child: _MenuRow(icon: Icons.settings, label: 'Settings'),
                    ),
                    const PopupMenuItem(
                      value: _HomeMenuAction.refresh,
                      child: _MenuRow(icon: Icons.refresh, label: 'Refresh'),
                    ),
                    PopupMenuItem(
                      value: _HomeMenuAction.logout,
                      child: _MenuRow(
                        icon: Icons.logout,
                        label: 'Log out (${session.userName})',
                      ),
                    ),
                  ],
                )
              else ...[
                IconButton(
                  key: const Key('home-settings'),
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings),
                  onPressed: () => context.push('/settings'),
                ),
                IconButton(
                  key: const Key('home-refresh'),
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh,
                ),
                IconButton(
                  key: const Key('home-logout'),
                  tooltip: 'Log out (${session.userName})',
                  icon: const Icon(Icons.logout),
                  onPressed: _logout,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: Stack(
        children: [
          AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(
              top: _headerVisible ? topInset + _headerHeight : topInset,
            ),
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: TabBarView(
                controller: _tabController,
                // Dragging on the map should pan it, not change tabs.
                physics: _tabController.index == 2
                    ? const NeverScrollableScrollPhysics()
                    : null,
                children: [
                  _tabFocus(0, _StreamBody(session: session)),
                  _tabFocus(1, const SeerrPage(embedded: true)),
                  _tabFocus(2, const UniversePage(embedded: true)),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_headerVisible,
              child: AnimatedSlide(
                key: const Key('home-header-slide'),
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                offset: _headerVisible ? Offset.zero : const Offset(0, -1),
                child: header,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MenuRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }
}

/// Tab content for the single header bar: icon plus label (icon only when narrow).
class _BarTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool iconOnly;
  const _BarTab({
    required this.icon,
    required this.label,
    required this.iconOnly,
  });

  @override
  Widget build(BuildContext context) {
    if (iconOnly) return Tooltip(message: label, child: Icon(icon, size: 22));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

class _StreamBody extends ConsumerStatefulWidget {
  final Session session;
  const _StreamBody({required this.session});

  @override
  ConsumerState<_StreamBody> createState() => _StreamBodyState();
}

class _StreamBodyState extends ConsumerState<_StreamBody> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final term = value.trim();
    if (term.isEmpty) {
      if (_query.isNotEmpty) setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || term == _query) return;
      setState(() => _query = term);
    });
  }

  void _submitSearch() {
    _debounce?.cancel();
    final term = _searchCtrl.text.trim();
    if (term != _query) setState(() => _query = term);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: ListenableBuilder(
            listenable: _searchCtrl,
            builder: (context, _) => TextField(
              key: const Key('stream-search-field'),
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _submitSearch(),
              decoration: InputDecoration(
                hintText: 'Search movies and shows',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear),
                        onPressed: _clearSearch,
                      ),
              ),
            ),
          ),
        ),
        Expanded(
          child: _query.isEmpty
              ? _StreamingFeed(session: widget.session)
              : _SearchResults(query: _query, session: widget.session),
        ),
      ],
    );
  }
}

class _SearchResults extends ConsumerWidget {
  final String query;
  final Session session;
  const _SearchResults({required this.query, required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(streamSearchProvider(query));
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off, size: 38, color: tokens.muted),
              const SizedBox(height: 10),
              Text(
                'Search failed',
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: tokens.heading),
              ),
              const SizedBox(height: 4),
              Text(
                '$e',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(streamSearchProvider(query)),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Text(
              'No results for “$query”',
              style: theme.textTheme.bodyMedium?.copyWith(color: tokens.muted),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                '${items.length} result${items.length == 1 ? '' : 's'} '
                'for “$query”',
                style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
              ),
            ),
            Expanded(
              child: PosterGrid(
                items: items,
                session: session,
                padding: EdgeInsets.fromLTRB(16, 4, 16, bottom + 24),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StreamingFeed extends ConsumerWidget {
  final Session session;
  const _StreamingFeed({required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libs = ref.watch(librariesProvider);
    final sections = ref.watch(homeSectionsProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom + 32),
      children: [
        libs.when(
          loading: () => const SizedBox.shrink(),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Error loading libraries: $e'),
          ),
          data: (items) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: SectionTitle('Libraries'),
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
            ],
          ),
        ),
        sections.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => _FallbackRows(session: session),
          data: (defs) {
            if (defs.isEmpty) return _FallbackRows(session: session);
            final sorted = [...defs]..sort((a, b) =>
                ((a['OrderIndex'] as num?) ?? 0)
                    .compareTo((b['OrderIndex'] as num?) ?? 0));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final d in sorted)
                  if (!_hiddenSections.contains(d['Section']))
                    _SectionRow(def: d, session: session),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One row from the Home Screen Sections plugin.
class _SectionRow extends ConsumerWidget {
  final Map<String, dynamic> def;
  final Session session;
  const _SectionRow({required this.def, required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = (def['Section'] ?? '').toString();
    final extra = (def['AdditionalData'] ?? '').toString();
    final title = (def['DisplayText'] ?? section).toString();
    return ItemsRow(
      title: title,
      items: ref.watch(sectionItemsProvider((section, extra))),
      session: session,
    );
  }
}

/// Built-in rows, used when the plugin is missing or unreachable.
class _FallbackRows extends ConsumerWidget {
  final Session session;
  const _FallbackRows({required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libs = ref.watch(librariesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ItemsRow(
            title: 'Continue Watching',
            items: ref.watch(resumeProvider),
            session: session),
        ItemsRow(
            title: 'Next Up',
            items: ref.watch(nextUpProvider),
            session: session),
        ...libs.maybeWhen(
          data: (items) => <Widget>[
            for (final l in items)
              if (_isVideoLibrary(l))
                _LatestRow(
                  libraryId: l['Id'] as String,
                  libraryName: (l['Name'] ?? '') as String,
                  session: session,
                ),
          ],
          orElse: () => const <Widget>[],
        ),
      ],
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
