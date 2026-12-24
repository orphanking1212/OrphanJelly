import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../gamepad.dart';

import '../../core/api/jellyfin_api.dart';
import '../../core/api/media_api.dart';
import '../../core/api/universe_api.dart';
import '../../core/kids.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/universe/universe_engine.dart';
import '../../core/universe/universe_models.dart';
import '../../core/universe/universe_rules.dart';
import 'universe_canvas.dart';
import 'universe_map_controller.dart';
import 'universe_painter.dart';
import 'universe_sprites.dart';
import '../remote_text_fields.dart';

const Color _bg = Color(0xFF02010A);
const Color _panelBg = Color(0xB30B0718);
const Color _border = Color(0xFF2A1F4A);
const Color _text = Color(0xFFEDE9FE);
const Color _muted = Color(0xFF9A93B8);
const Color _accent = Color(0xFFF0ABFC);
const Color _gold = Color(0xFFFFB000);

String _itemTitle(UniverseItem it) {
  if (it.type == 'Episode' && it.seriesName != null) {
    final s = it.parentIndexNumber;
    final e = it.indexNumber;
    final code = (s != null && e != null) ? 'S${s}E$e · ' : '';
    return '${it.seriesName} · $code${it.name}';
  }
  return it.title;
}

class UniversePage extends ConsumerStatefulWidget {
  /// True when shown as a home tab, which has no Back button.
  final bool embedded;
  const UniversePage({super.key, this.embedded = false});

  @override
  ConsumerState<UniversePage> createState() => _UniversePageState();
}

