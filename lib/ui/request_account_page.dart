import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api/account_api.dart';
import '../core/api/jellyfin_api.dart';
import '../core/providers/account_providers.dart';
import '../core/providers/app_providers.dart';
import '../core/models/server_profile.dart';

void openRequestAccount(BuildContext context, {String server = ''}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => RequestAccountPage(server: server)));

/// Asks the owner of a server for an account. Jellyfin has no sign-up of its
/// own, so this opens the server's sign-up page if it names one, or else
/// writes a message for its owner.
class RequestAccountPage extends ConsumerStatefulWidget {
  final String server;
  const RequestAccountPage({super.key, this.server = ''});

  @override
  ConsumerState<RequestAccountPage> createState() => _RequestAccountPageState();
}

class _RequestAccountPageState extends ConsumerState<RequestAccountPage> {
  late final _server = TextEditingController(text: widget.server);
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _note = TextEditingController();
  ConnectionResult? _found;
  SignUpInfo _info = const SignUpInfo();
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.server.isNotEmpty) _check();
  }

  @override
  void dispose() {
    for (final c in [_server, _name, _contact, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _check() async {
    final address = _server.text.trim();
    if (address.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _problem = null;
      _found = null;
    });
    try {
      final found = await ref.read(apiProvider).resolve(
          ServerProfile(id: '', name: '', localUrl: '', remoteUrl: address),
          ConnMode.remote);
      var info = const SignUpInfo();
      try {
        info = await ref.read(accountApiProvider).signUpInfo(found.url);
      } catch (_) {
        // The message is optional.
      }
      if (!mounted) return;
      setState(() {
        _found = found;
        _info = info;
      });
    } catch (_) {
      if (mounted) {
        setState(
            () => _problem = 'No Jellyfin server answered at that address.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  AccountRequest? _request() {
    if (_name.text.trim().isEmpty) {
      setState(() => _problem = 'Enter the username you would like.');
      return null;
    }
    setState(() => _problem = null);
    return AccountRequest(
      name: _name.text.trim(),
      server: _found!.url,
      contact: _contact.text.trim(),
      note: _note.text.trim(),
    );
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) _say('Could not open it here. Address: $uri');
  }

  Future<void> _copy() async {
    final r = _request();
    if (r == null) return;
    await Clipboard.setData(ClipboardData(text: r.message));
    if (mounted) _say('Copied. Send it to whoever runs the server.');
  }

  void _mail() {
    final r = _request();
    if (r == null) return;
    _open(mailTo(_info.email!, 'Jellyfin account request', r.message));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = _found;
    return Scaffold(
      appBar: AppBar(title: const Text('Request an account')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('request-server'),
                  controller: _server,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                      labelText: 'Server address',
                      hintText: 'https://jellyfin.example.com'),
                  onChanged: (_) {
                    if (_found != null) setState(() => _found = null);
                  },
                  onSubmitted: (_) => _check(),
                ),
                const SizedBox(height: 12),
                if (found == null)
                  FilledButton(
                    key: const Key('request-check'),
                    onPressed: _busy ? null : _check,
                    child: Text(_busy ? 'Looking...' : 'Find server'),
                  )
                else ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.dns),
                      title: Text(found.serverName),
                      subtitle: Text(_info.text.isEmpty
                          ? 'Jellyfin ${found.version}'
                          : _info.text),
                    ),
                  ),
                  if (_info.link != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('request-open-link'),
                      icon: const Icon(Icons.open_in_new),
                      label: Text('Open ${_info.link!.host}'),
                      onPressed: () => _open(_info.link!),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'This link comes from the server\'s login message. '
                      'You can also ask its owner directly:',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('request-name'),
                    controller: _name,
                    decoration:
                        const InputDecoration(labelText: 'Username you want'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _contact,
                    decoration: const InputDecoration(
                        labelText: 'Your email, for the answer (optional)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _note,
                    maxLines: 2,
                    minLines: 1,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)'),
                  ),
                  const SizedBox(height: 16),
                  if (_info.email != null) ...[
                    FilledButton.icon(
                      key: const Key('request-mail'),
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Email the owner'),
                      onPressed: _mail,
                    ),
                    const SizedBox(height: 8),
                  ],
                  FilledButton.tonalIcon(
                    key: const Key('request-copy'),
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy the request'),
                    onPressed: _copy,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Jellyfin cannot receive requests itself, so send this to '
                    'the person who runs the server. They choose your first '
                    'password. Never put a password in the request.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (_problem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_problem!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
