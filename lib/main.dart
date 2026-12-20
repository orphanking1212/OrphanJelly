import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'core/api/media_api.dart';
import 'ui/boot_page.dart';
import 'ui/connect_page.dart';
import 'ui/home_page.dart';
import 'ui/item_page.dart';
import 'ui/library_page.dart';
import 'ui/login_page.dart';
import 'ui/play_page.dart';
import 'ui/profiles_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const ProviderScope(child: JellyLinuxApp()));
}

final _router = GoRouter(
  initialLocation: '/boot',
  routes: [
    GoRoute(path: '/boot', builder: (context, state) => const BootPage()),
    GoRoute(path: '/', builder: (context, state) => const ProfilesPage()),
    GoRoute(path: '/connect', builder: (context, state) => const ConnectPage()),
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(path: '/home', builder: (context, state) => const HomePage()),
    GoRoute(
      path: '/library/:id',
      builder: (context, state) => LibraryPage(
        libraryId: state.pathParameters['id']!,
        libraryName: (state.extra as String?) ?? 'Library',
      ),
    ),
    GoRoute(
      path: '/item/:id',
      builder: (context, state) =>
          ItemPage(itemId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/play',
      builder: (context, state) {
        final args = state.extra;
        if (args is PlayArgs) return PlayPage(args: args);
        return const HomePage();
      },
    ),
  ],
);

final _scrollBehavior = const MaterialScrollBehavior().copyWith(
  dragDevices: {
    PointerDeviceKind.mouse,
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
  },
);

class JellyLinuxApp extends StatelessWidget {
  const JellyLinuxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'JellyLinux',
      routerConfig: _router,
      scrollBehavior: _scrollBehavior,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
      ),
    );
  }
}
