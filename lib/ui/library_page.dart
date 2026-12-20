import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import 'widgets.dart';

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
        _items.length < _total) {
      _load();
    }
  }

  Future<void> _load({bool reset = false}) async {
    final s = ref.read(sessionProvider);
    if (s == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _total = 0;
      }
    });
    try {
      final page = await ref.read(mediaApiProvider).libraryItems(
            s,
            widget.libraryId,
            startIndex: _items.length,
            search: _search,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
      });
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
        title: Text(widget.libraryName),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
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
            ),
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
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        childAspectRatio: 0.52,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: _items.length,
      itemBuilder: (context, i) {
        final item = _items[i];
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
