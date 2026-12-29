/// Keeps the player above every page, so the same video can shrink into a
/// small window while the app is browsed and grow back without restarting.
library;

import 'dart:async';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/media_api.dart';
import 'mobile_shell.dart';
import 'pip.dart';

class NowPlaying {
  final int id;
  final PlayArgs args;
  final bool mini;
  const NowPlaying(this.id, this.args, {this.mini = false});
}

class PlayerHost {
  static final state = ValueNotifier<NowPlaying?>(null);
  static GoRouter? router;

  /// Set by the player: what Back does while it fills the screen.
  static VoidCallback? onBack;

  /// Carries fullscreen from one episode to the next.
  static bool keepFullscreen = false;

  static _PlayerRouteState? _route;
  static int _next = 0;

  static void _open(PlayArgs args) => state.value = NowPlaying(++_next, args);

  /// Plays something else in the same place, small or full size.
  static void replace(PlayArgs args) => state.value =
      NowPlaying(++_next, args, mini: state.value?.mini ?? false);

  static void minimize() {
    final now = state.value;
    if (now == null || now.mini) return;
    state.value = NowPlaying(now.id, now.args, mini: true);
    _route?.leave();
  }

  static void expand() {
    final now = state.value;
    if (now == null || !now.mini) return;
    state.value = NowPlaying(now.id, now.args);
    router?.push('/play');
  }

  static void close() {
    final now = state.value;
    if (now == null) return;
    state.value = null;
    if (!now.mini) _route?.leave();
  }
}

/// The '/play' page. It only holds the place in the back stack: the player
/// itself is drawn over it by [PlayerHostView].
class PlayerRoute extends StatefulWidget {
  final PlayArgs? args;

  /// Names this visit. The page can be built again while the player runs, and
  /// must then not go back to what it was first opened with.
  final Object? visit;
  const PlayerRoute({super.key, this.args, this.visit});

  @override
  State<PlayerRoute> createState() => _PlayerRouteState();
}

class _PlayerRouteState extends State<PlayerRoute> {
  static Object? _opened;

  @override
  void initState() {
    super.initState();
    PlayerHost._route = this;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final args = widget.args;
      final again = widget.visit != null && widget.visit == _opened;
      _opened = widget.visit;
      if (args != null && !again) {
        PlayerHost._open(args);
      } else if (PlayerHost.state.value == null) {
        leave();
      }
    });
  }

  void leave() {
    if (!mounted) return;
    final router = GoRouter.of(context);
    router.canPop() ? router.pop() : router.go('/home');
  }

  @override
  void dispose() {
    if (PlayerHost._route == this) {
      PlayerHost._route = null;
      // Removed from under a full-size player, e.g. by logging out.
      scheduleMicrotask(() {
        if (PlayerHost._route == null && PlayerHost.state.value?.mini == false) {
          PlayerHost.state.value = null;
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final back = PlayerHost.onBack;
          back == null ? leave() : back();
        },
        child: const ColoredBox(
          color: Colors.black,
          child: SizedBox.expand(),
        ),
      );
}

typedef PlayerBuilder = Widget Function(NowPlaying now);

class PlayerHostView extends StatefulWidget {
  final PlayerBuilder builder;
  const PlayerHostView({super.key, required this.builder});

  @override
  State<PlayerHostView> createState() => _PlayerHostViewState();
}

class _PlayerHostViewState extends State<PlayerHostView> {
  static const _gap = 12.0;
  bool _left = false, _top = false;
  Offset? _drag; // top left corner while being dragged

  Rect _miniRect(Size area, EdgeInsets padding) {
    final phone = area.width < phoneWidth;
    final width = phone ? (area.width * .58).clamp(200.0, 300.0) : 360.0;
    final height = width * 9 / 16;
    final minY = padding.top + 60;
    // Stay clear of the phone layout's bottom tabs.
    final maxY =
        area.height - height - padding.bottom - _gap - (phone ? 60 : 0);
    final maxX = area.width - width - _gap;
    final at = _drag ??
        Offset(_left ? _gap : maxX, _top ? minY : maxY);
    double keep(double v, double lo, double hi) =>
        hi < lo ? lo : v.clamp(lo, hi).toDouble();
    return Rect.fromLTWH(
        keep(at.dx, _gap, maxX), keep(at.dy, minY, maxY), width, height);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
          listenable: Listenable.merge([PlayerHost.state, Pip.active]),
          builder: (context, _) {
            final now = PlayerHost.state.value;
            if (now == null) return const SizedBox.shrink();
            final area = box.biggest;
            // The system's own small window shows nothing but the video.
            final full = !now.mini || Pip.active.value;
            final rect = full
                ? Offset.zero & area
                : _miniRect(area, MediaQuery.paddingOf(context));
            return Stack(children: [
              AnimatedPositioned(
                key: ValueKey(now.id),
                duration: _drag != null || full
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                left: rect.left,
                top: rect.top,
                width: rect.width,
                height: rect.height,
                child: GestureDetector(
                  onPanStart:
                      full ? null : (_) => setState(() => _drag = rect.topLeft),
                  onPanUpdate: full
                      ? null
                      : (d) =>
                          setState(() => _drag = (_drag ?? rect.topLeft) + d.delta),
                  onPanEnd: full
                      ? null
                      : (_) => setState(() {
                            // Fast flicks end before the next frame, so
                            // measure from where the drag is now.
                            final at = _miniRect(
                                    area, MediaQuery.paddingOf(context))
                                .center;
                            _left = at.dx < area.width / 2;
                            _top = at.dy < area.height / 2;
                            _drag = null;
                          }),
                  child: Material(
                    color: Colors.black,
                    elevation: full ? 0 : 12,
                    clipBehavior: full ? Clip.none : Clip.antiAlias,
                    borderRadius: BorderRadius.circular(full ? 0 : 10),
                    child: ExcludeFocus(
                      excluding: !full,
                      child: _page(now),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      );

  /// Menus, dialogs and messages of the player live in its own navigator, so
  /// they appear over the video instead of underneath it.
  Widget _page(NowPlaying now) => NotificationListener<NavigationNotification>(
        onNotification: (_) => true,
        child: HeroControllerScope.none(
          child: ScaffoldMessenger(
            child: Navigator(
              onGenerateRoute: (_) => PageRouteBuilder<void>(
                pageBuilder: (_, __, ___) => ValueListenableBuilder(
                  valueListenable: PlayerHost.state,
                  builder: (_, current, __) => widget.builder(
                    current?.id == now.id ? current! : now,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
