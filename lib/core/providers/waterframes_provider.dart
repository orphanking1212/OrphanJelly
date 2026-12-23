import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/cast_api.dart';
import '../api/waterframes_api.dart';
import 'app_providers.dart';

final waterFramesApiProvider =
    Provider<WaterFramesApi>((ref) => WaterFramesApi());

/// The Minecraft games signed in to this account right now. The Send to
/// WaterFrames buttons are there only while this is not empty.
class WaterFramesGames extends Notifier<List<CastTarget>> {
  // Few people have a game, so it is looked for less often than it is watched.
  static const _search = Duration(seconds: 60);
  static const _watch = Duration(seconds: 15);

  Timer? _timer;
  int _run = 0;
  int _eager = 0;

  @override
  List<CastTarget> build() {
    ref.watch(sessionProvider);
    _run++;
    _eager = 0;
    ref.onDispose(() {
      _run++;
      _timer?.cancel();
    });
    if (ref.read(sessionProvider) != null) {
      _timer = Timer(Duration.zero, refresh);
    }
    return const [];
  }

  /// A code was just approved: the game needs a few seconds to appear.
  void expectGame() {
    _eager = 10;
    refresh();
  }

  Future<void> refresh() async {
    final s = ref.read(sessionProvider);
    if (s == null) return;
    final run = ++_run;
    _timer?.cancel();
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != AppLifecycleState.paused && life != AppLifecycleState.hidden) {
      try {
        final found = await ref.read(waterFramesApiProvider).games(s);
        if (run != _run) return;
        if (!_same(found, state)) state = found;
      } catch (_) {
        // Unreachable for a moment: keep what was known.
      }
      if (run != _run) return;
    }
    if (state.isNotEmpty) _eager = 0;
    final next = _eager > 0
        ? const Duration(seconds: 2)
        : state.isEmpty
            ? _search
            : _watch;
    if (_eager > 0) _eager--;
    _timer = Timer(next, refresh);
  }

  static bool _same(List<CastTarget> a, List<CastTarget> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) i].every((i) =>
          a[i].sessionId == b[i].sessionId &&
          a[i].deviceName == b[i].deviceName);
}

final waterFramesGamesProvider =
    NotifierProvider<WaterFramesGames, List<CastTarget>>(WaterFramesGames.new);
