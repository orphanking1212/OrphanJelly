import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/providers/app_providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _login(String baseUrl) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ref
          .read(apiProvider)
          .login(baseUrl, _user.text.trim(), _pass.text);
      ref.read(sessionProvider.notifier).set(s);
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) setState(() => _error = 'Login failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(connectionProvider).result;
    if (result == null) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('Connect to a server first'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Login - ${result.serverName}'),
        leading: BackButton(onPressed: () => context.go('/connect')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${result.isLocal ? "Local" : "Remote"}: ${result.url}'),
                const SizedBox(height: 16),
                TextField(
                  controller: _user,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                TextField(
                  controller: _pass,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) => _login(result.url),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _loading ? null : () => _login(result.url),
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Log in'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
