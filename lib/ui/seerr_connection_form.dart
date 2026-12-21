import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/seerr_api.dart';
import '../core/providers/seerr_providers.dart';
import '../core/providers/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/orphan_config.dart';

/// Shared URL + API key form for connecting a native Seerr server. Used both
/// inline on the Discover & Requests page and in Settings.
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
  bool _obscureKey = true;
  bool _busy = false;
  bool _edited = false;
  String? _message;
  bool? _messageOk;

  @override
  void initState() {
    super.initState();
    final current = ref.read(settingsProvider).value;
    if (current != null) {
      _urlCtrl.text = current.seerrUrl;
      _keyCtrl.text = current.seerrApiKey;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final rawUrl = _urlCtrl.text.trim();
    final apiKey = _keyCtrl.text.trim();
    if (rawUrl.isEmpty || apiKey.isEmpty) {
      setState(() {
        _messageOk = false;
        _message = 'Enter both the Seerr server URL and API key.';
      });
      return;
    }

    final url = normalizeSeerrUrl(rawUrl);
    setState(() {
      _busy = true;
      _message = null;
      _messageOk = null;
    });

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

    final config = SeerrConfig(baseUrl: url, apiKey: apiKey);
    try {
      final status = await ref.read(seerrApiProvider).status(config);
      ref.invalidate(seerrStatusProvider);
      ref.invalidate(seerrDiscoverProvider);
      ref.invalidate(seerrSearchProvider);
      ref.invalidate(seerrRequestsProvider);
      if (!mounted) return;
      final message = 'Connected to Seerr v${status.version}';
      setState(() {
        _busy = false;
        _messageOk = true;
        _message = message;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
      widget.onConnected?.call();
    } catch (e) {
      ref.invalidate(seerrStatusProvider);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _messageOk = false;
        _message = 'Connection saved, but the test failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final current = ref.watch(settingsProvider).value;
    ref.listen(settingsProvider, (previous, next) {
      final value = next.value;
      if (value != null && !_edited) {
        _urlCtrl.text = value.seerrUrl;
        _keyCtrl.text = value.seerrApiKey;
      }
    });
    final configured = current?.hasSeerrConnection ?? false;
    final messageColor = _messageOk == true
        ? theme.colorScheme.primary
        : theme.colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('seerr-url-field'),
          controller: _urlCtrl,
          onChanged: (_) => _edited = true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Seerr server URL',
            hintText: 'https://requests.example.com',
            prefixIcon: const Icon(Icons.link),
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
            labelText: 'API key',
            hintText: 'Example only: abc123-FAKE-KEY-xyz789',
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
            if (widget.showOpenButton && configured)
              OutlinedButton.icon(
                key: const Key('seerr-open-page'),
                onPressed: () => context.push('/requests'),
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Open Discover & Requests'),
              ),
          ],
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _messageOk == true
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                size: 18,
                color: messageColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _message!,
                  key: const Key('seerr-connection-message'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: messageColor,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Works with Overseerr, Jellyseerr and Seerr. The key only needs '
          'access to discover, requests and status.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: tokens.muted,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
