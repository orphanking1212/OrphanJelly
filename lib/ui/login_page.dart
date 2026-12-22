import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/account_api.dart';
import '../core/api/device_identity.dart';
import '../core/providers/account_providers.dart';
import '../core/providers/app_providers.dart';
import 'request_account_page.dart';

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
  String? _code;
  Timer? _poll;
  late final Future<bool> _quick = () async {
    final url = ref.read(connectionProvider).result?.url;
    return url != null &&
        await ref.read(accountApiProvider).quickConnectEnabled(url);
  }();

  @override
  void dispose() {
    _poll?.cancel();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _stopQuick([String? error]) {
    _poll?.cancel();
    if (mounted) {
      setState(() {
        _code = null;
        _error = error;
      });
    }
  }

  /// Shows a code to approve on a device that is already signed in.
  Future<void> _startQuick(String baseUrl) async {
    final api = ref.read(accountApiProvider);
    setState(() => _error = null);
    try {
      final q = await api.quickConnectStart(baseUrl);
      if (!mounted) return;
      setState(() => _code = q.code);
      var busy = false, misses = 0;
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 3), (t) async {
        if (busy) return;
        busy = true;
        try {
          final s = await api.quickConnectPoll(baseUrl, q.secret);
          misses = 0;
          if (s == null || !mounted || !t.isActive) return;
          t.cancel();
          ref.read(sessionProvider.notifier).set(s);
          context.go('/home');
        } catch (_) {
          // One lost answer is fine; several mean the code ran out.
          if (++misses >= 3 && t.isActive) {
            _stopQuick('The code ran out. Please start again.');
          }
        } finally {
          busy = false;
        }
      });
    } catch (e) {
      _stopQuick('Quick Connect failed. ${accountError(e)}');
    }
  }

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
      if (mounted) setState(() => _error = 'Login failed. ${accountError(e)}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _quickConnect(String url) => FutureBuilder<bool>(
        future: _quick,
        builder: (context, quick) {
          if (_code != null) {
            return Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Column(children: [
                Text(_code!,
                    key: const Key('quick-connect-code'),
                    style: Theme.of(context)
                        .textTheme
                        .displaySmall
                        ?.copyWith(letterSpacing: 6)),
                const Text(
                  'On a device that is signed in, open Quick '
                  'Connect and enter this code.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                    autofocus: DeviceIdentity.isTv,
                    onPressed: () => _stopQuick(),
                    child: const Text('Cancel')),
              ]),
            );
          }
          if (quick.data != true) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: const Key('quick-connect'),
              autofocus: DeviceIdentity.isTv,
              icon: const Icon(Icons.phonelink),
              label: const Text('Use Quick Connect'),
              onPressed: () => _startQuick(url),
            ),
          );
        },
      );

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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${result.isLocal ? "Local" : "Remote"}: ${result.url}'),
                const SizedBox(height: 16),
                // Typing with a remote is slow, so TVs offer this first.
                if (DeviceIdentity.isTv) ...[
                  _quickConnect(result.url),
                  const SizedBox(height: 20),
                ],
                TextField(
                  controller: _user,
                  autofillHints: const [AutofillHints.username],
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                const SizedBox(height: 12),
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
                if (!DeviceIdentity.isTv) _quickConnect(result.url),
                TextButton(
                  key: const Key('request-account'),
                  onPressed: () =>
                      openRequestAccount(context, server: result.url),
                  child: const Text('No account? Request one'),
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
