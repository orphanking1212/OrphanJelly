import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/seerr_address.dart';
import '../core/browser_setup.dart' show helperSeerr;
import '../core/api/seerr_api.dart';
import '../core/providers/seerr_providers.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';

/// Shared connection form for a native Seerr server. Used both inline on the
/// Discover & Requests page and in Settings.
///
/// Only the server URL is required. Once it is saved, login options (Jellyfin
/// or local account) are shown so an API key is optional.
class SeerrConnectionForm extends ConsumerStatefulWidget {
  final bool showOpenButton;
  final VoidCallback? onConnected;

  const SeerrConnectionForm({
    super.key,
    this.showOpenButton = true,
    this.onConnected,
  });

  @override
  ConsumerState<SeerrConnectionForm> createState() =>
      _SeerrConnectionFormState();
}

class _SeerrConnectionFormState extends ConsumerState<SeerrConnectionForm> {
  final _urlCtrl = TextEditingController();
  final _keyCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscureKey = true;
  bool _obscurePass = true;
  bool _busy = false;
  bool _edited = false;
  String? _message;
  bool? _messageOk;

  SeerrLoginMethod _loginMethod = SeerrLoginMethod.jellyfin;
  bool _loginBusy = false;
  String? _loginMessage;
  bool? _loginOk;

  @override
  void initState() {
    super.initState();
    final current = ref.read(settingsProvider).value;
    if (current != null) {
      _urlCtrl.text =
          current.hasSeerrConnection ? current.seerrUrl : helperSeerr;
      _keyCtrl.text = current.seerrApiKey;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    _idCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _invalidateSeerr() {
    ref.invalidate(seerrStatusProvider);
    ref.invalidate(seerrDiscoverProvider);
    ref.invalidate(seerrSearchProvider);
    ref.invalidate(seerrRequestsProvider);
  }

  Future<void> _saveAndTest() async {
    final rawUrl = _urlCtrl.text.trim();
    final apiKey = _keyCtrl.text.trim();
    if (rawUrl.isEmpty) {
      setState(() {
        _messageOk = false;
        _message = 'Enter the Seerr server URL.';
      });
      return;
    }

    var url = normalizeSeerrUrl(rawUrl);
    setState(() {
      _busy = true;
      _message = null;
      _messageOk = null;
    });

    SeerrStatus? found;
    Object? problem;
    try {
      final answer =
          await findSeerr(ref.read(seerrApiProvider), rawUrl, apiKey: apiKey);
      url = answer.$1;
      found = answer.$2;
      if (apiKey.isNotEmpty) {
        // Seerr greets anyone; only a real request proves the key.
        await ref
            .read(seerrApiProvider)
            .requests(SeerrConfig(baseUrl: url, apiKey: apiKey), take: 1);
      }
    } catch (e) {
      problem = e;
    }
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _messageOk = false;
        _message = '$problem';
      });
      return;
    }