class _UniversePageState extends ConsumerState<UniversePage>
    with SingleTickerProviderStateMixin {
  final UniverseApi _api = UniverseApi();
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  UniverseSpriteStore? _sprites;
  UniverseEngine? _engine;
  UniverseOverrides? _overrides;
  UniverseMapController? _map;
  Session? _session;

  bool _loading = true;
  String _progress = 'Loading…';
  String? _error;
  String _query = '';
  bool _edit = false;
  bool _panelOpen = true;
  bool _busy = false;
  bool _fxBusy = false;

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
    Gamepad.analog = _onSticks;
    _ticker = createTicker(_onTick)..start();
    _load();
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    Gamepad.analog = null;
    _ticker.dispose();
    _frame.dispose();
    _sprites?.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final last = _lastTick;
    _lastTick = elapsed;
    final map = _map;
    if (map == null) return;
    var dt = (elapsed - last).inMicroseconds / 1000000;
    if (dt <= 0 || dt > .05) dt = .016;
    map.tick(dt);
    _frame.value++;
  }

  Future<void> _load() async {
    final session = ref.read(sessionProvider);
    if (session == null) {
      setState(() {
        _loading = false;
        _error = 'Not logged in';
      });
      return;
    }
    try {
      final overrides = await _api.loadOverrides(session);
      final source = await _api.loadLibrary(session, onProgress: (message) {
        if (mounted) setState(() => _progress = message);
      });
      final engine = UniverseEngine(source, overrides)..compute();
      final reduceMotion =
          ref.read(settingsProvider).value?.reduceMotion ?? false;
      final sprites = UniverseSpriteStore();
      sprites.onReady = () {
        if (mounted) _frame.value++;
      };
      final map = UniverseMapController(
        engine: engine,
        sprites: sprites,
        reduceMotion: reduceMotion,
      );
      if (!mounted) {
        sprites.dispose();
        return;
      }
      setState(() {
        _session = session;
        _overrides = overrides;
        _engine = engine;
        _sprites = sprites;
        _map = map;
        _loading = false;
      });
      if (const bool.fromEnvironment('DEBUG_AUTOZOOM')) {
        Future.delayed(const Duration(seconds: 3), () {
          if (!mounted) return;
          final g = map.galaxies.first;
          final s = g.systems.firstWhere((x) => x.arc.items.isNotEmpty);
          map.selectPlanet(s, 0);
          Future.delayed(const Duration(seconds: 2), () {
            if (!mounted) return;
            map.zoomAt(map.center, 100);
            _frame.value++;
            setState(() {});
            Future.delayed(const Duration(seconds: 2), () {
              debugPrint('=====DUMPING RENDER TREE=====');
              debugDumpRenderTree();
              debugPrint('=====END DUMP=====');
            });
          });
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load your multiverse: $e';
        });
      }
    }
  }

  void _save() {
    final ov = _overrides;
    if (ov == null) return;
    unawaited(_api.saveOverridesLocal(ov));
    final session = _session;
    if (session != null) {
      unawaited(_api.saveOverridesServer(session, ov));
    }
  }

  void _recompute({bool save = true}) {
    final engine = _engine;
    final map = _map;
    if (engine == null || map == null) return;
    if (save) _save();
    engine.compute();
    map.rebuild();
    _frame.value++;
    setState(() {});
  }

  void _toast(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        width: 360,
        duration: const Duration(milliseconds: 1800),
        backgroundColor: const Color(0xF2110A24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0x66B796FF)),
        ),
      ));
  }

  // -------------------------------------------------------------------------
  // Interactions
  // -------------------------------------------------------------------------

  void _selectionChanged() {
    _frame.value++;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    });
  }

  void _onMapTap(HitTarget? hit) {
    final map = _map;
    if (map == null || hit == null) return;
    if (hit.kind == 'p') {
      final s = hit.system!;
      final j = hit.planet;
      if (map.selSystem == s && map.selPlanet == j) {
        _playItem(s.arc.items[j]);
      } else {
        map.selectPlanet(s, j);
        _selectionChanged();
      }
    } else if (hit.kind == 's') {
      map.selectSystem(hit.system!);
      _selectionChanged();
    } else if (hit.kind == 'g') {
      map.selectGalaxy(hit.galaxy);
      _selectionChanged();
    }
  }

  /// Y switches the pad between flying the map and using the menus.
  bool _padMenu = false;

  bool get _padOnMap =>
      !_padMenu && ModalRoute.of(context)?.isCurrent != false;

  void _onSticks(double x, double y, double zoom) {
    final map = _map;
    if (map == null || !_padOnMap) return;
    if (x != 0 || y != 0) map.panBy(Offset(-x * 16, -y * 16));
    if (zoom.abs() > .05) map.zoomAt(map.center, 1 + zoom * .05);
  }

  bool _onPad(PadButton b) {
    final map = _map;
    if (map == null || ModalRoute.of(context)?.isCurrent == false) return false;
    if (b == PadButton.y) {
      setState(() => _padMenu = !_padMenu);
      return true;
    }
    if (_padMenu) return false;
    if (b == PadButton.a) {
      _onMapTap(map.hitTest(map.center));
      return true;
    }
    if (b == PadButton.b && map.selGalaxy != null) {
      _up();
      return true;
    }
    return b == PadButton.up ||
        b == PadButton.down ||
        b == PadButton.left ||
        b == PadButton.right;
  }

  void _zoom(double factor) {
    final map = _map;
    if (map == null) return;
    map.zoomAt(map.center, factor);
  }

  void _up() {
    final map = _map;
    if (map == null) return;
    map.up();
    _selectionChanged();
  }

  void _goUniverse() {
    final map = _map;
    if (map == null) return;
    map.resetView();
    _selectionChanged();
  }

  Future<void> _openQueue(
      List<UniverseItem> items, int start, {int? startOverride}) async {
    if (!mounted) return;
    final entries = <PlayQueueEntry>[];
    var queueIndex = startOverride ?? 0;
    for (final it in items) {
      entries.add(PlayQueueEntry(
        id: it.id,
        title: _itemTitle(it),
        startTicks: 0,
      ));
    }
    if (entries.isEmpty) return;
    if (startOverride == null) {
      queueIndex = start.clamp(0, entries.length - 1);
    }
    final entry = entries[queueIndex];
    await context.push(
      '/play',
      extra: PlayArgs(
        itemId: entry.id,
        title: entry.title,
        startTicks: entry.startTicks,
        queue: entries,
        queueIndex: queueIndex,
      ),
    );
  }

  Future<void> _playItem(UniverseItem item) async {
    final session = _session;
    if (session == null || item.id.isEmpty) return;
    if (item.type == 'Series') {
      final eps = await _api.seriesEpisodes(session, item.id);
      if (!mounted) return;
      if (eps.isNotEmpty) {
        final firstUnwatched = eps.indexWhere((e) => !e.played);
        await _openQueue(eps, 0,
            startOverride: firstUnwatched > 0 ? firstUnwatched : 0);
        return;
      }
      _toast('No episodes found for ${item.name}');
      return;
    }
    if (!mounted) return;
    await context.push(
      '/play',
      extra: PlayArgs(
        itemId: item.id,
        title: _itemTitle(item),
        startTicks: 0,
      ),
    );
  }

  Future<void> _playTimeline(List<UniverseItem> items, int start) async {
    final session = _session;
    if (session == null || items.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final entries = <PlayQueueEntry>[];
      var startEntry = 0;
      for (var j = 0; j < items.length; j++) {
        final it = items[j];
        if (j == start) startEntry = entries.length;
        if (it.type == 'Series') {
          final eps = await _api.seriesEpisodes(session, it.id);
          if (eps.isNotEmpty) {
            if (j == start) {
              final firstUnwatched = eps.indexWhere((e) => !e.played);
              if (firstUnwatched > 0) startEntry = entries.length + firstUnwatched;
            }
            for (final e in eps) {
              entries.add(PlayQueueEntry(
                id: e.id,
                title: _itemTitle(e),
                startTicks: 0,
              ));
            }
            continue;
          }
        }
        if (it.id.isEmpty) continue;
        entries.add(PlayQueueEntry(
          id: it.id,
          title: _itemTitle(it),
          startTicks: 0,
        ));
      }
      if (!mounted) return;
      if (entries.isEmpty) {
        _toast('Nothing to play in this galaxy');
        return;
      }
      final index = startEntry.clamp(0, entries.length - 1);
      final entry = entries[index];
      await context.push(
        '/play',
        extra: PlayArgs(
          itemId: entry.id,
          title: entry.title,
          startTicks: entry.startTicks,
          queue: entries,
          queueIndex: index,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runStabilizer({int? from}) async {
    final map = _map;
    final engine = _engine;
    if (map == null || engine == null || _fxBusy) return;
    final galaxy = map.selGalaxy;
    if (galaxy == null) return;
    final chrono = engine.chrono(galaxy.universe);
    if (chrono.items.isEmpty) {
      _toast('Nothing to play in this galaxy');
      return;
    }
    final firstUnwatched = chrono.items.indexWhere((i) => !i.played);
    final start = (from ?? math.max(0, firstUnwatched))
        .clamp(0, chrono.items.length - 1);
    setState(() => _fxBusy = true);
    final go = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (ctx, _, __) => _StabilizerOverlay(
        galaxy: galaxy,
        chrono: chrono,
        start: start,
        reduceMotion: map.reduceMotion,
      ),
    );
    if (!mounted) return;
    setState(() => _fxBusy = false);
    if (go == true) {
      await _playTimeline(chrono.items, start);
    }
  }

  Future<void> _moveChrono(Universe universe, int from, int delta) async {
    final map = _map;
    final engine = _engine;
    if (map == null || engine == null) return;
    final offset = _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0;
    engine.moveChrono(universe, from, delta);
    _save();
    map.rebuild();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(
            offset.clamp(0.0, _scrollCtrl.position.maxScrollExtent));
      }
    });
  }

  // ---- edit actions ----

  Future<String?> _prompt(String title, {String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF120A26),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x66B796FF)),
        ),
        title: Text(title,
            style: const TextStyle(color: _text, fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: _text),
          decoration: InputDecoration(
            hintText: 'Name',
            hintStyle: const TextStyle(color: _muted),
            enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0x55B796FF))),
            focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: _accent)),
          ),
          onSubmitted: (value) => Navigator.of(ctx).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: _muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Save', style: TextStyle(color: _accent)),
          ),
        ],
      ),
    );
    // Wait out the dialog's exit transition before disposing the controller.
    Future<void>.delayed(
      const Duration(milliseconds: 400),
      ctrl.dispose,
    );
    return result;
  }

  Future<void> _renameGalaxy(Universe universe) async {
    final value = await _prompt('Rename galaxy', initial: universe.name);
    if (value == null) return;
    final ov = _overrides;
    if (ov == null) return;
    final trimmed = value.trim();
    if (trimmed.isNotEmpty && trimmed != universe.key) {
      ov.names[universe.key] = trimmed;
    } else {
      ov.names.remove(universe.key);
    }
    _recompute();
  }

  void _hideGalaxy(Universe universe) {
    _overrides?.hidden.add(universe.key);
    _recompute();
    _toast('Hid ${universe.name}');
  }

  void _unhideGalaxy(String key) {
    _overrides?.hidden.remove(key);
    _recompute();
  }

  Future<void> _moveArc(UniverseArc arc, String target) async {
    final ov = _overrides;
    if (ov == null) return;
    var destination = target;
    if (destination == '__new') {
      final name = await _prompt('Name the new galaxy');
      if (name == null || name.trim().isEmpty) return;
      destination = name.trim();
    }
    if (destination.isEmpty) return;
    ov.moves[arc.key] = destination;
    _recompute();
    _toast('Moved');
  }

  void _toggleSolo() {
    final ov = _overrides;
    if (ov == null) return;
    ov.solo = !ov.solo;
    _recompute();
  }

  Future<void> _rescan() async {
    final session = _session;
    final engine = _engine;
    final map = _map;
    if (session == null || engine == null || map == null || _busy) return;
    setState(() => _busy = true);
    try {
      final source = await _api.loadLibrary(session, onProgress: (message) {
        if (mounted) setState(() => _progress = message);
      });
      if (!mounted) return;
      engine.source = source;
      engine.compute();
      map.rebuild();
      _frame.value++;
      setState(() {});
      _toast('Library re-scanned');
    } catch (_) {
      _toast('Re-scan failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetChrono(Universe universe) {
    final engine = _engine;
    final map = _map;
    if (engine == null || map == null) return;
    engine.resetChrono(universe);
    _save();
    map.rebuild();
    setState(() {});
    _toast('Timeline reset');
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_loading) return _buildLoading();
    final map = _map;
    final engine = _engine;
    if (map == null || engine == null) return _buildError();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_textFocused()) _up();
        },
        const SingleActivator(LogicalKeyboardKey.backspace): () {
          if (!_textFocused()) _up();
        },
        const SingleActivator(LogicalKeyboardKey.keyT): () {
          if (!_textFocused()) _runStabilizer();
        },
        const SingleActivator(LogicalKeyboardKey.equal): () => _zoom(1.4),
        const SingleActivator(LogicalKeyboardKey.add): () => _zoom(1.4),
        const SingleActivator(LogicalKeyboardKey.minus): () => _zoom(1 / 1.4),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: _bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 920;
                      final mapArea = _buildMapArea(wide);
                      UniversePainter.panelInset = wide ? 360 : 0;
                      if (wide) {
                        return Row(
                          children: [
                            SizedBox(
                              width: 360,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: UniversePainter(
                                        map: _map!,
                                        repaint: _frame,
                                        backdropOnly: true,
                                      ),
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: _buildPanel(narrow: false),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(child: ClipRect(child: mapArea)),
                          ],
                        );
                      }
                      return Stack(
                        children: [
                          Positioned.fill(child: mapArea),
                          if (_panelOpen)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: constraints.maxHeight * .5,
                              child: _buildPanel(narrow: true),
                            ),
                          if (!_panelOpen)
                            Positioned(
                              right: 12,
                              bottom: 14,
                              child: _CircleButton(
                                icon: Icons.list_alt,
                                tooltip: 'Show panel',
                                onTap: () => setState(() => _panelOpen = true),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Widget _buildLoading() {
    return Scaffold(
      backgroundColor: _bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _accent,
                backgroundColor: Color(0x33B796FF),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _progress,
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            const Text(
              'MULTIVERSE',
              style: TextStyle(
                color: Color(0x66B796FF),
                fontSize: 11,
                letterSpacing: 3,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Scaffold(
      backgroundColor: _bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.public_off, color: _muted, size: 40),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error ?? 'Something went wrong',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _text, fontSize: 14),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GhostButton(
                  label: 'Back',
                  onTap: () {
                    if (context.canPop()) context.pop();
                  },
                ),
                const SizedBox(width: 8),
                _GhostButton(
                  label: 'Retry',
                  onTap: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                      _progress = 'Loading…';
                    });
                    _load();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final map = _map!;
    final g = map.selGalaxy;
    final s = map.selSystem;
    final p = map.selPlanet;
    final crumbs = <Widget>[
      _CrumbButton(label: 'Multiverse', onTap: _goUniverse),
    ];
    if (g != null) {
      crumbs.add(const _CrumbSep());
      crumbs.add(_CrumbButton(
        label: g.universe.name,
        onTap: () {
          map.selectGalaxy(g);
          _selectionChanged();
        },
        active: s == null && !map.timelineView,
      ));
    }
    if (s != null) {
      crumbs.add(const _CrumbSep());
      crumbs.add(_CrumbButton(
        label: s.arc.name,
        onTap: () {
          map.selectSystem(s);
          _selectionChanged();
        },
        active: p == null,
      ));
    }
    if (s != null && p != null) {
      crumbs.add(const _CrumbSep());
      crumbs.add(_CrumbText(label: _itemTitle(s.arc.items[p])));
    }
    if (map.timelineView) {
      crumbs.add(const _CrumbSep());
      crumbs.add(const _CrumbText(label: 'Timeline'));
    }
    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: Color(0xFF07040F),
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          if (!widget.embedded)
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back, size: 20, color: _text),
            onPressed: () => context.pop(),
          ),
          const SizedBox(width: 2),
          const Text(
            'MULTIVERSE',
            style: TextStyle(
              color: Color(0xFF9C8BC9),
              fontSize: 11,
              letterSpacing: 3,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: crumbs),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Text(
              '${map.galaxies.length} galaxies',
              style: const TextStyle(
                color: Color(0x889A93B8),
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapArea(bool wide) {
    final map = _map!;
    return LayoutBuilder(builder: (context, constraints) {
      final selectedKey = map.selPlanet != null && map.selSystem != null
          ? map.selSystem!.arc.items[map.selPlanet!].key
          : null;
      return Stack(
        children: [
          Positioned.fill(
            child: UniverseMapView(
              map: map,
              repaint: _frame,
              onTap: _onMapTap,
              onHoverChanged: () {
                if (!mounted) return;
                _frame.value++;
                setState(() {});
              },
            ),
          ),
          // Crosshair showing what A will select.
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<bool>(
                valueListenable: Gamepad.connected,
                builder: (context, on, _) => on && !_padMenu
                    ? const Center(
                        child: Icon(Icons.add, color: Colors.white70, size: 28))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
          if (map.hover != null)
            UniverseHoverTip(
              hit: map.hover,
              position: map.hoverPosition,
              maxWidth: constraints.maxWidth,
              selectedLabel: selectedKey,
            ),
          Positioned(
            left: 14,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CircleButton(
                  icon: Icons.add,
                  tooltip: 'Zoom in',
                  onTap: () => _zoom(1.5),
                ),
                const SizedBox(height: 6),
                _CircleButton(
                  icon: Icons.remove,
                  tooltip: 'Zoom out',
                  onTap: () => _zoom(1 / 1.5),
                ),
                const SizedBox(height: 6),
                _CircleButton(
                  icon: Icons.home_outlined,
                  tooltip: 'Whole multiverse',
                  onTap: _goUniverse,
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: Center(child: _buildDock()),
          ),
          if (_busy)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xE6110A24),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0x66F0ABFC)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: _accent,
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Preparing playback…',
                      style: TextStyle(color: _text, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildDock() {
    final map = _map!;
    final g = map.selGalaxy;
    return _DockButton(
      enabled: g != null && !_fxBusy,
      title: 'Timeline Stabilizer',
      subtitle: g == null
          ? 'No universe detected'
          : '${g.universe.name}${g.universe.count > 0 ? ' · ${g.universe.count} titles' : ''}',
      onTap: g == null ? null : () => _runStabilizer(),
    );
  }

  // -------------------------------------------------------------------------
  // Panel
  // -------------------------------------------------------------------------

  Widget _buildPanel({required bool narrow}) {
    final map = _map!;
    final g = map.selGalaxy;
    final s = map.selSystem;
    final p = map.selPlanet;
    final header = <Widget>[];
    final rows = <Widget>[];

    if (g == null) {
      final visible = map.galaxies.where((node) {
        if (_query.isEmpty) return true;
        return node.universe.hay.contains(_query);
      }).toList();
      final total = map.galaxies.fold<int>(0, (n, node) => n + node.universe.count);
      final watched = map.galaxies.fold<double>(
          0, (n, node) => n + node.universe.prog * node.universe.count);
      final percent = total == 0 ? 0 : (watched / total * 100).round();
      header.add(Row(
        children: [
          const Expanded(child: _PanelTitle('Multiverse')),
          if (!Kids.on) _SmallButton(
            label: _edit ? 'Done' : 'Edit',
            onTap: () => setState(() => _edit = !_edit),
          ),
        ],
      ));
      header.add(const SizedBox(height: 4));
      header.add(Text(
        '${map.galaxies.length} galaxies · $total titles · $percent% watched',
        style: const TextStyle(color: _muted, fontSize: 12),
      ));
      if (_edit) {
        header.add(const SizedBox(height: 6));
        header.add(const Text(
          'Rename or hide galaxies here. Open a galaxy to move its systems between galaxies.',
          style: TextStyle(color: Color(0xFF8E86AC), fontSize: 11.5, height: 1.35),
        ));
      }
      header.add(const SizedBox(height: 10));
      header.add(_SearchField(
        controller: _searchCtrl,
        onChanged: (value) {
          setState(() => _query = value.trim().toLowerCase());
        },
      ));
      header.add(const SizedBox(height: 8));

      if (visible.isEmpty) {
        rows.add(const Padding(
          padding: EdgeInsets.all(20),
          child: Text('No galaxies match.',
              style: TextStyle(color: _muted, fontSize: 13)),
        ));
      } else {
        for (final node in visible) {
          rows.add(_galaxyRow(node));
        }
      }

      if (_edit) {
        final hidden = _engine!.model.where((u) => u.hidden).toList();
        if (hidden.isNotEmpty) {
          rows.add(const _SubHeading('HIDDEN'));
          for (final u in hidden) {
            rows.add(_RowShell(
              child: Row(
                children: [
                  Expanded(
                    child: Text(u.name,
                        style: const TextStyle(color: _text, fontSize: 13)),
                  ),
                  _TinyButton(label: 'Show', onTap: () => _unhideGalaxy(u.key)),
                ],
              ),
            ));
          }
        }
        rows.add(const _SubHeading('LIBRARY'));
        rows.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: _GhostButton(
                  label:
                      'Stand-alone titles: ${_overrides?.solo ?? true ? 'On' : 'Off'}',
                  onTap: _toggleSolo,
                ),
              ),
              const SizedBox(width: 8),
              _GhostButton(label: 'Re-scan', onTap: _rescan),
            ],
          ),
        ));
        rows.add(const Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Text(
            'Stand-alone titles are everything that isn\'t in a franchise, grouped by genre and decade.',
            style: TextStyle(color: Color(0xFF8E86AC), fontSize: 11.5, height: 1.35),
          ),
        ));
      }
    } else if (map.timelineView) {
      final chrono = _engine!.chrono(g.universe);
      final items = chrono.items;
      final n = items.length;
      final firstUnwatched = items.indexWhere((i) => !i.played);
      final nextIndex = firstUnwatched < 0 ? 0 : firstUnwatched;
      final loose = chrono.loose.length;
      header.add(const _PanelTitle('Timeline'));
      header.add(const SizedBox(height: 4));
      header.add(Text(
        '${g.universe.name} · $n titles · ${chrono.source}',
        style: const TextStyle(color: _muted, fontSize: 12),
      ));
      header.add(const SizedBox(height: 10));
      header.add(_StabButton(
        label: nextIndex > 0
            ? 'Stabilize · resume #${nextIndex + 1}'
            : 'Stabilize · from #1',
        onTap: () => _runStabilizer(),
      ));
      if (!chrono.known || loose > 0) {
        final note = !chrono.known
            ? 'No built-in timeline for this galaxy, so this starts in release order. Reorder with ▲▼, or make a playlist named "${g.universe.name} | Chronological".'
            : '$loose title${loose > 1 ? "s aren't" : " isn't"} in the ${chrono.table ? "built-in timeline" : "playlist"}, so ${loose > 1 ? "they sit" : "it sits"} at the end by release date. Use ▲▼ to place ${loose > 1 ? "them" : "it"}.';
        header.add(const SizedBox(height: 8));
        header.add(Text(
          note,
          style: const TextStyle(color: Color(0xFF9C8BC9), fontSize: 11.5, height: 1.35),
        ));
      }
      header.add(const SizedBox(height: 8));

      for (var j = 0; j < n; j++) {
        rows.add(_timelineRow(g, chrono, j, nextIndex));
      }
      if (chrono.custom) {
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: _GhostButton(
            label: 'Reset to ${chrono.base}',
            onTap: () => _resetChrono(g.universe),
          ),
        ));
      }
    } else if (s == null) {
      final u = g.universe;
      final arcs = g.systems;
      final items = u.arcs.where((a) => a.src == 'all').isNotEmpty
          ? u.arcs.firstWhere((a) => a.src == 'all').items
          : (u.arcs.isNotEmpty ? u.arcs.first.items : <UniverseItem>[]);
      final next = items.where((i) => !i.played).firstOrNull ??
          (items.isNotEmpty ? items.first : null);
      header.add(Row(
        children: [
          Expanded(child: _PanelTitle(u.name)),
          if (!Kids.on) _SmallButton(
            label: _edit ? 'Done' : 'Edit',
            onTap: () => setState(() => _edit = !_edit),
          ),
        ],
      ));
      header.add(const SizedBox(height: 4));
      header.add(Text(
        '${arcs.length} systems · ${u.count} titles · ${(u.prog * 100).round()}% watched',
        style: const TextStyle(color: _muted, fontSize: 12),
      ));
      header.add(const SizedBox(height: 10));
      if (_edit) {
        header.add(Row(
          children: [
            Expanded(
              child: _GhostButton(
                label: 'Rename galaxy',
                onTap: () => _renameGalaxy(u),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GhostButton(
                label: 'Hide galaxy',
                onTap: () => _hideGalaxy(u),
              ),
            ),
          ],
        ));
        header.add(const SizedBox(height: 8));
        header.add(const Text(
          "Use a system's menu to move it into another galaxy.",
          style: TextStyle(color: Color(0xFF8E86AC), fontSize: 11.5, height: 1.35),
        ));
      } else {
        header.add(Row(
          children: [
            Expanded(
              child: _StabButton(
                label: 'Timeline Stabilizer',
                onTap: () => _runStabilizer(),
              ),
            ),
            const SizedBox(width: 8),
            _GhostButton(
              label: 'Order',
              onTap: () {
                map.openTimeline();
                _selectionChanged();
              },
            ),
          ],
        ));
        if (next != null) {
          header.add(const SizedBox(height: 8));
          header.add(_PrimaryButton(
            label:
                '▶ ${u.prog > 0 ? 'Continue' : 'Start'}: ${_itemTitle(next)}',
            onTap: () => _playItem(next),
          ));
        }
      }
      header.add(const SizedBox(height: 8));

      for (final node in arcs) {
        rows.add(_systemRow(g, node));
      }
    } else {
      final arc = s.arc;
      final items = arc.items;
      final watched = items.where((i) => i.played).length;
      final firstUnwatched = items.indexWhere((i) => !i.played);
      final next =
          items.isNotEmpty ? items[firstUnwatched >= 0 ? firstUnwatched : 0] : null;
      header.add(_PanelTitle(arc.name));
      header.add(const SizedBox(height: 4));
      header.add(Text(
        '${g.universe.name} · ${items.length} planets · $watched/${items.length} watched',
        style: const TextStyle(color: _muted, fontSize: 12),
      ));
      header.add(const SizedBox(height: 10));
      if (p != null && p < items.length) {
        header.add(_planetCard(items[p]));
      } else if (next != null) {
        header.add(_PrimaryButton(
          label:
              '▶ ${watched > 0 ? 'Continue' : 'Start'}: ${_itemTitle(next)}',
          onTap: () => _playItem(next),
        ));
      }
      header.add(const SizedBox(height: 8));

      for (var j = 0; j < items.length; j++) {
        rows.add(_planetRow(s, j, p == j));
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: _panelBg,
        borderRadius: narrow
            ? const BorderRadius.vertical(top: Radius.circular(18))
            : BorderRadius.zero,
        border: Border(
          right: narrow ? BorderSide.none : const BorderSide(color: _border),
          top: narrow ? const BorderSide(color: _border) : BorderSide.none,
        ),
      ),
      child: Column(
        children: [
          if (narrow)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 12, right: 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0x55B796FF),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Hide panel',
                    icon: const Icon(Icons.keyboard_arrow_down,
                        color: _muted, size: 20),
                    onPressed: () => setState(() => _panelOpen = false),
                  ),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, narrow ? 0 : 16, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: header,
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.only(bottom: 16),
              children: rows,
            ),
          ),
        ],
      ),
    );
  }

  Widget _galaxyRow(GalaxyNode node) {
    final u = node.universe;
    final dot = Container(
      width: 9,
      height: 9,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: Color(node.colors.primary),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Color(node.colors.accent).withValues(alpha: .5), blurRadius: 6),
        ],
      ),
    );
    if (_edit) {
      return _RowShell(
        child: Row(
          children: [
            dot,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(u.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _text, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('${u.arcs.length} systems · ${u.count} titles',
                      style: const TextStyle(color: _muted, fontSize: 11)),
                ],
              ),
            ),
            _TinyButton(label: 'Rename', onTap: () => _renameGalaxy(u)),
            const SizedBox(width: 4),
            _TinyButton(label: 'Hide', onTap: () => _hideGalaxy(u)),
          ],
        ),
      );
    }
    return _RowShell(
      onTap: () {
        _map!.selectGalaxy(node);
        _selectionChanged();
      },
      child: Row(
        children: [
          dot,
          Expanded(
            child: Text(u.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _text, fontSize: 13)),
          ),
          Text('${node.systems.length} · ${u.count}',
              style: const TextStyle(color: _muted, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _systemRow(GalaxyNode g, SystemNode node) {
    final arc = node.arc;
    final watched = arc.items.where((i) => i.played).length;
    final total = arc.items.length;
    if (_edit) {
      final targets = _map!
          .galaxies
          .where((o) => o.universe.key != g.universe.key)
          .toList();
      return _RowShell(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(arc.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _text, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('$total titles',
                      style: const TextStyle(color: _muted, fontSize: 11)),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Move ${arc.name} to another galaxy',
              color: const Color(0xFF150C2C),
              onSelected: (value) => _moveArc(arc, value),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: '',
                  enabled: false,
                  child: Text('Move to…',
                      style: TextStyle(color: _muted, fontSize: 12)),
                ),
                ...targets.map((o) => PopupMenuItem(
                      value: o.universe.key,
                      child: Text(o.universe.name,
                          style: const TextStyle(color: _text, fontSize: 13)),
                    )),
                const PopupMenuItem(
                  value: '__new',
                  child: Text('New galaxy…',
                      style: TextStyle(color: _accent, fontSize: 13)),
                ),
              ],
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x55B796FF)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Move', style: TextStyle(color: _muted, fontSize: 11)),
                    Icon(Icons.arrow_drop_down, color: _muted, size: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _RowShell(
      onTap: () {
        _map!.selectSystem(node);
        _selectionChanged();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(arc.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _text, fontSize: 13)),
              ),
              Text('$watched/$total',
                  style: const TextStyle(color: _muted, fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 6),
          _ProgressBar(value: total == 0 ? 0 : watched / total),
        ],
      ),
    );
  }

  Widget _timelineRow(
      GalaxyNode g, ChronoResult chrono, int j, int nextIndex) {
    final item = chrono.items[j];
    final isNext = j == nextIndex;
    return _RowShell(
      active: isNext,
      onTap: () {
        final sys = g.systems
            .where((s) => s.arc.items.any((i) => i.key == item.key))
            .firstOrNull;
        if (sys != null) {
          _map!.selectSystem(sys);
          _selectionChanged();
        }
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 24,
            child: Text('${j + 1}',
                style: TextStyle(
                  color: isNext ? _accent : _muted,
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: isNext ? FontWeight.w700 : FontWeight.w400,
                )),
          ),
          _Poster(session: _session, item: item, width: 30, height: 44),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_itemTitle(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _text,
                      fontSize: 12.5,
                      fontWeight: isNext ? FontWeight.w700 : FontWeight.w400,
                    )),
                const SizedBox(height: 2),
                Text(
                  [
                    if (item.releaseYear > 0) '${item.releaseYear}',
                    if (item.type == 'Series') 'series',
                    if (item.played) 'watched',
                    if (chrono.loose.contains(item.key)) 'placed by date',
                  ].join(' · '),
                  style: const TextStyle(color: _muted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TinyIconButton(
                icon: Icons.keyboard_arrow_up,
                tooltip: 'Move earlier',
                enabled: j > 0,
                onTap: () => _moveChrono(g.universe, j, -1),
              ),
              _TinyIconButton(
                icon: Icons.keyboard_arrow_down,
                tooltip: 'Move later',
                enabled: j < chrono.items.length - 1,
                onTap: () => _moveChrono(g.universe, j, 1),
              ),
            ],
          ),
          const SizedBox(width: 4),
          _PlayDotButton(
            tooltip: 'Play the timeline from ${_itemTitle(item)}',
            onTap: () => _runStabilizer(from: j),
          ),
        ],
      ),
    );
  }

  Widget _planetRow(SystemNode s, int j, bool selected) {
    final item = s.arc.items[j];
    return _RowShell(
      active: selected,
      onTap: () {
        _map!.selectPlanet(s, j);
        _selectionChanged();
      },
      child: Row(
        children: [
          _Poster(session: _session, item: item, width: 30, height: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_itemTitle(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _text, fontSize: 13)),
                const SizedBox(height: 2),
                Text(
                  '${item.releaseYear > 0 ? '${item.releaseYear}' : ''}${item.played ? '${item.releaseYear > 0 ? ' · ' : ''}watched' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _PlayDotButton(
            tooltip: 'Play ${_itemTitle(item)}',
            onTap: () => _playItem(item),
          ),
        ],
      ),
    );
  }

  Widget _planetCard(UniverseItem item) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF130B28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x44B796FF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Poster(session: _session, item: item, width: 58, height: 86),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_itemTitle(item),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: _text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  '${item.releaseYear > 0 ? '${item.releaseYear}' : ''}${item.played ? ' · watched' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _PrimaryButton(
                      label: '▶ Play',
                      compact: true,
                      onTap: () => _playItem(item),
                    ),
                    const SizedBox(width: 6),
                    _GhostButton(
                      label: 'Details',
                      compact: true,
                      onTap: () => context.push('/item/${item.id}'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stabilizer overlay
// ---------------------------------------------------------------------------

class _StabilizerOverlay extends StatefulWidget {
  final GalaxyNode galaxy;
  final ChronoResult chrono;
  final int start;
  final bool reduceMotion;
  const _StabilizerOverlay({
    required this.galaxy,
    required this.chrono,
    required this.start,
    required this.reduceMotion,
  });

  @override
  State<_StabilizerOverlay> createState() => _StabilizerOverlayState();
}

class _StabilizerOverlayState extends State<_StabilizerOverlay>
    with SingleTickerProviderStateMixin {
  static const double _end = 3.5;
  static const double _lock = 2.3;
  late final AnimationController _controller;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish(true);
    });
    if (widget.reduceMotion) {
      _controller.value = (_lock + .3) / _end;
    }
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _seconds => _controller.value * _end;

  void _finish(bool go) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(go);
  }

  void _skip() {
    if (_done) return;
    final t = _seconds;
    if (t < _lock) {
      _controller.value = _lock / _end;
      _controller.forward();
    } else {
      _finish(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.chrono.items;
    final t = _seconds;
    final phase = t < 1.15 ? 0 : (t < _lock ? 1 : 2);
    final status = [
      'Detecting branches · ${math.min(sub.length, 48)} variants',
      'Realigning chronology…',
      'Timeline stabilized',
    ][phase];
    final detail = phase < 2
        ? '${widget.galaxy.universe.name} · ${widget.chrono.source}'
        : 'Starting at #${widget.start + 1} · ${sub[widget.start].title}\n${sub.length} titles queued in in-universe order';

    return Material(
      color: Colors.transparent,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _finish(false);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.space) {
            _skip();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final tt = widget.reduceMotion ? 0.0 : _seconds;
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _StabilizerPainter(
                        galaxy: widget.galaxy,
                        chrono: widget.chrono,
                        start: widget.start,
                        t: _seconds,
                        tt: tt,
                        reduceMotion: widget.reduceMotion,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    right: 14,
                    child: Material(
                      color: const Color(0x33FFB000),
                      shape: const CircleBorder(
                        side: BorderSide(color: Color(0x88FFD98A)),
                      ),
                      child: IconButton(
                        tooltip: 'Cancel',
                        icon: const Icon(Icons.close,
                            color: Color(0xFFFFE2AE), size: 20),
                        onPressed: () => _finish(false),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Spacer(flex: 3),
                          Text(
                            status,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFFFD98A),
                              fontSize: 12,
                              letterSpacing: 3,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                              shadows: [
                                Shadow(color: Color(0xFFFFB000), blurRadius: 14),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              detail,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFE9D9B0),
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ),
                          const Spacer(flex: 2),
                          const Text(
                            'Tap to skip · Esc to cancel',
                            style: TextStyle(
                              color: Color(0x88FFD98A),
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 28),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StabilizerPainter extends CustomPainter {
  final GalaxyNode galaxy;
  final ChronoResult chrono;
  final int start;
  final double t;
  final double tt;
  final bool reduceMotion;

  _StabilizerPainter({
    required this.galaxy,
    required this.chrono,
    required this.start,
    required this.t,
    required this.tt,
    required this.reduceMotion,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final all = chrono.items;
    final n = math.min(all.length, 48);
    final lo = (start - n ~/ 2).clamp(0, math.max(0, all.length - n)).toInt();
    final sub = all.sublist(lo, lo + n);
    final si = (start - lo).clamp(0, n - 1).toInt();

    // Rank nodes by release date within the window.
    final ranks = List<int>.filled(n, 0);
    final dated = List<int>.generate(n, (j) => j)
      ..sort((a, b) {
        final da = sub[a].premiereDate?.millisecondsSinceEpoch ??
            (sub[a].year ?? 0) * 31500000000;
        final db = sub[b].premiereDate?.millisecondsSinceEpoch ??
            (sub[b].year ?? 0) * 31500000000;
        return da.compareTo(db);
      });
    for (var r = 0; r < n; r++) {
      ranks[dated[r]] = r;
    }

    final lock = _StabilizerOverlayState._lock;
    final e = smooth(1.15, lock, t);
    final a = smooth(0, .7, t) * (1 - e);
    final lk = t >= lock ? (1 - (t - lock) / .55).clamp(0.0, 1.0) : 0.0;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..color = reduceMotion
            ? const Color(0xFF0C0600)
            : const Color(0xB30C0600),
    );

    final y0 = h * .54;
    final mx = math.max(28.0, w * .08);
    double xOf(int k) => n > 1 ? mx + (w - 2 * mx) * k / (n - 1) : w / 2;
    final gap = (w - 2 * mx) / math.max(1, n - 1);
    final nr = (gap * .3).clamp(3.0, 9.0);
    final rr = math.min(w, h) * .17;
    final cxr = w / 2;

    // Branch metadata.
    final rules = branchRules[galaxy.universe.key];
    final hb = rules != null;
    final brs = sub.map((it) {
      if (rules == null) return 0;
      final normalized = norm(it.name);
      for (var i = 0; i < rules.length; i++) {
        if (rules[i].re.hasMatch(normalized)) return i + 1;
      }
      return 0;
    }).toList();
    double loBranch(int b) =>
        (b % 2 == 1 ? -1 : 1) * (.4 + .2 * ((b / 2).ceil()));

    final rand = math.Random(galaxy.hash ^ 0x5bd1);
    const palette = [
      Color(0xFFFFB000),
      Color(0xFFFFCC33),
      Color(0xFFFF8C00),
      Color(0xFFFFD98A),
    ];
    final nodes = List.generate(n, (k) {
      final b = brs[k];
      final off = b > 0
          ? loBranch(b)
          : (hb ? (rand.nextDouble() - .5) * .3 : (rand.nextDouble() - .5) * 2);
      return _FxNode(
        off: off,
        f1: .004 + rand.nextDouble() * .01,
        f2: .01 + rand.nextDouble() * .02,
        s1: .8 + rand.nextDouble() * 2,
        s2: 1 + rand.nextDouble() * 2.5,
        p1: rand.nextDouble() * 6.3,
        p2: rand.nextDouble() * 6.3,
        c: palette[rand.nextInt(palette.length)],
      );
    });

    double sy(_FxNode p, double xx) {
      final spread = smooth(0, w * .4, xx);
      return y0 +
          a *
              (p.off * h * .24 * spread +
                  (math.sin(xx * p.f1 + tt * p.s1 + p.p1) * .6 +
                          math.sin(xx * p.f2 - tt * p.s2 + p.p2) * .4) *
                      h *
                      .06 *
                      (.35 + spread));
    }

    // Rotating calibration ring.
    final scl = 1 + .6 * (1 - e) + lk * .12;
    final rot = tt * 1.1 * (1 - e * .85);
    canvas.save();
    canvas.translate(cxr, y0);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFFBBF24).withValues(alpha: (.22 + .4 * e + .3 * lk).clamp(0.0, 1.0));
    canvas.rotate(rot);
    _dashedArc(canvas, rr * scl, ringPaint, dash: rr * .5, gap: rr * .18);
    final tickPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFFBBF24).withValues(alpha: (.22 + .4 * e + .3 * lk).clamp(0.0, 1.0));
    for (var i = 0; i < 24; i++) {
      final ang = i * .2618;
      final r1 = rr * scl * 1.05;
      final r2 = rr * scl * (i % 6 != 0 ? 1.1 : 1.18);
      canvas.drawLine(
        Offset(math.cos(ang) * r1, math.sin(ang) * r1),
        Offset(math.cos(ang) * r2, math.sin(ang) * r2),
        tickPaint,
      );
    }
    canvas.rotate(-rot * 2.3);
    canvas.drawCircle(
      Offset.zero,
      rr * .7 * scl,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFB36B00),
    );
    canvas.restore();

    // Wavy branch lines.
    for (final p in nodes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = p.c.withValues(alpha: .5);
      final path = Path();
      var first = true;
      for (var xx = 0.0; xx <= w + 12; xx += 12) {
        final yy = sy(p, xx);
        if (first) {
          path.moveTo(xx, yy);
          first = false;
        } else {
          path.lineTo(xx, yy);
        }
      }
      canvas.drawPath(path, paint);
    }

    // Timeline spine.
    final spine = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, y0),
        Offset(w, y0),
        [
          const Color(0x00FBBF24),
          const Color(0xFFFBBF24),
          const Color(0xFFFBBF24),
          const Color(0x00FBBF24),
        ],
        [0, .12, .88, 1],
      )
      ..strokeWidth = 1 + 2 * e + 5 * lk;
    canvas.drawLine(Offset(0, y0), Offset(w, y0), spine);
    if (lk > 0) {
      canvas.drawCircle(
        Offset(cxr, y0),
        rr * (1 + (1 - lk) * 2.4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFF7D6).withValues(alpha: (lk * .9).clamp(0.0, 1.0)),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, y0 - 40, w, 80),
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cxr, y0),
            w * .5,
            [
              const Color(0xFFFFECAA).withValues(alpha: (lk * .5).clamp(0.0, 1.0)),
              const Color(0x00FFECAA),
            ],
          ),
      );
    }

    // Nodes hopping from release order into the stabilized line.
    final played = sub.map((it) => it.played).toList();
    for (var k = 0; k < n; k++) {
      final xr = xOf(ranks[k]);
      final xc = xOf(k);
      final xx = xr + (xc - xr) * e;
      final hop = math.sin(math.pi * e) *
          math.min(70.0, (xc - xr).abs() * .35) *
          (k % 2 == 1 ? 1 : -1);
      final yy = sy(nodes[k], xx) + hop;
      final r = nr * (k == si ? 1.4 : 1);
      final nodePaint = Paint()
        ..shader = ui.Gradient.radial(
          Offset(xx - r * .35, yy - r * .35),
          r * 1.7,
          const [
            Color(0xFFFFF2C2),
            Color(0xFFFFB000),
            Color(0xFF5A3300),
          ],
          [0, .5, 1],
        );
      canvas.drawCircle(Offset(xx, yy), r, nodePaint);
      if (played[k]) {
        canvas.drawCircle(
          Offset(xx, yy),
          r + 2.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF5DD000),
        );
      }
      if (k == si && e > .5) {
        final pu = reduceMotion ? .5 : .5 + .5 * math.sin(t * 6);
        canvas.drawCircle(
          Offset(xx, yy),
          r + 5 + pu * 5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFFF7D6).withValues(alpha: ((e - .5) * 2).clamp(0.0, 1.0)),
        );
      }
      if (gap >= 20 && e > .6) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${lo + k + 1}',
            style: TextStyle(
              color: k == si
                  ? const Color(0xFFFFF7D6)
                  : const Color(0xCCA9B4D6),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(xx - tp.width / 2, yy + r + 4));
      }
    }

    // Branch labels.
    if (hb && a > .05) {
      final seen = <int>{};
      for (final b in brs) {
        if (b == 0 || !seen.add(b)) continue;
        final tp = TextPainter(
          text: TextSpan(
            text: '⋂ ${rules[b - 1].name.toUpperCase()} (PRUNE)',
            style: TextStyle(
              color: const Color(0xFFFFB000).withValues(alpha: a.clamp(0.0, 1.0)),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(w * .5, y0 + a * loBranch(b) * h * .24 - 22));
      }
      final tp = TextPainter(
        text: TextSpan(
          text: 'SACRED TIMELINE',
          style: TextStyle(
            color: const Color(0xFFFFB000).withValues(alpha: a.clamp(0.0, 1.0)),
            fontSize: 10,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(mx, y0 - 28));
    }
  }

  void _dashedArc(Canvas canvas, double r, Paint paint,
      {required double dash, required double gap}) {
    final circ = 2 * math.pi * r;
    final count = math.max(8, (circ / (dash + gap)).round());
    for (var i = 0; i < count; i++) {
      final start = i * 2 * math.pi / count;
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        start,
        (2 * math.pi / count) * (dash / (dash + gap)),
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StabilizerPainter oldDelegate) =>
      oldDelegate.t != t;
}

class _FxNode {
  final double off;
  final double f1;
  final double f2;
  final double s1;
  final double s2;
  final double p1;
  final double p2;
  final Color c;
  const _FxNode({
    required this.off,
    required this.f1,
    required this.f2,
    required this.s1,
    required this.s2,
    required this.p1,
    required this.p2,
    required this.c,
  });
}

// ---------------------------------------------------------------------------
// Small widgets
// ---------------------------------------------------------------------------

class _PanelTitle extends StatelessWidget {
  final String text;
  const _PanelTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [Color(0xFFF0ABFC), Color(0xFFA78BFA), Color(0xFF7DD3FC)],
      ).createShader(bounds),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          height: 1.15,
        ),
      ),
    );
  }
}

