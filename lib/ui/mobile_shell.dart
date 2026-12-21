/// Bottom tabs, edge swipe and larger touch targets for narrow windows.
library;

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';


const _tabs = [
  (Icons.play_circle_outline, 'Stream'),
  (Icons.movie_filter_outlined, 'Orphanage'),
  (Icons.hub_outlined, 'Multiverse'),
  (Icons.settings_outlined, 'Settings'),
];

/// Which home tab is showing, shared by the home screen and the bottom bar.
final ValueNotifier<int> homeTab = ValueNotifier(0);

/// Windows narrower than this get the phone layout.
const double phoneWidth = 700;

class MobileShell extends StatelessWidget {
  final GoRouter router;
  final Widget child;
  const MobileShell({super.key, required this.router, required this.child});

  int get _index {
    // There is no current page until the router has resolved the first one.
    if (router.routerDelegate.currentConfiguration.isEmpty) return -1;
    return switch (router.state.matchedLocation) {
      '/home' => homeTab.value,
      '/settings' => 3,
      _ => -1,
    };
  }

  void _go(int i) {
    final now = _index;
    if (i == 3) {
      if (now != 3) router.push('/settings');
      return;
    }
    homeTab.value = i;
    if (now == 3) router.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < phoneWidth;
    final theme = Theme.of(context);
    return _DeferredBuilder(
      listenable: Listenable.merge([router.routerDelegate, homeTab]),
      builder: (context, _) {
        final index = _index;
        return Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Theme(
                    data: narrow
                        ? theme.copyWith(
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            visualDensity: VisualDensity.comfortable,
                          )
                        : theme,
                    child: child,
                  ),
                  if (narrow)
                    Positioned(
                      left: 0,
                      top: 60,
                      bottom: 0,
                      width: 18,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) > 250 &&
                              router.canPop()) {
                            router.pop();
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (narrow && index >= 0)
              Material(
                color: theme.colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(
                          child: InkWell(
                            onTap: () => _go(i),
                            child: SizedBox(
                              height: 60,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final w in [
                                    Icon(_tabs[i].$1),
                                    Text(_tabs[i].$2,
                                        style: const TextStyle(fontSize: 11)),
                                  ])
                                    IconTheme.merge(
                                      data: IconThemeData(
                                        color: i == index
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.onSurfaceVariant,
                                      ),
                                      child: w,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Like ListenableBuilder, but waits until the current build has finished
/// before rebuilding. The router announces its first page mid-build.
class _DeferredBuilder extends StatefulWidget {
  final Listenable listenable;
  final TransitionBuilder builder;
  const _DeferredBuilder({required this.listenable, required this.builder});

  @override
  State<_DeferredBuilder> createState() => _DeferredBuilderState();
}

class _DeferredBuilderState extends State<_DeferredBuilder> {
  late final Listenable _source = widget.listenable;

  @override
  void initState() {
    super.initState();
    _source.addListener(_changed);
  }

  void _changed() => scheduleMicrotask(() {
        if (mounted) setState(() {});
      });

  @override
  void dispose() {
    _source.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, null);
}
