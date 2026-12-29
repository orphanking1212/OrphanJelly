import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/core/api/media_api.dart';
import 'package:orphanjelly/ui/player_host.dart';

int _created = 0;

class _FakePlayer extends StatefulWidget {
  final NowPlaying now;
  const _FakePlayer(this.now);
  @override
  State<_FakePlayer> createState() => _FakePlayerState();
}

class _FakePlayerState extends State<_FakePlayer> {
  final int number = ++_created;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Text('player $number ${widget.now.args.itemId} '
            '${widget.now.mini ? 'mini' : 'full'}'),
      );
}

const _a = PlayArgs(itemId: 'a', title: 'A', startTicks: 0);
const _b = PlayArgs(itemId: 'b', title: 'B', startTicks: 0);

void main() {
  late GoRouter router;

  Future<void> start(WidgetTester tester) async {
    _created = 0;
    PlayerHost.state.value = null;
    router = GoRouter(initialLocation: '/home', routes: [
      GoRoute(
          path: '/home',
          builder: (_, __) => const Scaffold(body: Text('home page'))),
      GoRoute(
          path: '/item',
          builder: (_, __) => const Scaffold(body: Text('item page'))),
      GoRoute(
        path: '/play',
        pageBuilder: (_, s) => NoTransitionPage(
          key: s.pageKey,
          child: PlayerRoute(args: s.extra as PlayArgs?, visit: s.pageKey),
        ),
      ),
    ]);
    PlayerHost.router = router;
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (_, child) => Stack(fit: StackFit.expand, children: [
        child!,
        PlayerHostView(builder: _FakePlayer.new),
      ]),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('shrinks and grows back without restarting the player',
      (tester) async {
    await start(tester);
    router.push('/play', extra: _a);
    await tester.pumpAndSettle();
    expect(find.text('player 1 a full'), findsOneWidget);
    expect(tester.getSize(find.byType(_FakePlayer)), const Size(800, 600));

    PlayerHost.minimize();
    await tester.pumpAndSettle();
    expect(find.text('player 1 a mini'), findsOneWidget);
    expect(tester.getSize(find.byType(_FakePlayer)).width, 360);
    expect(find.text('home page').hitTestable(), findsOneWidget);

    router.push('/item');
    await tester.pumpAndSettle();
    expect(find.text('player 1 a mini'), findsOneWidget);

    PlayerHost.expand();
    await tester.pumpAndSettle();
    expect(find.text('player 1 a full'), findsOneWidget);

    PlayerHost.close();
    await tester.pumpAndSettle();
    expect(find.byType(_FakePlayer), findsNothing);
    expect(find.text('item page').hitTestable(), findsOneWidget);
  });

  testWidgets('the next episode keeps the small window', (tester) async {
    await start(tester);
    router.push('/play', extra: _a);
    await tester.pumpAndSettle();
    PlayerHost.minimize();
    await tester.pumpAndSettle();
    PlayerHost.replace(_b);
    await tester.pumpAndSettle();
    expect(find.text('player 2 b mini'), findsOneWidget);
    // Opening something else from the page takes over full size.
    router.push('/play', extra: _a);
    await tester.pumpAndSettle();
    expect(find.text('player 3 a full'), findsOneWidget);
  });

  testWidgets('system back goes to the player, and leaving closes it',
      (tester) async {
    await start(tester);
    router.push('/play', extra: _a);
    await tester.pumpAndSettle();
    PlayerHost.onBack = PlayerHost.minimize;
    addTearDown(() => PlayerHost.onBack = null);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(PlayerHost.state.value?.mini, isTrue);

    PlayerHost.expand();
    await tester.pumpAndSettle();
    router.go('/home');
    await tester.pumpAndSettle();
    expect(PlayerHost.state.value, isNull);
  });

  testWidgets('the small window can be dragged to another corner',
      (tester) async {
    await start(tester);
    router.push('/play', extra: _a);
    await tester.pumpAndSettle();
    PlayerHost.minimize();
    await tester.pumpAndSettle();
    final before = tester.getCenter(find.byType(_FakePlayer));
    await tester.drag(find.byType(_FakePlayer), const Offset(-500, -400));
    await tester.pumpAndSettle();
    final after = tester.getCenter(find.byType(_FakePlayer));
    expect(after.dx, lessThan(before.dx));
    expect(after.dy, lessThan(before.dy));
  });

  testWidgets('a page built again does not go back to the first episode',
      (tester) async {
    PlayerHost.state.value = null;
    Widget page(Key k) => MaterialApp.router(
          routerConfig: GoRouter(initialLocation: '/', routes: [
            GoRoute(
                path: '/',
                builder: (_, __) =>
                    PlayerRoute(key: k, args: _a, visit: 'one visit')),
          ]),
        );
    await tester.pumpWidget(page(const Key('1')));
    await tester.pumpAndSettle();
    PlayerHost.replace(_b);
    await tester.pumpWidget(page(const Key('2')));
    await tester.pumpAndSettle();
    expect(PlayerHost.state.value?.args.itemId, 'b');
    PlayerHost.state.value = null;
  });
}