class _SubHeading extends StatelessWidget {
  final String text;
  const _SubHeading(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF8E86AC),
          fontSize: 10,
          letterSpacing: 2,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _RowShell extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool active;
  const _RowShell({required this.child, this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Material(
        color: active ? const Color(0x33B796FF) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                hoverColor: const Color(0x1FB796FF),
                splashColor: const Color(0x33F0ABFC),
                child: content,
              ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final double value;
  const _ProgressBar({required this.value});
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 3,
        color: const Color(0x33B796FF),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF7DD3FC), Color(0xFFF0ABFC)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  final Session? session;
  final UniverseItem? item;
  final double width;
  final double height;
  const _Poster({
    required this.session,
    required this.item,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final s = session;
    final it = item;
    Widget placeholder() => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: const Color(0xFF1B1236),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0x33B796FF)),
          ),
          child: const Icon(Icons.movie_outlined,
              color: Color(0x889A93B8), size: 16),
        );
    if (s == null || it == null || it.id.isEmpty) return placeholder();
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        imageUrl(s, it.id, maxHeight: 160),
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder(),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _SearchField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return RemoteSearchGate(builder: (focus) => TextField(focusNode: focus,
      key: const Key('universe-search'),
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: _text, fontSize: 13),
      cursorColor: _accent,
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Search galaxies, systems, titles…',
        hintStyle: const TextStyle(color: Color(0x889A93B8), fontSize: 12.5),
        prefixIcon: const Icon(Icons.search, color: _muted, size: 18),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        filled: true,
        fillColor: const Color(0x99150C2C),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: Color(0x44B796FF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: Color(0xB3F0ABFC)),
        ),
      ),
    ));
  }
}

