import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import 'widgets.dart';
import '../core/theme/orphan_widgets.dart';
import 'remote_text_fields.dart';

class LibraryPage extends ConsumerStatefulWidget {
  final String libraryId;
  final String libraryName;
  const LibraryPage({
    super.key,
    required this.libraryId,
    required this.libraryName,
  });

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();
  final List<MediaItem> _items = [];
  int _total = 0;
  bool _loading = false;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.hasClients &&
        _scroll.position.pixels > _scroll.position.maxScrollExtent - 400 &&
        !_loading &&
        _at < _total) {
      _load();
    }
  }

  /// How far into the library we are, counting what kids mode hides.
  int _at = 0;

  Future<void> _load({bool reset = false}) async {
    final s = ref.read(sessionProvider);
    if (s == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _total = _at = 0;
      }
    });
    try {
      // Kids mode may leave little of a page: go on until there is enough to scroll.
      var added = 0;
      do {
        final page = await ref.read(mediaApiProvider).libraryItems(
              s,
              widget.libraryId,
              startIndex: _at,
              search: _search,
            );
        if (!mounted) return;
        added += page.items.length;
        setState(() {
          _items.addAll(page.items);
          _total = page.sent == 0 ? _at : page.total;
          _at += page.sent;
        });
      } while (added < 40 && _at < _total);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) return notLoggedIn(context);

    return Scaffold(
      appBar: AppBar(
        title: OrphanTitle(label: widget.libraryName),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: RemoteSearchGate(
                builder: (focus) => TextField(
                      focusNode: focus,
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Search this library',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: const OutlineInputBorder(),
                        suffixIcon: _search.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _search = '';
                                  _load(reset: true);
                                },
                              ),
                      ),
                      onSubmitted: (v) {
                        _search = v.trim();
                        _load(reset: true);
                      },
                    )),
          ),
        ),
      ),
      body: _body(session),
    );
  }

  Widget _body(Session session) {
    if (_error != null && _items.isEmpty) {
      return Center(child: Text('Error: $_error'));
    }
    if (_items.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return const Center(child: Text('Nothing here'));
    }
    return PosterGrid(
      items: _items,
      session: session,
      controller: _scroll,
    );
  }
}
