import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/media_providers.dart';
import '../core/providers/settings_provider.dart';
import '../core/startup/startup_repository.dart';

/// Runs at launch: restores the saved login, re-picks local/remote
/// automatically, and goes straight to Home if the token is still valid.
class BootPage extends ConsumerStatefulWidget {
  const BootPage({super.key});

  @override
  ConsumerState<BootPage> createState() => _BootPageState();
}

class _BootPageState extends ConsumerState<BootPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_boot);
  }

  Future<void> _boot() async {
    var onboarded = false;
    try {
      onboarded =
          await ref.read(startupRepositoryProvider).isOnboardingComplete();
    } catch (_) {
      // If the flag cannot be read, show setup rather than guessing.
    }
    if (!onboarded) {
      _go('/onboarding');
      return;
    }

    // Kids mode must be known before the first title is asked for.
    await ref.read(settingsProvider.future);
    final storage = ref.read(sessionStorageProvider);
    final saved = await storage.load();
    if (saved == null) {
      _go('/');
      return;
    }
    try {
      final result =
          await ref.read(apiProvider).resolve(saved.profile, ConnMode.auto);
      final session = Session(
        baseUrl: result.url,
        token: saved.token,
        userId: saved.userId,
        userName: saved.userName,
      );
      final ok = await ref.read(mediaApiProvider).validate(session);
      if (!mounted) return;
      if (ok) {
        ref.read(selectedProfileProvider.notifier).select(saved.profile);
        ref.read(sessionProvider.notifier).set(session);
        // Once the kids' profile is set up, every start asks who is watching.
        final kids = ref.read(settingsProvider).value?.kidsPin.isNotEmpty ?? false;
        context.go(kids ? '/who' : '/home');
        return;
      }
      await storage.clear();
    } catch (_) {
      // server unreachable: fall through to the server list
    }
    _go('/');
  }

  void _go(String path) {
    if (mounted) context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Connecting...'),
          ],
        ),
      ),
    );
  }
}