class _GhostButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool compact;
  const _GhostButton({required this.label, this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x1FB796FF),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: const Color(0x33B796FF),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 9,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x55B796FF)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _text,
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool compact;
  const _PrimaryButton({
    required this.label,
    this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(9),
      color: const Color(0x33F0ABFC),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        hoverColor: const Color(0x55F0ABFC),
        child: Container(
          width: compact ? null : double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: compact ? 7 : 11,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0x88F0ABFC)),
            gradient: const LinearGradient(
              colors: [Color(0x33F0ABFC), Color(0x22A78BFA)],
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: const Color(0xFFFDF4FF),
              fontSize: compact ? 11.5 : 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _StabButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _StabButton({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(9),
      color: const Color(0x33FFB000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        hoverColor: const Color(0x55FFB000),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0x88FFB000)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _StabGlyph(width: 34),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFE2AE),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  final bool enabled;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  const _DockButton({
    required this.enabled,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : .65,
      child: Material(
        color: const Color(0xF20B0718),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          hoverColor: const Color(0x33FFB000),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 340),
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x88FFB000)),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 18),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _StabGlyph(width: 46),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFFE2AE),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xCCD9B982),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: enabled ? _gold : const Color(0x55FFB000),
                    shape: BoxShape.circle,
                    boxShadow: enabled
                        ? const [BoxShadow(color: _gold, blurRadius: 8)]
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StabGlyph extends StatelessWidget {
  final double width;
  const _StabGlyph({required this.width});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * .5,
      child: CustomPaint(painter: _StabGlyphPainter()),
    );
  }
}