    try {
      await ref.read(settingsProvider.notifier).setSeerrConnection(
            url: url,
            apiKey: apiKey,
          );
      _edited = false;
      _urlCtrl.text = url;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _messageOk = false;
        _message = 'Could not save the connection: $e';
      });
      return;
    }

    _invalidateSeerr();
    if (!mounted) return;
    final message = apiKey.isEmpty
        ? 'Found Seerr v${found!.version}. Sign in below to finish.'
        : 'Connected to Seerr v${found!.version}';
    setState(() {
      _busy = false;
      _messageOk = true;
      _message = message;
    });
    // A pop-up here would cover the sign-in button that comes next.
    if (apiKey.isNotEmpty) ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message)),
    );
    widget.onConnected?.call();
  }

  Future<void> _disconnect() async {
    await ref
        .read(settingsProvider.notifier)
        .setSeerrConnection(url: '', apiKey: '');
    _edited = false;
    _urlCtrl.clear();
    _keyCtrl.clear();
    _invalidateSeerr();
    if (mounted) setState(() {
        _message = null;
        _messageOk = null;
      });
  }

  Future<void> _login() async {
    final current = ref.read(settingsProvider).value;
    final rawUrl = current?.seerrUrl.trim() ?? _urlCtrl.text.trim();
    if (rawUrl.isEmpty) {
      setState(() {
        _loginOk = false;
        _loginMessage = 'Connect a Seerr server URL first.';
      });
      return;
    }
    final identifier = _idCtrl.text.trim();
    final password = _passCtrl.text;
    if (identifier.isEmpty) {
      setState(() {
        _loginOk = false;
        _loginMessage = _loginMethod == SeerrLoginMethod.local
            ? 'Enter your Seerr account email.'
            : 'Enter your Jellyfin username.';
      });
      return;
    }
    if (_loginMethod == SeerrLoginMethod.local && password.isEmpty) {
      setState(() {
        _loginOk = false;
        _loginMessage = 'Enter your Seerr account password.';
      });
      return;
    }

    setState(() {
      _loginBusy = true;
      _loginMessage = null;
      _loginOk = null;
    });

    try {
      final result = await ref.read(seerrApiProvider).login(
            SeerrConfig(baseUrl: normalizeSeerrUrl(rawUrl)),
            method: _loginMethod,
            identifier: identifier,
            password: password,
          );
      final name = result.displayName ??
          result.email ??
          identifier;
      await ref.read(settingsProvider.notifier).setSeerrSession(
            sessionCookie: result.sessionCookie,
            userName: name,
          );
      _invalidateSeerr();
      if (!mounted) return;
      _passCtrl.clear();
      final message = 'Signed in as $name';
      setState(() {
        _loginBusy = false;
        _loginOk = true;
        _loginMessage = message;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
      widget.onConnected?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loginBusy = false;
        _loginOk = false;
        _loginMessage = 'Sign-in failed: $e';
      });
    }
  }

  Future<void> _signOut() async {
    try {
      await ref.read(settingsProvider.notifier).clearSeerrSession();
      _invalidateSeerr();
      if (!mounted) return;
      setState(() {
        _loginMessage = null;
        _loginOk = null;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Signed out of Seerr')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loginOk = false;
        _loginMessage = 'Could not sign out: $e';
      });
    }
  }

  Widget _messageRow({
    required Key key,
    required String? message,
    required bool? ok,
    required ThemeData theme,
    required AppThemeTokens tokens,
  }) {
    if (message == null) return const SizedBox.shrink();
    final color = ok == true ? theme.colorScheme.primary : theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok == true ? Icons.check_circle_outline : Icons.error_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              key: key,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginSection(
    BuildContext context,
    AppSettings current,
    ThemeData theme,
    AppThemeTokens tokens,
  ) {
    final signedIn = current.hasSeerrSession;
    final signedInName = current.seerrUserName.trim().isNotEmpty
        ? current.seerrUserName.trim()
        : 'Seerr user';
    final hasApiKey = current.seerrApiKey.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Divider(height: 1, color: tokens.divider),
        const SizedBox(height: 16),
        Text(
          'Seerr login',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: tokens.heading,
          ),
        ),
        const SizedBox(height: 4),
        if (signedIn) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Signed in as $signedInName',
                  key: const Key('seerr-signed-in-as'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.bodyText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                key: const Key('seerr-sign-out'),
                onPressed: _loginBusy ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
          _messageRow(
            key: const Key('seerr-login-message'),
            message: _loginMessage,
            ok: _loginOk,
            theme: theme,
            tokens: tokens,
          ),
        ] else ...[
          Text(
            hasApiKey
                ? 'Connected with an API key. You can also sign in with a '
                    'user account instead.'
                : 'Choose how to sign in to your Seerr server.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.muted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<SeerrLoginMethod>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: SeerrLoginMethod.jellyfin,
                icon: Icon(Icons.live_tv_outlined, size: 18),
                label: Text('Jellyfin / Emby'),
              ),
              ButtonSegment(
                value: SeerrLoginMethod.local,
                icon: Icon(Icons.person_outline, size: 18),
                label: Text('Local account'),
              ),
            ],
            selected: {_loginMethod},
            onSelectionChanged: (selection) => setState(() {
              _loginMethod = selection.first;
              _loginMessage = null;
              _loginOk = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('seerr-login-identifier'),
            controller: _idCtrl,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: _loginMethod == SeerrLoginMethod.local
                  ? 'Seerr account email'
                  : 'Jellyfin username',
              prefixIcon: Icon(
                _loginMethod == SeerrLoginMethod.local
                    ? Icons.email_outlined
                    : Icons.person_outline,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('seerr-login-password'),
            controller: _passCtrl,
            obscureText: _obscurePass,
            onSubmitted: (_) {
              if (!_loginBusy) _login();
            },
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscurePass ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscurePass
                      ? Icons.visibility_outlined
                      : Icons.visibility_off,
                ),
                onPressed: () => setState(() => _obscurePass = !_obscurePass),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('seerr-login-submit'),
              onPressed: _loginBusy ? null : _login,
              icon: _loginBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login),
              label: Text(_loginBusy ? 'Signing in...' : 'Sign in'),
            ),
          ),
          _messageRow(
            key: const Key('seerr-login-message'),
            message: _loginMessage,
            ok: _loginOk,
            theme: theme,
            tokens: tokens,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final current = ref.watch(settingsProvider).value;
    ref.listen(settingsProvider, (previous, next) {
      final value = next.value;
      if (value != null && !_edited) {
        if (value.hasSeerrConnection) _urlCtrl.text = value.seerrUrl;
        _keyCtrl.text = value.seerrApiKey;
      }
    });
    final configured = current?.hasSeerrConnection ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('seerr-url-field'),
          controller: _urlCtrl,
          onChanged: (_) => _edited = true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Seerr server URL',
            hintText: '192.168.1.10:5055 or https://requests.example.com',
            prefixIcon: Icon(Icons.link),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('seerr-api-key-field'),
          controller: _keyCtrl,
          onChanged: (_) => _edited = true,
          obscureText: _obscureKey,
          onSubmitted: (_) {
            if (!_busy) _saveAndTest();
          },
          decoration: InputDecoration(
            labelText: 'API key (optional)',
            hintText: 'Leave empty to sign in with an account',
            prefixIcon: const Icon(Icons.key_outlined),
            suffixIcon: IconButton(
              tooltip: _obscureKey ? 'Show API key' : 'Hide API key',
              icon: Icon(
                _obscureKey ? Icons.visibility_outlined : Icons.visibility_off,
              ),
              onPressed: () => setState(() => _obscureKey = !_obscureKey),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              key: const Key('seerr-save-test'),
              onPressed: _busy ? null : _saveAndTest,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: Text(_busy ? 'Connecting...' : 'Save & test'),
            ),
            if (configured)
              TextButton.icon(
                key: const Key('seerr-disconnect'),
                onPressed: _busy ? null : _disconnect,
                icon: const Icon(Icons.link_off),
                label: const Text('Disconnect'),
              ),
            if (widget.showOpenButton && configured)
              OutlinedButton.icon(
                key: const Key('seerr-open-page'),
                onPressed: () => context.push('/requests'),
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Open Discover & Requests'),
              ),
          ],
        ),
        _messageRow(
          key: const Key('seerr-connection-message'),
          message: _message,
          ok: _messageOk,
          theme: theme,
          tokens: tokens,
        ),
        const SizedBox(height: 12),
        Text(
          'Works with Overseerr, Jellyseerr and Seerr at any address: a computer '
          'or Docker (usually port 5055), your own domain, or a sub-folder. '
          'The API key is optional: '
          'save the server URL and sign in with Jellyfin or a local account.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: tokens.muted,
            height: 1.35,
          ),
        ),
        if (configured && current != null)
          _buildLoginSection(context, current, theme, tokens),
      ],
    );
  }
}
