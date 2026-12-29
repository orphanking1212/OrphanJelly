import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/foundation.dart' show listEquals;
import 'gamepad.dart';
import 'mobile_shell.dart';
import 'universe/universe_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/kids.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import '../core/providers/seerr_providers.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_widgets.dart';
import 'seerr_page.dart';
import 'sync_sheet.dart';
import 'downloads_page.dart';
import 'kids_pin.dart';
import 'layout_page.dart';
import 'who_page.dart';
import 'stay_open.dart';
import 'widgets.dart';
import 'remote_text_fields.dart';

/// Plugin rows that duplicate other rows (the web client's combined row).
/// Add a section name here to hide it.
const _hiddenSections = <String>{'ContinueWatchingNextUp'};

bool _isVideoLibrary(Map<String, dynamic> l) {
  final t = (l['CollectionType'] ?? '') as String;
  return t == 'movies' || t == 'tvshows';
}

enum _HomeMenuAction { settings, layout, universe, refresh, logout }

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with TickerProviderStateMixin {
  static const _headerHeight = 52.0;
  bool _headerVisible = true;
  late List<String> _tabs = ref.read(visibleTabsProvider);
  late TabController _tabController = _newTabs(homeTab.value);

  TabController _newTabs(int index) {
    final c = TabController(
        length: _tabs.length,
        vsync: this,
        initialIndex: index.clamp(0, _tabs.length - 1).toInt());
    c.addListener(_onTabChanged);
    return c;
  }

  void _onTabChanged() {
    if (!mounted) return;
    homeTab.value = _tabController.index;
    setState(() => _headerVisible = true);
  }

  /// Tabs were moved, hidden or shown: stay on the same one if it is left.
  void _useTabs(List<String> tabs) {
    if (listEquals(tabs, _tabs)) return;
    final at = tabs.indexOf(_tabs[_tabController.index]);
    final old = _tabController;
    setState(() {
      _tabs = tabs;
      _tabController = _newTabs(at < 0 ? 0 : at);
    });
    homeTab.value = _tabController.index;
    homeTabs.value = tabs;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  bool get _onMap => _tabs[_tabController.index] == 'multiverse';

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
    homeTab.value = _tabController.index;
    homeTabs.value = _tabs;
    homeTab.addListener(_onHomeTab);
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    homeTab.removeListener(_onHomeTab);
    _tabController.dispose();
    super.dispose();
  }

  void _onHomeTab() {
    if (_tabController.index != homeTab.value &&
        homeTab.value < _tabs.length) {
      _tabController.animateTo(homeTab.value);
    }
  }

  /// Bumpers cycle Stream, Movie Orphanage and Multiverse.
  bool _onPad(PadButton b) {
    if (b != PadButton.lb && b != PadButton.rb) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final step = b == PadButton.lb ? -1 : 1;
    _tabController.animateTo((_tabController.index + step) % _tabs.length);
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
    if (_onMap) return false;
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
    ref.invalidate(favoritesProvider);
    ref.invalidate(latestProvider);
    ref.invalidate(librariesProvider);
    ref.invalidate(homeSectionsProvider);
    ref.invalidate(sectionItemsProvider);
    ref.invalidate(streamSearchProvider);
    ref.invalidate(titlesProvider);
    ref.invalidate(recommendationsProvider);
    ref.invalidate(kidsTitlesProvider);
    ref.invalidate(seerrStatusProvider);
    ref.invalidate(seerrDiscoverProvider);
    ref.invalidate(seerrSearchProvider);
    ref.invalidate(seerrRequestsProvider);
  }

  Future<void> _logout() async {
    if (Kids.on && !await askPin(context, ref)) return;
    if (!mounted) return;
    ref.read(sessionProvider.notifier).set(null);
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) return notLoggedIn(context);
    ref.listen(visibleTabsProvider, (_, tabs) => _useTabs(tabs));
    final kids = ref.watch(kidsRulesProvider);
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
                // Shrinks on narrow phones; next to the tabs it keeps its size,
                // unless a long server name would push them off the screen.
                if (MediaQuery.sizeOf(context).width >= phoneWidth)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.3),
                    child: const OrphanWordmark(size: 20),
                  )
                else
                  const Flexible(child: OrphanWordmark(size: 17)),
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
                      for (final t in _tabs)
                        Tab(
                          height: _headerHeight,
                          child: _BarTab(
                            icon: homeTabInfo[t]!.$1,
                            // Short names where four long ones do not fit.
                            label: MediaQuery.sizeOf(context).width < 900
                                ? homeTabInfo[t]!.$2
                                : homeTabInfo[t]!.$3,
                            iconOnly: narrow,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (!kIsWeb) IconButton(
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
              IconButton(
                key: const Key('home-profile'),
                tooltip: 'Switch profile',
                icon: const ProfileMark(),
                onPressed: () => context.push('/who'),
              ),
              PopupMenuButton<_HomeMenuAction>(
                key: const Key('home-menu'),
                tooltip: 'Menu',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) {
                  switch (action) {
                    case _HomeMenuAction.settings:
                      context.push('/settings');
                    case _HomeMenuAction.layout:
                      openLayoutPage(context);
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
                    if (!kids.$1) const PopupMenuItem(
                      value: _HomeMenuAction.layout,
                      child: _MenuRow(
                          icon: Icons.dashboard_customize_outlined,
                          label: 'Customize layout'),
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
              ),
            ],
          ),
        ),
      ),
    );

    return StayOpen(
      onBack: () {
        if (_tabController.index == 0) return false;
        _tabController.animateTo(0);
        return true;
      },
      child: Scaffold(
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
                physics: _onMap
                    ? const NeverScrollableScrollPhysics()
                    : null,
                children: [
                  for (final (i, t) in _tabs.indexed)
                    KeyedSubtree(
                      // Kids mode starts every tab afresh.
                      key: ValueKey((t, kids)),
                      child: _tabFocus(
                        i,
                        switch (t) {
                          'orphanage' => const SeerrPage(embedded: true),
                          'multiverse' => const UniversePage(embedded: true),
                          'kids' => _KidsBody(session: session),
                          _ => _StreamBody(session: session),
                        },
                      ),
                    ),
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
          const Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: LayoutTrialBar(),
          ),
        ],
      ),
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
    ref.read(titlesProvider); // ready by the time typing stops
    final term = value.trim();
    if (term.isEmpty) {
      if (_query.isNotEmpty) setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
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
            builder: (context, _) => RemoteSearchGate(builder: (focus) => TextField(focusNode: focus,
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
            )),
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

/// The rows the home screen can show right now, by id and name, in the
/// server's own order. The layout decides which are shown and where.
final homeRowsProvider = Provider.autoDispose<List<(String, String)>>((ref) {
  final libs = ref.watch(librariesProvider).value ?? const [];
  final sections = ref.watch(homeSectionsProvider).value ?? const [];
  final sorted = [...sections]..sort((a, b) =>
      ((a['OrderIndex'] as num?) ?? 0)
          .compareTo((b['OrderIndex'] as num?) ?? 0));
  return [
    ('libraries', 'Libraries'),
    if (sorted.isEmpty) ...[
      ('resume', 'Continue Watching'),
      ('nextup', 'Next Up'),
      for (final l in libs)
        if (_isVideoLibrary(l)) ('latest:${l['Id']}', 'Latest in ${l['Name']}'),
    ] else
      for (final d in sorted)
        if (!_hiddenSections.contains(d['Section']))
          (
            'section:${d['Section']}|${d['AdditionalData'] ?? ''}',
            '${d['DisplayText'] ?? d['Section']}'
          ),
    ('recommended', 'Recommended for You'),
    ('because', 'Because You Watched'),
    ('favorites', 'Favorites'),
  ];
});

class _StreamingFeed extends ConsumerStatefulWidget {
  final Session session;
  const _StreamingFeed({required this.session});
  @override
  ConsumerState<_StreamingFeed> createState() => _StreamingFeedState();
}

class _StreamingFeedState extends ConsumerState<_StreamingFeed> {
  final _kept = <String, ProviderSubscription<Object?>>{};

  /// What a row has loaded stays while this page is open. Loaded again, a row
  /// that comes back into view would be empty for a moment, and the page would
  /// jump.
  T _items<T>(WidgetRef row, String id, ProviderListenable<T> from) {
    _kept[id] ??= ref.listenManual<T>(from, (_, __) {});
    return row.watch(from);
  }

  Widget _row(WidgetRef ref, String id, String title) {
    if (id == 'libraries') return const _LibrariesRow();
    final items = switch (id.split(':').first) {
      'resume' => _items(ref, id, resumeProvider),
      'nextup' => _items(ref, id, nextUpProvider),
      'favorites' => _items(ref, id, favoritesProvider),
      'recommended' =>
        _items(ref, id, recommendationsProvider).whenData((r) => r.forYou),
      'because' =>
        _items(ref, id, recommendationsProvider).whenData((r) => r.because),
      'latest' => _items(ref, id, latestProvider(id.substring(7))),
      _ => () {
          final key = id.substring(8);
          final bar = key.indexOf('|');
          return _items(ref, id, sectionItemsProvider(
              (key.substring(0, bar), key.substring(bar + 1))));
        }(),
    };
    final last = id == 'because' ? ref.watch(recommendationsProvider).value?.last ?? '' : '';
    return ItemsRow(title: '$title $last'.trim(), items: items, session: widget.session);
  }

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(activeLayoutProvider);
    final names = {for (final r in ref.watch(homeRowsProvider)) r.$1: r.$2};
    final loading = ref.watch(homeSectionsProvider).isLoading;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom + 32),
      children: [
        for (final id in layout.arrange(names.keys))
          if (!layout.hiddenRows.contains(id) &&
              // Built-in rows wait until it is clear the plugin is missing.
              (!loading || id == 'libraries'))
            KeyedSubtree(
              key: ValueKey(id),
              child: Consumer(
                  builder: (_, ref, __) => _row(ref, id, names[id]!)),
            ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

/// The Kids tab of a grown-up: what the kids' profile shows.
class _KidsBody extends ConsumerWidget {
  final Session session;
  const _KidsBody({required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(kidsTitlesProvider);
    final age = ref.watch(kidsRulesProvider).$2;
    final label = kKidsAges.firstWhere((a) => a.$1 == age, orElse: () => kKidsAges[2]).$2;
    final empty = titles.value?.isEmpty ?? false;
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
              empty
                  ? 'Nothing here yet for: $label. Change the age in Settings > Kids mode.'
                  : 'Titles for: $label. The Kids profile shows only these.',
              key: const Key('kids-note')),
        ),
        for (final (title, type) in const [('Movies', 'Movie'), ('TV Shows', 'Series')])
          ItemsRow(
            title: title,
            items: titles.whenData((l) => [for (final i in l) if (i.type == type) i]),
            session: session,
          ),
      ],
    );
  }
}

class _LibrariesRow extends ConsumerWidget {
  const _LibrariesRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(librariesProvider).when(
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
        );
  }
}