class _StabGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(.7, .7, w - 1.4, h - 1.4),
      Radius.circular(w * .07),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFF0C0600),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xB3FFB000),
    );
    final mid = h * .5;
    final p1 = Path()
      ..moveTo(w * .28, mid)
      ..cubicTo(w * .4, mid, w * .4, h * .2, w * .54, h * .2)
      ..lineTo(w * .9, h * .2);
    final p2 = Path()
      ..moveTo(w * .4, mid)
      ..cubicTo(w * .5, mid, w * .5, h * .8, w * .64, h * .8)
      ..lineTo(w * .9, h * .8);
    canvas.drawPath(
      p1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFFF8C00),
    );
    canvas.drawPath(
      p2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFFFCC33),
    );
    canvas.drawLine(
      Offset(w * .08, mid),
      Offset(w * .93, mid),
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFD98A),
    );
    final dot = Paint()..color = const Color(0xFFFFF2C2);
    canvas.drawCircle(Offset(w * .28, mid), w * .036, dot);
    canvas.drawCircle(Offset(w * .4, mid), w * .028,
        Paint()..color = const Color(0xFFFFB000));
    canvas.drawCircle(Offset(w * .9, mid), w * .04, dot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CrumbButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool active;
  const _CrumbButton({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            color: active ? _accent : const Color(0xFFCFC7EE),
            fontSize: 13,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _CrumbText extends StatelessWidget {
  final String label;
  const _CrumbText({required this.label});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF9C8BC9),
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _CrumbSep extends StatelessWidget {
  const _CrumbSep();
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Text('›',
          style: TextStyle(color: Color(0x889A93B8), fontSize: 15)),
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _CircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xCC0B0718),
        shape: const CircleBorder(
          side: BorderSide(color: Color(0x66B796FF)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: _text, size: 18),
          ),
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SmallButton({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x1FB796FF),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x55B796FF)),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: _text,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _TinyButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _TinyButton({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: const Color(0x44B796FF)),
        ),
        child: Text(
          label,
          style: const TextStyle(color: _muted, fontSize: 10.5),
        ),
      ),
    );
  }
}

class _TinyIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  const _TinyIconButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(
            icon,
            size: 16,
            color: enabled ? const Color(0xFFCFC7EE) : const Color(0x449A93B8),
          ),
        ),
      ),
    );
  }
}

class _PlayDotButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;
  const _PlayDotButton({required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0x22F0ABFC),
        shape: const CircleBorder(
          side: BorderSide(color: Color(0x66F0ABFC)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const SizedBox(
            width: 26,
            height: 26,
            child: Icon(Icons.play_arrow_rounded, color: _accent, size: 17),
          ),
        ),
      ),
    );
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    for (final e in this) {
      return e;
    }
    return null;
  }
}
